import Foundation

enum AppLanguage: String, CaseIterable {
    case system, tr, en

    static let storageKey = "interfaceLanguage"
    static let store = UserDefaults(suiteName: SharedStore.appGroup) ?? .standard

    static var current: Self {
        store.string(forKey: storageKey).flatMap(Self.init(rawValue:)) ?? .system
    }

    var code: String {
        guard self == .system else { return rawValue }
        let preferred = Locale.preferredLanguages.first ?? "en"
        return Locale(identifier: preferred).language.languageCode?.identifier == "tr" ? "tr" : "en"
    }

    var locale: Locale { Locale(identifier: code) }

    var title: String {
        switch self {
        case .system: L10n.text("Cihaz dili")
        case .tr: "Türkçe (TR)"
        case .en: "English (EN)"
        }
    }
}

enum L10n {
    // SwiftUI dışındaki servisler ve widget da profildeki seçimi kullanır.
    private static let bundles = ["tr", "en"].reduce(into: [String: Bundle]()) { result, code in
        if let path = Bundle.main.path(forResource: code, ofType: "lproj") {
            result[code] = Bundle(path: path)
        }
    }

    static func wordCount(_ count: Int) -> String {
        count == 1 ? text("word.singular") : text("%@ kelime", "\(count)")
    }

    static func percent(_ value: Int) -> String {
        AppLanguage.current.code == "tr" ? "%\(value)" : "\(value)%"
    }

    static func text(_ key: String, _ arguments: String...) -> String {
        let bundle = bundles[AppLanguage.current.code]
        let format = bundle?.localizedString(forKey: key, value: key, table: "Interface") ?? key
        return arguments.isEmpty ? format : String(format: format, arguments: arguments)
    }
}
