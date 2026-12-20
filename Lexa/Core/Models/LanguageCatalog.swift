import Foundation
import SwiftUI
import UIKit

/// Öğrenilebilen diller ve seviyeler. Asıl kaynak Firebase Hosting'deki `catalog/v1.json`
/// (bkz. `CatalogSync`); en son indirilen kopya cihazda tutulur, hiç indirilmediyse
/// uygulamadaki yedek (`Resources/catalog.json`) kullanılır.
///
/// Yeni dil ya da seviye eklemek için sürüm gerekmez: kataloğa bir kayıt eklenir,
/// dilin kelime dosyası (`words`) Hosting'e konur ve `firebase deploy --only hosting` yapılır.
/// Okuma hataya dayanıklıdır: bozuk ya da tanınmayan bir kayıt atlanır, geri kalanı kullanılır.
struct LanguageCatalog: Codable, Equatable, Sendable {
    struct LevelInfo: Codable, Equatable, Sendable {
        let code: String
        /// Arayüz diline göre ad: {"tr": "Başlangıç", "en": "Beginner"}.
        var name: [String: String]?
        /// Seviye kutusu / filtre zemini (pastel). Koyu modda `tintDark`.
        var tint: String?
        var tintDark: String?
        /// Seviye noktası ve widget vurgusu (koyu ton).
        var color: String?
        /// Bir üst seviyeye geçmek için “Biliyorum” denmesi gereken kelime sayısı.
        var promotionTarget: Int?
    }

    struct LanguageInfo: Codable, Equatable, Sendable {
        let code: String
        /// Arayüz diline göre ad: {"tr": "Fransızca", "en": "French"}.
        var name: [String: String]?
        var nativeName: String?
        var flag: String?
        var tint: String?
        var tintDark: String?
        /// Sesli okuma ve konuşma tanıma için BCP-47 kodu (ör. "fr-FR").
        var speechCode: String?
        /// Bu dilde sunulan seviyeler (katalogdaki `levels` sırasıyla). Yoksa hepsi.
        var levels: [String]?
        var defaultLevel: String?
        /// Sınav hedefinde gösterilecek sınavlar (`Exam` kodları). Yoksa sınav hedefi sunulmaz.
        var exams: [String]?
        /// Harf Tahmini klavyesi (küçük harf). Yoksa Latin alfabesi.
        var alphabet: String?
        /// Bu dilde gizlenecek oyunlar (`GameKind` kodları, ör. ["hangman"]).
        var hiddenGames: [String]?
        /// Kelime dosyasının Hosting'deki yolu (ör. "words/v2/fr.json").
        var words: String?
        /// false: seçim listelerinde gösterilmez (o dili seçmiş kullanıcılar kullanmaya devam eder).
        var enabled: Bool?
        /// Bu dili göstermek için gereken en düşük uygulama derleme numarası (CFBundleVersion).
        var minBuild: Int?

        var isOffered: Bool {
            enabled != false && (minBuild ?? 0) <= CatalogSync.appBuild
        }
    }

    var version: Int?
    var levels: [LevelInfo]
    var languages: [LanguageInfo]

    init(version: Int? = nil, levels: [LevelInfo], languages: [LanguageInfo]) {
        self.version = version
        self.levels = levels
        self.languages = languages
    }

    enum CodingKeys: String, CodingKey { case version, levels, languages }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try? c.decodeIfPresent(Int.self, forKey: .version)
        levels = Self.unique((try? c.decode(Lossy<LevelInfo>.self, forKey: .levels).items) ?? []) { $0.code }
        languages = Self.unique((try? c.decode(Lossy<LanguageInfo>.self, forKey: .languages).items) ?? []) { $0.code }
    }

    /// Kullanılabilir bir katalog: en az bir dil ve bir seviye.
    var isUsable: Bool { !levels.isEmpty && !languages.isEmpty }

    func language(_ code: String) -> LanguageInfo? { languages.first { $0.code == code } }
    func level(_ code: String) -> LevelInfo? { levels.first { $0.code == code } }

    private static func unique<T>(_ items: [T], key: (T) -> String) -> [T] {
        var seen = Set<String>()
        return items.filter { !key($0).isEmpty && seen.insert(key($0)).inserted }
    }

    // MARK: Geçerli katalog

    private static let lock = NSLock()
    nonisolated(unsafe) private static var storage: LanguageCatalog = CatalogSync.initialCatalog()

    /// Uygulamanın kullandığı katalog (her iş parçacığından okunabilir).
    static var current: LanguageCatalog {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    /// Yeni kataloğu devreye alır; seviye renklerini widget için App Group'a yazar.
    static func install(_ catalog: LanguageCatalog) {
        guard catalog.isUsable else { return }
        lock.lock()
        storage = catalog
        lock.unlock()
        LevelColorStore.save(catalog.levels.reduce(into: [String: String]()) { result, level in
            if let color = level.color { result[level.code] = color }
        })
    }
}

/// Bir dizideki okunamayan öğeleri atlayarak okur (tek bozuk kayıt tüm dosyayı düşürmez).
struct Lossy<Element: Decodable>: Decodable {
    let items: [Element]

    private struct Skip: Decodable {}

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        var items: [Element] = []
        if let count = container.count { items.reserveCapacity(count) }
        while !container.isAtEnd {
            if let item = try? container.decode(Element.self) {
                items.append(item)
            } else {
                _ = try? container.decode(Skip.self)
            }
        }
        self.items = items
    }
}

// MARK: - Yerelleştirme ve renk yardımcıları

extension Dictionary where Key == String, Value == String {
    /// Arayüz dilindeki değer; yoksa İngilizce, o da yoksa Türkçe ya da ilk değer.
    var localized: String? {
        let code = AppLanguage.current.code
        for key in [code, "en", "tr"] {
            if let value = self[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty { return value }
        }
        return values.sorted().first { !$0.isEmpty }
    }
}

enum CatalogColor {
    /// "#RRGGBB" ya da "RRGGBB".
    static func hex(_ string: String?) -> UInt32? {
        guard var text = string?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return value
    }

    /// Açık / koyu moda göre renk. Koyu değer yoksa iki modda da açık değer kullanılır.
    static func color(light: String?, dark: String?) -> Color? {
        guard let lightValue = hex(light) else { return nil }
        guard let darkValue = hex(dark) else { return Color(hex: lightValue) }
        return Color(UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .dark ? darkValue : lightValue)
        })
    }

    /// Katalogda rengi olmayan kayıtlar için sırayla dönen pastel tonlar.
    static let pastels: [Color] = [LexaColor.mint, LexaColor.blue, LexaColor.lavender, LexaColor.pink, LexaColor.peach, LexaColor.cream]

    /// Aynı kod her zaman aynı tonu alır.
    static func fallback(for code: String) -> Color {
        let sum = code.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return pastels[sum % pastels.count]
    }
}

// MARK: - Senkron

/// Kataloğu Firebase Hosting'den indirir ve cihaza kaydeder (ETag: değişmediyse 304).
enum CatalogSync {
    /// Şema değişirse yeni sürüm (v2…) yayınlanır; eski uygulamalar v1'i okumaya devam eder.
    static var url: URL {
        #if DEBUG
        // QA: `-lexaCatalogURL http://localhost:8000/catalog/v1.json` deneme kataloğu kullanır.
        if let text = UserDefaults.standard.string(forKey: "lexaCatalogURL"), let custom = URL(string: text) { return custom }
        #endif
        return URL(string: "https://lexa-learning.web.app/catalog/v1.json")!
    }

    private static let etagKey = "lexa.catalog.etag"

    static let appBuild: Int = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("lexa-catalog-v1.json")
    }

    /// Cihazdaki son kopya → uygulamadaki yedek → (ikisi de okunamazsa) koddaki en küçük katalog.
    static func initialCatalog() -> LanguageCatalog {
        let catalog = cached() ?? bundled() ?? minimal
        LevelColorStore.save(catalog.levels.reduce(into: [String: String]()) { result, level in
            if let color = level.color { result[level.code] = color }
        })
        return catalog
    }

    static func decode(_ data: Data) -> LanguageCatalog? {
        guard let catalog = try? JSONDecoder().decode(LanguageCatalog.self, from: data), catalog.isUsable else { return nil }
        return catalog
    }

    private static func cached() -> LanguageCatalog? {
        (try? Data(contentsOf: cacheURL)).flatMap(decode)
    }

    static func bundled(_ bundle: Bundle = .main) -> LanguageCatalog? {
        guard let url = bundle.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    /// Yeni bir katalog indirildiyse onu döner; değişiklik yoksa ya da hata olursa nil.
    static func refresh() async -> LanguageCatalog? {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "lexaOfflineWords") { return nil }
        #endif
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        if cached() != nil, let etag = UserDefaults.standard.string(forKey: etagKey) {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let catalog = decode(data) else { return nil }
        try? data.write(to: cacheURL, options: .atomic)
        UserDefaults.standard.set(http.value(forHTTPHeaderField: "ETag"), forKey: etagKey)
        return catalog
    }

    /// Yedek dosya da okunamazsa: mevcut üç dil ve altı seviye.
    static let minimal = LanguageCatalog(
        version: 1,
        levels: [
            .init(code: "A1", name: ["tr": "Başlangıç", "en": "Beginner"], tint: "#BAE4D6", tintDark: "#1F3D35", color: "#2F6F62", promotionTarget: 150),
            .init(code: "A2", name: ["tr": "Temel", "en": "Elementary"], tint: "#BAD6F2", tintDark: "#1F3349", color: "#3D6E86", promotionTarget: 200),
            .init(code: "B1", name: ["tr": "Orta", "en": "Intermediate"], tint: "#D6CCEE", tintDark: "#2F2947", color: "#3E5680", promotionTarget: 250),
            .init(code: "B2", name: ["tr": "Orta Üstü", "en": "Upper intermediate"], tint: "#F4C6D8", tintDark: "#46273A", color: "#5C5278", promotionTarget: 300),
            .init(code: "C1", name: ["tr": "İleri", "en": "Advanced"], tint: "#F6D6BC", tintDark: "#47311F", color: "#8A5A3A", promotionTarget: 300),
            .init(code: "C2", name: ["tr": "Yetkin", "en": "Proficient"], tint: "#F6ECD0", tintDark: "#3E3722", color: "#8A4450", promotionTarget: 300)
        ],
        languages: [
            .init(code: "en", name: ["tr": "İngilizce", "en": "English"], nativeName: "English", flag: "🇬🇧", tint: "#A8D6CC",
                  speechCode: "en-US", defaultLevel: "B1", exams: ["ielts", "toefl", "yds"], words: "words/v2/en.json"),
            .init(code: "de", name: ["tr": "Almanca", "en": "German"], nativeName: "Deutsch", flag: "🇩🇪", tint: "#C6BAE2",
                  speechCode: "de-DE", defaultLevel: "B1", alphabet: "abcdefghijklmnopqrstuvwxyzß", words: "words/v2/de.json"),
            .init(code: "es", name: ["tr": "İspanyolca", "en": "Spanish"], nativeName: "Español", flag: "🇪🇸", tint: "#F2C6B0",
                  speechCode: "es-ES", defaultLevel: "B1", words: "words/v2/es.json")
        ]
    )
}
