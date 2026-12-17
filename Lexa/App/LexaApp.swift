import FirebaseCore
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
}

/// Duyuru tercihi bu kuruluma aittir, kullanıcı hesabıyla başka cihaza taşınmaz.
@MainActor
final class PushRegistration {
    nonisolated static let preference = "lexa.announcements"
    private let pendingRemoval = "lexa.fcmRegistration"
    private var operation: Task<Void, Never>?
    private var enabled = false
    private var registeredToken: Data?

    func refresh() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        guard !Task.isCancelled else { return }
        let allowed = status == .authorized || status == .provisional || status == .ephemeral
        enabled = allowed && UserDefaults.standard.bool(forKey: Self.preference)
        if enabled {
            UIApplication.shared.registerForRemoteNotifications()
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
                    try await messaging.subscribe(toTopic: "lexa_announcements")
                } else {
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

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    let push = PushRegistration()

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        push.receivedAPNsToken(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("APNs kaydı başarısız (%ld)", (error as NSError).code)
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        FirebaseApp.configure()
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
            // Google giriş penceresi kapandıktan sonra sonucu uygulamaya geri verir.
            .onOpenURL { url in _ = GIDSignIn.sharedInstance.handle(url) }
            .onAppear { appearance.apply() }
            .onChange(of: app?.adAudience, initial: true) { _, audience in
                LexaAds.shared.observeSettings(for: audience)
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
