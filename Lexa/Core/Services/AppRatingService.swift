import Foundation
import Observation
import SwiftUI
import UIKit

/// Uygulama puanlama penceresinin gösterim zamanlamasını cihazda saklar.
/// - Kullanıcı puanlarsa bir daha gösterilmez.
/// - Puanlamadan kapatırsa 3 gün sonra tekrar gösterilir.
struct AppRatingSchedule {
    static let retryDays = 3

    private enum Key {
        static let hasRated = "lexa.rating.hasRated"
        static let nextPromptAt = "lexa.rating.nextPromptAt"
        static let lastRating = "lexa.rating.lastRating"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
    }

    var hasRated: Bool {
        defaults.bool(forKey: Key.hasRated)
    }

    var lastRating: Int? {
        let value = defaults.integer(forKey: Key.lastRating)
        return (1...5).contains(value) ? value : nil
    }

    var nextPromptAt: Date? {
        guard let timestamp = defaults.object(forKey: Key.nextPromptAt) as? Double else { return nil }
        return Date(timeIntervalSince1970: timestamp)
    }

    func shouldPrompt(at now: Date = Date()) -> Bool {
        guard !hasRated else { return false }
        guard let next = nextPromptAt else { return true }
        return now >= next
    }

    /// Pencere açıldığı anda 3 günlük bekleme süresi başlatılır; kullanıcı
    /// uygulamayı kapatıp yeniden açsa bile üst üste gösterilmez.
    func recordPresented(at now: Date = Date()) {
        guard !hasRated else { return }
        defaults.set(snoozeDate(from: now).timeIntervalSince1970, forKey: Key.nextPromptAt)
    }

    /// Kullanıcı puanlamadan kapattı: 3 gün sonra tekrar göster.
    func recordDismissed(at now: Date = Date()) {
        guard !hasRated else { return }
        defaults.set(snoozeDate(from: now).timeIntervalSince1970, forKey: Key.nextPromptAt)
    }

    /// Kullanıcı puanladı: bir daha hiç gösterme.
    func recordRated(stars: Int, at now: Date = Date()) {
        let clamped = min(max(stars, 1), 5)
        defaults.set(true, forKey: Key.hasRated)
        defaults.set(clamped, forKey: Key.lastRating)
        defaults.removeObject(forKey: Key.nextPromptAt)
    }

    private func snoozeDate(from now: Date) -> Date {
        calendar.date(byAdding: .day, value: Self.retryDays, to: now)
            ?? now.addingTimeInterval(TimeInterval(Self.retryDays * 86_400))
    }
}

/// Ana ekran hazır olduğunda puanlama penceresini yöneten denetleyici.
@MainActor
@Observable
final class AppRatingPrompt {
    static let shared = AppRatingPrompt()

    private(set) var isPresented = false
    /// Demo ekran görüntülerinde otomatik açılmayı bastırır (`-lexaRate YES` ile açılabilir).
    var suppressAutomatic = false

    @ObservationIgnored private let schedule: AppRatingSchedule
    @ObservationIgnored private var pendingTask: Task<Void, Never>?
    @ObservationIgnored private var isDebugPreview = false

    init(schedule: AppRatingSchedule = AppRatingSchedule()) {
        self.schedule = schedule
    }

    func evaluate(appPhase: AppState.Phase, scenePhase: ScenePhase) {
        pendingTask?.cancel()
        pendingTask = nil

        guard !isPresented, !suppressAutomatic,
              appPhase == .main, scenePhase == .active,
              !isBlockedByOverlay,
              schedule.shouldPrompt() else { return }

        pendingTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, let self else { return }
            guard !self.isPresented, !self.suppressAutomatic,
                  !self.isBlockedByOverlay,
                  self.schedule.shouldPrompt() else { return }
            self.isDebugPreview = false
            self.schedule.recordPresented()
            withAnimation(LexaMotion.spring) {
                self.isPresented = true
            }
        }
    }

    func cancelPending() {
        pendingTask?.cancel()
        pendingTask = nil
    }

    func submitRating(_ stars: Int) {
        cancelPending()
        if !isDebugPreview {
            schedule.recordRated(stars: stars)
        }
        isDebugPreview = false
        withAnimation(LexaMotion.base) {
            isPresented = false
        }
    }

    func dismissWithoutRating() {
        cancelPending()
        if !isDebugPreview {
            schedule.recordDismissed()
        }
        isDebugPreview = false
        withAnimation(LexaMotion.base) {
            isPresented = false
        }
    }

    #if DEBUG
    func presentForDebug() {
        cancelPending()
        isDebugPreview = true
        isPresented = true
    }
    #endif

    private var isBlockedByOverlay: Bool {
        if OpeningAds.shared.waiting || OpeningAds.shared.isPresenting || OpeningAds.shared.splashVisible { return true }
        if AppRouter.shared.showDailyWord { return true }
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let root = activeScene?.keyWindow?.rootViewController,
           root.presentedViewController != nil {
            return true
        }
        return false
    }
}
