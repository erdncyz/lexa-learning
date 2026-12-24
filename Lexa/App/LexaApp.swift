import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import FirebaseInstallations
import FirebaseMessaging
import GoogleSignIn
import SwiftUI
import TipKit
import UserNotifications

/// Uygulama içi yönlendirmeler (bildirime basılınca gidilecek yer).
/// Soğuk açılışta AppState henüz yokken de çalışsın diye ayrı tutulur.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()
    /// Günün kelimesi bildirimine basıldı → Pratik › Günlük Pratik › günün kelimesi kartı.
    var showDailyWord = false
    /// Bildirimle gelen belirli kelime kimliği (ör. dünkü bildirime bugün basıldığında doğru kartı açmak için).
    var dailyWordId: String?
    /// Paylaşılan bağlantıdan açılan kelime → Keşfet › kelime ayrıntısı.
    var sharedWordId: String?
}

/// Duyuru tercihi bu kuruluma aittir, kullanıcı hesabıyla başka cihaza taşınmaz.
/// Duyurular açıkken kurulum kimliği (FID) hesabın kaydına yazılır; böylece
/// FCM'in `fid` hedefiyle o kullanıcıya özel bildirim gönderilebilir.
@MainActor
final class PushRegistration {
    static let shared = PushRegistration()
    nonisolated static let preference = "lexa.announcements"
    private static let field = "pushInstallations"
    private let pendingRemoval = "lexa.fcmRegistration"
    private let ownerKey = "lexa.pushOwner"
    private var installation: String?
    private var stored: String?
    private var operation: Task<Void, Never>?
    private var enabled = false
    private var registeredToken: Data?

    /// iOS bildirim izni hem günün kelimesi hem duyurular için yeterlidir; ayrıca izin istenmez.
    /// Kullanıcı duyurular ayarına hiç dokunmadıysa izin verilmişken duyurular açılır.
    /// Elle kapatılan tercih (kayıtlı `false`) korunur.
    static func adoptNotificationPermission() async {
        guard UserDefaults.standard.object(forKey: preference) == nil else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional || status == .ephemeral,
              UserDefaults.standard.object(forKey: preference) == nil else { return }
        // @AppStorage gözlemcisi değişikliği görüp kaydı başlatır.
        UserDefaults.standard.set(true, forKey: preference)
    }

    func refresh() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard !Task.isCancelled else { return }
        let allowed = status == .authorized || status == .provisional || status == .ephemeral
        if allowed, UserDefaults.standard.object(forKey: Self.preference) == nil {
            UserDefaults.standard.set(true, forKey: Self.preference)
        }
        enabled = allowed && UserDefaults.standard.bool(forKey: Self.preference)
        if enabled {
            UIApplication.shared.registerForRemoteNotifications()
            // Sonradan giriş yapılırsa veya ilk yazma başarısız olduysa tamamla.
            // Kimlik henüz bilinmiyorsa FCM kaydı yeniden başlatılır.
            if installation != nil { syncAccount() } else if registeredToken != nil { syncRegistration() }
        } else if registeredToken != nil || UserDefaults.standard.bool(forKey: pendingRemoval) {
            registeredToken = nil
            UIApplication.shared.unregisterForRemoteNotifications()
            syncRegistration()
        }
    }

    func receivedAPNsToken(_ token: Data) {
        guard enabled, registeredToken != token else { return }
        registeredToken = token
        Messaging.messaging().apnsToken = token
        syncRegistration()
    }

    /// Kimlik, duyurular o anda kapalı olsa da bellekte tutulur; hesaba yazma
    /// yalnızca duyurular açık, izin verilmiş ve kullanıcı giriş yapmışken olur.
    func receivedRegistration(_ id: String?) {
        guard let id, !id.isEmpty else { return }
        installation = id
        syncAccount()
    }

    private func syncAccount() {
        let previous = operation
        operation = Task {
            await previous?.value
            await storeInstallation()
        }
    }

    private func storeInstallation() async {
        guard enabled, let id = installation, let uid = Auth.auth().currentUser?.uid,
              LocalStore.pendingDeletionUid != uid, stored != uid + id else { return }
        UserDefaults.standard.set(["uid": uid, "id": id], forKey: ownerKey)
        // Profil henüz yoksa yazma reddedilir, uygulama tekrar etkinleşince yeniden denenir.
        if await update(uid, .arrayUnion([id])) {
            stored = uid + id
        } else {
            NSLog("Kurulum kimliği hesaba yazılamadı; uygulama tekrar öne gelince yeniden denenecek")
        }
    }

    /// Çıkış yapılırken veya duyurular kapatılırken kurulum hesaptan ayrılır.
    func forgetAccount() async {
        stored = nil
        guard let owner = UserDefaults.standard.dictionary(forKey: ownerKey) as? [String: String],
              let uid = owner["uid"], let id = owner["id"],
              Auth.auth().currentUser?.uid == uid else { return }
        if await update(uid, .arrayRemove([id])) {
            UserDefaults.standard.removeObject(forKey: ownerKey)
        }
    }

    // Çevrim dışıyken Firestore yanıtı gelmez; çıkış ve kayıt sırası bunu beklemez.
    private func update(_ uid: String, _ value: FieldValue) async -> Bool {
        let (results, continuation) = AsyncStream<Bool>.makeStream()
        Firestore.firestore().collection("users").document(uid)
            .updateData([Self.field: value]) { error in
                if let error {
                    let code = (error as NSError).code
                    NSLog("pushInstallations güncellenemedi (%ld): %@", code, error.localizedDescription)
                }
                continuation.yield(error == nil)
            }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(4))
            continuation.yield(false)
        }
        defer { timeout.cancel() }
        var iterator = results.makeAsyncIterator()
        return await iterator.next() ?? false
    }

    // Tercih hızla değişirse son işlem önceki ağ isteğinin bitmesini bekler.
    private func syncRegistration() {
        let previous = operation
        operation = Task { [enabled] in
            await previous?.value
            let messaging = Messaging.messaging()
            do {
                if enabled {
                    UserDefaults.standard.set(true, forKey: pendingRemoval)
                    try await messaging.register()
                    // Geri çağrının zamanlamasına bağlı kalmamak için FID ayrıca okunur.
                    if let id = try? await Installations.installations().installationID() {
                        receivedRegistration(id)
                    }
                    try await messaging.subscribe(toTopic: "lexa_announcements")
                } else {
                    installation = nil
                    await forgetAccount()
                    try await messaging.unregister()
                    UserDefaults.standard.removeObject(forKey: pendingRemoval)
                }
            } catch {
                // Uygulama tekrar etkinleşince yeniden dene. Cihaz kimliğini kaydetme.
                registeredToken = nil
                NSLog("FCM kayıt işlemi başarısız (%ld)", (error as NSError).code)
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, MessagingDelegate {
    let push = PushRegistration.shared

    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistration installationId: String?) {
        Task { @MainActor in PushRegistration.shared.receivedRegistration(installationId) }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        push.receivedAPNsToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("APNs kaydı başarısız (%ld)", (error as NSError).code)
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
        Messaging.messaging().delegate = self
        do {
            try Tips.configure()
        } catch {
            NSLog("TipKit başlatılamadı: %@", error.localizedDescription)
        }
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        guard request.identifier.hasPrefix("lexa-daily-word")
            || request.content.userInfo["route"] as? String == "daily_word" else { return }
        let wordId = request.content.userInfo["wordId"] as? String
        await MainActor.run {
            AppRouter.shared.dailyWordId = wordId
            AppRouter.shared.showDailyWord = true
        }
    }

    /// Uygulama açıkken de bildirim gösterilsin.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.trigger is UNPushNotificationTrigger,
           !UserDefaults.standard.bool(forKey: PushRegistration.preference) { return [] }
        return [.banner, .sound]
    }
}

@main
struct LexaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var app: AppState?
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(PushRegistration.preference) private var announcements = false
    @AppStorage(AppLanguage.storageKey, store: AppLanguage.store) private var language: AppLanguage = .system
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    var body: some Scene {
        WindowGroup {
            Group {
                if let app {
                    RootView(app: app)
                        .environment(\.locale, language.locale)
                        .id(language.code)
                        .onChange(of: language.code) { _, _ in app.publishWidget() }
                } else {
                    PastelBackground()
                }
            }
            .overlay { LaunchSplashOverlay(app: app) }
            .onOpenURL { url in
                if let id = WordLink.wordId(from: url) {
                    AppRouter.shared.sharedWordId = id
                } else {
                    // Google giriş penceresi kapandıktan sonra sonucu uygulamaya geri verir.
                    _ = GIDSignIn.sharedInstance.handle(url)
                }
            }
            .onAppear { appearance.apply() }
            .onChange(of: app?.adAudience, initial: true) { _, audience in
                LexaAds.shared.observeSettings(for: audience)
                Task { await delegate.push.refresh() }
            }
            .onChange(of: scenePhase, initial: true) { _, phase in
                OpeningAds.shared.sceneChanged(phase, app: app)
            }
            .task(id: scenePhase) {
                if scenePhase == .active {
                    await delegate.push.refresh()
                    app?.handleForeground()
                }
            }
            .onChange(of: announcements) { _, _ in
                Task { await delegate.push.refresh() }
            }
            .onChange(of: appearance) { _, mode in mode.apply() }
            .task {
                // Firebase, AppDelegate'te yapılandırıldıktan sonra servisler oluşturulur.
                guard app == nil else { return }
                _ = LocalStore.guestAdsEnabled
                let state = AppState(
                    auth: FirebaseAuthService(),
                    repository: FirestoreUserRepository(),
                    dictionary: DictionaryService()
                )
                app = state
                // Kelime setini her açılışta (QA modunda da) arka planda güncelle.
                Task { await state.refreshWords() }
                #if DEBUG
                if state.applyDebugLaunchArguments() { return }
                #endif
                await state.bootstrap()
            }
        }
    }
}
