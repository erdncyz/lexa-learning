import Foundation
import UserNotifications
import WidgetKit

extension SpeechService {
    func speak(_ text: String, lang: LearningLanguage, rate: Float = 0.45) {
        speak([text], language: lang.speechCode, rate: rate)
    }
}

/// "Günün kelimesi" yerel bildirimi. Sunucu (FCM) gerekmez.
/// Widget kelimesinden bağımsızdır: her gün için ayrı bir bildirim, o günün kelimesiyle kurulur.
@MainActor
final class NotificationService {
    struct DailyItem: Equatable {
        let date: DateComponents   // yıl, ay, gün, saat, dakika
        let wordId: String?
        let body: String
    }

    private let center = UNUserNotificationCenter.current()
    /// Eski sürümdeki tek, her gün tekrar eden bildirim.
    private let legacyIdentifier = "lexa-daily-word"
    private let prefix = "lexa-daily-word-"
    private var lastPlan: [DailyItem] = []
    private var generation = 0
    private var operation: Task<Void, Never>?

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    func requestPermission() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        if granted { await PushRegistration.adoptNotificationPermission() }
        return granted
    }

    /// Önümüzdeki günlerin bildirimlerini kurar. İşlemler sıraya alınır; iptal sonrası eski plan eklenemez.
    func scheduleDaily(_ plan: [DailyItem]) {
        guard plan != lastPlan else { return }
        lastPlan = plan
        generation += 1
        let expected = generation
        let previous = operation
        operation = Task { [weak self] in
            await previous?.value
            guard let self, self.generation == expected else { return }
            let status = await self.center.notificationSettings().authorizationStatus
            guard self.generation == expected else { return }
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
            await self.removeScheduled()
            guard allowed, self.generation == expected else {
                if !allowed { self.lastPlan = [] }
                return
            }
            for item in plan {
                guard self.generation == expected else { return }
                let content = UNMutableNotificationContent()
                content.title = "Lexa"
                content.body = item.body
                content.sound = .default
                if let wordId = item.wordId { content.userInfo = ["wordId": wordId] }
                let trigger = UNCalendarNotificationTrigger(dateMatching: item.date, repeats: false)
                let id = self.prefix + String(format: "%04d-%02d-%02d", item.date.year ?? 0, item.date.month ?? 0, item.date.day ?? 0)
                try? await self.center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            }
        }
    }

    func cancel() {
        lastPlan = []
        generation += 1
        let expected = generation
        let previous = operation
        operation = Task { [weak self] in
            await previous?.value
            guard let self, self.generation == expected else { return }
            await self.removeScheduled()
        }
    }

    private func removeScheduled() async {
        let ids = await center.pendingNotificationRequests().map(\.identifier)
            .filter { $0 == legacyIdentifier || $0.hasPrefix(prefix) }
        guard !ids.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

/// Widget'ın takvimini App Group'a yazar; değiştiyse widget zaman çizelgesini yeniler.
enum WidgetBridge {
    static func publish(_ snapshot: WidgetSnapshot) {
        guard snapshot != SharedStore.read() else { return }
        SharedStore.write(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Çıkış / hesap silmede eski hesabın widget içeriğini nötr duruma sıfırlar.
    static func reset() {
        SharedStore.clear()
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// Tek bildirim anahtarı: günün kelimesi (hesap tercihi `notifyOn`) ve LEXA duyuruları
/// (bu cihazın `PushRegistration.preference` tercihi) birlikte açılıp kapanır.
@MainActor
enum NotificationSwitch {
    static func isAllowed(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }

    static var announcements: Bool { UserDefaults.standard.bool(forKey: PushRegistration.preference) }

    /// Bu cihazda bildirimlerin tamamı açık mı.
    static func isOn(_ app: AppState, status: UNAuthorizationStatus) -> Bool {
        isAllowed(status) && app.data.notifyOn && announcements
    }

    /// İzin ister; verilirse tüm bildirimleri açar. İzin daha önce reddedildiyse sistem
    /// tekrar sormaz ve `false` döner (kullanıcı Ayarlar'a yönlendirilmeli).
    @discardableResult
    static func enable(_ app: AppState) async -> Bool {
        let granted = await app.notifications.requestPermission()
        if granted {
            app.update { $0.notifyOn = true }
            UserDefaults.standard.set(true, forKey: PushRegistration.preference)
        }
        app.rescheduleNotification()
        return granted
    }

    static func disable(_ app: AppState) {
        app.update { $0.notifyOn = false }
        UserDefaults.standard.set(false, forKey: PushRegistration.preference)
        app.rescheduleNotification()
    }
}

/// Bildirimleri kapalı olan kullanıcıya bir kez, sonra açana kadar haftada bir hatırlatma.
@MainActor
@Observable
final class NotificationReminder {
    static let shared = NotificationReminder()
    private static let shownKey = "lexa.notifyReminderShownAt"
    private static let interval: TimeInterval = 7 * 24 * 60 * 60

    var isPresented = false
    private(set) var permissionDenied = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    /// Hatırlatmanın gösterildiğini (veya kullanıcıya zaten sorulduğunu) kaydeder; sonraki bir hafta sonra.
    static func recordShown(_ date: Date = .now) {
        UserDefaults.standard.set(date.timeIntervalSince1970, forKey: shownKey)
    }

    private static var isDue: Bool {
        guard let last = UserDefaults.standard.object(forKey: shownKey) as? Double else { return true }
        return Date.now.timeIntervalSince1970 - last >= interval
    }

    func evaluate(app: AppState, blocked: @escaping @MainActor () -> Bool) {
        pending?.cancel()
        guard !isPresented, Self.isDue else { return }
        pending = Task { [weak self] in
            // Açılış animasyonu, reklam ve puanlama penceresinin önce yerleşmesini bekle.
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, let self, !self.isPresented, Self.isDue, !blocked() else { return }
            let status = await app.notifications.authorizationStatus()
            guard !Task.isCancelled, !blocked(), !NotificationSwitch.isOn(app, status: status) else { return }
            self.permissionDenied = status == .denied
            Self.recordShown()
            self.isPresented = true
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
    }
}
