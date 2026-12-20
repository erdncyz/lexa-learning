import GoogleMobileAds
import UIKit
import UserMessagingPlatform

/// Ödüllü reklam: kullanıcı kendi isteğiyle izler, sonunda ödül verilir (sapan oyununda +1 can).
/// Firestore `config/ads` içinde `enabled` ve `rewarded_enabled` açıksa ve reklam birimi
/// tanımlıysa çalışır; aksi hâlde buton hiç görünmez.
@MainActor
@Observable
final class RewardedAds: NSObject, FullScreenContentDelegate {
    static let shared = RewardedAds()

    private(set) var isReady = false
    private(set) var isPresenting = false
    @ObservationIgnored private var ad: RewardedAd?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var earned = false
    @ObservationIgnored private var completion: ((Bool) -> Void)?

    /// Reklam ayarı bu kullanıcı için ödüllü reklama izin veriyor mu?
    var isAvailable: Bool {
        #if DEBUG
        // QA: `-lexaRewardTest YES` Firestore ayarı olmadan Google'ın test reklamını açar.
        if UserDefaults.standard.bool(forKey: "lexaRewardTest") { return true }
        #endif
        return LexaAds.shared.allows(.rewarded)
    }

    /// Reklamı önceden yükler (oyun açılınca çağrılır; gösterim anında beklenmez).
    func preload() {
        guard isAvailable, ad == nil, loading == nil else { return }
        loading = Task { [weak self] in
            defer { self?.loading = nil }
            let ads = LexaAds.shared
            guard let id = ads.unitID(for: .rewarded) else { return }
            #if DEBUG
            let testing = UserDefaults.standard.bool(forKey: "lexaRewardTest")
            if testing { _ = await MobileAds.shared.start() } else {
                guard await ads.prepare(allowForm: false) else { return }
            }
            #else
            guard await ads.prepare(allowForm: false) else { return }
            #endif
            guard !Task.isCancelled, let self else { return }
            do {
                let loaded = try await RewardedAd.load(with: id, request: Request())
                guard self.isAvailable else { return }
                loaded.fullScreenContentDelegate = self
                self.ad = loaded
                self.isReady = true
            } catch {
                #if DEBUG
                NSLog("AdMob rewarded: %@", error.localizedDescription)
                #endif
            }
        }
    }

    /// Reklamı gösterir. `completion(true)`: kullanıcı ödülü hak etti (reklam kapandıktan sonra çağrılır).
    func present(completion: @escaping (Bool) -> Void) {
        guard let ad, !isPresenting, let root = Self.topViewController(),
              (try? ad.canPresent(from: root)) != nil else {
            completion(false)
            return
        }
        earned = false
        self.completion = completion
        isPresenting = true
        ad.present(from: root) { [weak self] in
            self?.earned = true
        }
    }

    private func finish() {
        let reward = earned
        let done = completion
        ad = nil
        isReady = false
        isPresenting = false
        completion = nil
        earned = false
        done?(reward)
        preload()
    }

    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { @MainActor in self.finish() }
    }

    nonisolated func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { @MainActor in self.finish() }
    }

    /// Tam ekran açılan oyun ekranının üstünden sunmak için en üstteki ekran.
    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }
}
