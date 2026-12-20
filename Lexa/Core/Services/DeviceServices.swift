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
