import SwiftUI

enum LearningLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case en, de, es

    var id: String { rawValue }

    var name: String {
        switch self {
        case .en: L10n.text("İngilizce")
        case .de: L10n.text("Almanca")
        case .es: L10n.text("İspanyolca")
        }
    }

    var nativeName: String {
        switch self {
        case .en: "English"
        case .de: "Deutsch"
        case .es: "Español"
        }
    }

    var flag: String {
        switch self {
        case .en: "🇬🇧"
        case .de: "🇩🇪"
        case .es: "🇪🇸"
        }
    }

    var tint: Color {
        switch self {
        case .en: Color(red: 168 / 255, green: 214 / 255, blue: 204 / 255)
        case .de: Color(red: 198 / 255, green: 186 / 255, blue: 226 / 255)
        case .es: Color(red: 242 / 255, green: 198 / 255, blue: 176 / 255)
        }
    }

    /// AVSpeechSynthesizer ses kodu
    var speechCode: String {
        switch self {
        case .en: "en-US"
        case .de: "de-DE"
        case .es: "es-ES"
        }
    }

    /// Terim aramalarında büyük/küçük harf kuralı için hedef dilin yerel ayarı (ör. İngilizce "I" → "i").
    var locale: Locale { Locale(identifier: speechCode) }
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
        !(self == .en && learning == .en)
    }

    /// İlk kurulumda önerilen seçim: arayüz İngilizceyse İngilizce, değilse Türkçe
    /// (İngilizce öğrenene İngilizce önerilmez).
    static func suggested(for learning: LearningLanguage?) -> Self {
        AppLanguage.current.code == "en" && ExplanationLanguage.en.isAvailable(for: learning) ? .en : .tr
    }
}

enum Level: String, Codable, CaseIterable, Identifiable, Comparable, Sendable {
    case a1 = "A1", a2 = "A2", b1 = "B1", b2 = "B2", c1 = "C1", c2 = "C2"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .a1: L10n.text("Başlangıç")
        case .a2: L10n.text("Temel")
        case .b1: L10n.text("Orta")
        case .b2: L10n.text("Orta Üstü")
        case .c1: L10n.text("İleri")
        case .c2: L10n.text("Yetkin")
        }
    }

    var tint: Color {
        switch self {
        case .a1: LexaColor.mint
        case .a2: LexaColor.blue
        case .b1: LexaColor.lavender
        case .b2: LexaColor.pink
        case .c1: LexaColor.peach
        case .c2: LexaColor.cream
        }
    }

    var index: Int { Level.allCases.firstIndex(of: self) ?? 0 }

    /// Bir üst seviyeye geçmek için bu seviyede “Biliyorum” denmesi gereken kelime sayısı.
    /// Seviyedeki kelime sayısı bundan azsa hepsi yeterlidir.
    var promotionTarget: Int {
        switch self {
        case .a1: 150
        case .a2: 200
        case .b1: 250
        case .b2, .c1, .c2: 300
        }
    }

    static func < (lhs: Level, rhs: Level) -> Bool { lhs.index < rhs.index }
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

    /// Sınav hedefi yalnızca İngilizce için sunulur.
    static func options(for lang: LearningLanguage) -> [LearningGoal] {
        lang == .en ? [.exam, .dailyConversation, .vocabularyGrowth] : [.dailyConversation, .vocabularyGrowth]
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
