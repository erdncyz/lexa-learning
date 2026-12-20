import SwiftUI

/// Öğrenilen dil. Liste ve özellikler `LanguageCatalog`'dan gelir; böylece yeni dil
/// sürüm çıkmadan eklenebilir. Katalogda olmayan bir kod da (ör. daha yeni bir sürümde
/// seçilmiş dil) okunur ve güvenli varsayılanlarla gösterilir.
struct LearningLanguage: RawRepresentable, Codable, Hashable, Identifiable, Sendable {
    let rawValue: String

    init?(rawValue: String) {
        let code = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return nil }
        self.rawValue = code
    }

    private init(_ code: String) { rawValue = code }

    static let en = LearningLanguage("en")
    static let de = LearningLanguage("de")
    static let es = LearningLanguage("es")

    var id: String { rawValue }

    /// Katalogdaki tüm diller (gizlenenler dahil).
    static var allCases: [LearningLanguage] {
        LanguageCatalog.current.languages.map { LearningLanguage($0.code) }
    }

    /// Seçim listelerinde gösterilen diller. Gizlenmiş ya da bu sürümde desteklenmeyen bir dili
    /// seçmiş kullanıcı için o dil de listede kalır (seçimi kaybolmaz).
    static func selectable(including current: LearningLanguage? = nil) -> [LearningLanguage] {
        let catalog = LanguageCatalog.current
        return catalog.languages.compactMap { info in
            info.isOffered || info.code == current?.rawValue ? LearningLanguage(info.code) : nil
        }
    }

    private var info: LanguageCatalog.LanguageInfo? { LanguageCatalog.current.language(rawValue) }

    var name: String {
        info?.name?.localized ?? Locale(identifier: AppLanguage.current.code).localizedString(forLanguageCode: rawValue)?
            .capitalized(with: AppLanguage.current.locale) ?? rawValue.uppercased()
    }

    var nativeName: String {
        if let native = info?.nativeName?.trimmingCharacters(in: .whitespacesAndNewlines), !native.isEmpty { return native }
        return Locale(identifier: rawValue).localizedString(forLanguageCode: rawValue)?
            .capitalized(with: Locale(identifier: rawValue)) ?? rawValue.uppercased()
    }

    var flag: String {
        if let flag = info?.flag?.trimmingCharacters(in: .whitespacesAndNewlines), !flag.isEmpty { return flag }
        return "🌐"
    }

    var tint: Color {
        CatalogColor.color(light: info?.tint, dark: info?.tintDark) ?? CatalogColor.fallback(for: rawValue)
    }

    /// AVSpeechSynthesizer / konuşma tanıma kodu
    var speechCode: String {
        if let code = info?.speechCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty { return code }
        return rawValue
    }

    /// Terim aramalarında büyük/küçük harf kuralı için hedef dilin yerel ayarı (ör. İngilizce "I" → "i").
    var locale: Locale { Locale(identifier: speechCode) }

    /// Bu dilde sunulan seviyeler (katalog sırasıyla). Katalog boş liste verirse tüm seviyeler.
    var levels: [Level] {
        let all = Level.allCases
        guard let codes = info?.levels else { return all }
        let allowed = Set(codes)
        let filtered = all.filter { allowed.contains($0.rawValue) }
        return filtered.isEmpty ? all : filtered
    }

    /// Seviye seçilmemişse kullanılan seviye.
    var defaultLevel: Level {
        let options = levels
        if let code = info?.defaultLevel, let level = options.first(where: { $0.rawValue == code }) { return level }
        if let b1 = options.first(where: { $0 == .b1 }) { return b1 }
        return options[options.count / 2]
    }

    /// Kayıtlı seviyeyi bu dile uyarlar: dilde yoksa en yakın seviye, hiç yoksa varsayılan.
    func resolve(_ level: Level?) -> Level {
        let options = levels
        guard let level else { return defaultLevel }
        if options.contains(level) { return level }
        return options.min { abs($0.index - level.index) < abs($1.index - level.index) } ?? defaultLevel
    }

    /// Sınav hedefinde sunulan sınavlar. Boşsa sınav hedefi gösterilmez.
    var exams: [Exam] {
        (info?.exams ?? []).compactMap { Exam(rawValue: $0.lowercased()) }
    }

    /// Harf Tahmini klavyesi.
    var alphabet: [String] {
        let letters = info?.alphabet ?? "abcdefghijklmnopqrstuvwxyz"
        var seen = Set<String>()
        return letters.filter(\.isLetter).map { String($0).lowercased() }.filter { seen.insert($0).inserted }
    }

    /// Bu dilde oynanabilen oyunlar.
    var games: [GameKind] {
        let hidden = Set(info?.hiddenGames ?? [])
        return GameKind.allCases.filter { !hidden.contains($0.rawValue) }
    }

    /// Kelime dosyasının Hosting yolu.
    var wordsPath: String? { info?.words }
}

/// Kelime anlamı, tanımı ve açıklamalarının gösterileceği dil.
/// Arayüz dilinden (`AppLanguage`) bağımsızdır.
enum ExplanationLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case tr, en

    var id: String { rawValue }

    var name: String {
        switch self {
        case .tr: L10n.text("Türkçe")
        case .en: L10n.text("İngilizce")
        }
    }

    var nativeName: String {
        switch self {
        case .tr: "Türkçe"
        case .en: "English"
        }
    }

    var flag: String {
        switch self {
        case .tr: "🇹🇷"
        case .en: "🇬🇧"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    /// Açıklama dili öğrenilen dille aynı olamaz: İngilizce öğrenirken yalnızca Türkçe seçilebilir.
    func isAvailable(for learning: LearningLanguage?) -> Bool {
        learning?.rawValue != rawValue
    }

    /// İlk kurulumda önerilen seçim: arayüz İngilizceyse İngilizce, değilse Türkçe
    /// (İngilizce öğrenene İngilizce önerilmez).
    static func suggested(for learning: LearningLanguage?) -> Self {
        AppLanguage.current.code == "en" && ExplanationLanguage.en.isAvailable(for: learning) ? .en : .tr
    }
}

/// Kelime seviyesi. Liste ve özellikler `LanguageCatalog`'dan gelir (sıralama katalog sırasıdır).
struct Level: RawRepresentable, Codable, Hashable, Identifiable, Comparable, Sendable {
    let rawValue: String

    init?(rawValue: String) {
        let code = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return nil }
        self.rawValue = code
    }

    private init(_ code: String) { rawValue = code }

    static let a1 = Level("A1"), a2 = Level("A2"), b1 = Level("B1"), b2 = Level("B2"), c1 = Level("C1"), c2 = Level("C2")

    var id: String { rawValue }

    /// Katalogdaki tüm seviyeler, sırayla.
    static var allCases: [Level] {
        LanguageCatalog.current.levels.map { Level($0.code) }
    }

    private var info: LanguageCatalog.LevelInfo? { LanguageCatalog.current.level(rawValue) }

    var name: String { info?.name?.localized ?? rawValue }

    var tint: Color {
        CatalogColor.color(light: info?.tint, dark: info?.tintDark) ?? CatalogColor.fallback(for: rawValue)
    }

    /// Katalogdaki sıra; katalogda olmayan seviye en sona düşer.
    var index: Int {
        let levels = LanguageCatalog.current.levels
        return levels.firstIndex { $0.code == rawValue } ?? levels.count
    }

    /// Bir üst seviyeye geçmek için bu seviyede “Biliyorum” denmesi gereken kelime sayısı.
    /// Seviyedeki kelime sayısı bundan azsa hepsi yeterlidir.
    var promotionTarget: Int { max(1, info?.promotionTarget ?? 300) }

    static func < (lhs: Level, rhs: Level) -> Bool {
        let l = lhs.index, r = rhs.index
        return l == r ? lhs.rawValue < rhs.rawValue : l < r
    }
}

/// Genel kelime havuzunda mevcut seviyedeki ilerleme (Bugün başlığında gösterilir).
struct LevelProgress: Equatable {
    let level: Level
    let known: Int
    let target: Int
    let next: Level?

    var fraction: Double { target > 0 ? min(1, Double(known) / Double(target)) : 0 }
    var isReached: Bool { known >= target }
}

enum LearningGoal: String, Codable, CaseIterable, Identifiable, Sendable {
    case exam
    case dailyConversation = "daily_conversation"
    case vocabularyGrowth = "vocabulary_growth"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .exam: L10n.text("Sınava hazırlanıyorum")
        case .dailyConversation: L10n.text("Günlük konuşma")
        case .vocabularyGrowth: L10n.text("Kelime dağarcığımı geliştirmek")
        }
    }

    var subtitle: String {
        switch self {
        case .exam: L10n.text("IELTS veya TOEFL için kelime öğren.")
        case .dailyConversation: L10n.text("Günlük hayatta kullanabileceğin kelimeleri keşfet.")
        case .vocabularyGrowth: L10n.text("Seviyene uygun yeni kelimeler öğren.")
        }
    }

    var symbol: String {
        switch self {
        case .exam: "graduationcap"
        case .dailyConversation: "bubble.left"
        case .vocabularyGrowth: "book"
        }
    }

    /// Sınav hedefi yalnızca katalogda sınavı olan dillerde sunulur.
    static func options(for lang: LearningLanguage) -> [LearningGoal] {
        lang.exams.isEmpty ? [.dailyConversation, .vocabularyGrowth] : [.exam, .dailyConversation, .vocabularyGrowth]
    }
}

enum Exam: String, Codable, CaseIterable, Identifiable, Sendable {
    case ielts, toefl, yds
    var id: String { rawValue }
    var name: String {
        switch self {
        case .ielts: "IELTS"
        case .toefl: "TOEFL"
        case .yds: "YDS / YÖKDİL"
        }
    }

    /// Kelime setindeki etiket (`exams` alanı) — büyük harf: IELTS, TOEFL, YDS.
    var tag: String { rawValue.uppercased() }
}

enum RefreshOption: Int, Codable, CaseIterable, Identifiable, Sendable {
    case halfHour = 30, hourly = 60, threeHours = 180, daily = 1440

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .halfHour: L10n.text("30 dakikada bir")
        case .hourly: L10n.text("Saatte bir")
        case .threeHours: L10n.text("3 saatte bir")
        case .daily: L10n.text("Günde bir")
        }
    }

    var shortName: String {
        switch self {
        case .halfHour: L10n.text("30 dk")
        case .hourly: L10n.text("1 saat")
        case .threeHours: L10n.text("3 saat")
        case .daily: L10n.text("1 gün")
        }
    }

    var subtitle: String {
        switch self {
        case .halfHour: L10n.text("Sık sık yeni kelimeler keşfet.")
        case .hourly: L10n.text("Gün boyunca düzenli öğren.")
        case .threeHours: L10n.text("Kelimelere daha fazla zaman ayır.")
        case .daily: L10n.text("Her gün yeni bir kelimeyle tanış.")
        }
    }

    var symbol: String {
        switch self {
        case .halfHour: "bolt"
        case .hourly: "clock"
        case .threeHours: "sun.max"
        case .daily: "calendar"
        }
    }

    var tint: Color {
        switch self {
        case .halfHour: LexaColor.mint
        case .hourly: LexaColor.blue
        case .threeHours: LexaColor.lavender
        case .daily: LexaColor.pink
        }
    }
}
