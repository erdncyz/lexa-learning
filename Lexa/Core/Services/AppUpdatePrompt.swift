import Foundation
import Observation
import UIKit

/// App Store'da daha yeni bir sürüm varsa kullanıcıya güncellemek isteyip istemediğini sorar.
/// - "Güncelle" App Store sayfasını açar.
/// - "Daha Sonra" denirse (ya da uygulama kapatılırsa) 3 gün sonra tekrar sorulur.
@MainActor
@Observable
final class AppUpdatePrompt {
    static let shared = AppUpdatePrompt()
    static let appStoreID = "6836081576"
    static let retryInterval: TimeInterval = 3 * 24 * 60 * 60
    private static let nextPromptKey = "lexa.update.nextPromptAt"

    var isPresented = false
    /// App Store'daki sürüm; uyarı metninde gösterilir.
    private(set) var storeVersion = ""
    @ObservationIgnored private var pending: Task<Void, Never>?

    static var storeURL: URL {
        URL(string: "itms-apps://apps.apple.com/app/id\(appStoreID)")!
    }

    private static var isDue: Bool {
        #if DEBUG
        if debugStoreVersion != nil { return true }
        #endif
        guard let next = UserDefaults.standard.object(forKey: nextPromptKey) as? Double else { return true }
        return Date.now.timeIntervalSince1970 >= next
    }

    /// Uyarı gösterildiği anda 3 günlük bekleme başlar; kullanıcı uygulamayı kapatıp açsa da
    /// art arda sorulmaz.
    private static func recordShown(_ date: Date = .now) {
        UserDefaults.standard.set(date.addingTimeInterval(retryInterval).timeIntervalSince1970, forKey: nextPromptKey)
    }

    func evaluate(blocked: @escaping @MainActor () -> Bool) {
        pending?.cancel()
        guard !isPresented, Self.isDue else { return }
        pending = Task { [weak self] in
            // Açılış animasyonu ve reklamın yerleşmesini bekle.
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, Self.isDue, !blocked() else { return }
            guard let latest = await Self.fetchStoreRelease() else { return }
            guard !Task.isCancelled, let self, !self.isPresented, Self.isDue, !blocked(),
                  Self.isNewer(latest.version, than: Self.installedVersion),
                  Self.deviceSupports(latest.minimumOS) else { return }
            self.storeVersion = latest.version
            Self.recordShown()
            self.isPresented = true
        }
    }

    func cancel() {
        pending?.cancel()
        pending = nil
    }

    // MARK: - Sürüm bilgisi

    private struct StoreRelease {
        let version: String
        let minimumOS: String?
    }

    private struct LookupResponse: Decodable {
        struct Result: Decodable {
            let version: String
            let minimumOsVersion: String?
        }
        let results: [Result]
    }

    static var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    /// Apple'ın herkese açık arama servisi. Uygulama her ülkede yayında olmayabileceği için
    /// önce cihazın bölgesinde, bulunamazsa bölge belirtmeden aranır.
    private static func fetchStoreRelease() async -> StoreRelease? {
        #if DEBUG
        if let version = debugStoreVersion { return StoreRelease(version: version, minimumOS: nil) }
        #endif
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let regions = [Locale.current.region?.identifier.lowercased(), nil]
        for region in regions {
            var components = URLComponents(string: "https://itunes.apple.com/lookup")!
            components.queryItems = [
                URLQueryItem(name: "bundleId", value: bundleID),
                // Sonuçlar önbelleğe alındığı için yeni sürümün daha erken görünmesini sağlar.
                URLQueryItem(name: "t", value: String(Int(Date.now.timeIntervalSince1970 / 3600))),
            ]
            if let region { components.queryItems?.append(URLQueryItem(name: "country", value: region)) }
            guard let url = components.url else { continue }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.httpMethod = "GET"
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let decoded = try? JSONDecoder().decode(LookupResponse.self, from: data),
                  let first = decoded.results.first else { continue }
            return StoreRelease(version: first.version, minimumOS: first.minimumOsVersion)
        }
        return nil
    }

    /// "1.0.10" > "1.0.9" gibi bölüm bölüm sayısal karşılaştırma.
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    /// Yeni sürüm bu cihazın iOS sürümünü desteklemiyorsa sormanın anlamı yok.
    private static func deviceSupports(_ minimumOS: String?) -> Bool {
        guard let minimumOS else { return true }
        return !isNewer(minimumOS, than: UIDevice.current.systemVersion)
    }

    #if DEBUG
    /// `-lexaStoreVersion 9.9.9`: App Store'da o sürüm varmış gibi davranır ve 3 günlük beklemeyi atlar.
    private static var debugStoreVersion: String? {
        UserDefaults.standard.string(forKey: "lexaStoreVersion")
    }
    #endif
}
