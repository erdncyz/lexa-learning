import Foundation

/// Pratik > Oyun sekmesindeki kelime oyunları. Hepsi aynı kurallarla çalışır
/// (8 soru, 3 can, ödüllü reklamla +1 can); yalnız sahne ve kontrol değişir.
enum GameKind: String, CaseIterable, Identifiable {
    case slingshot, basketball, balloon, penalty, fruit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slingshot: L10n.text("Sapan Oyunu")
        case .basketball: L10n.text("Basket Atışı")
        case .balloon: L10n.text("Balon Patlatma")
        case .penalty: L10n.text("Penaltı")
        case .fruit: L10n.text("Meyve Yakalama")
        }
    }

    var summary: String {
        switch self {
        case .slingshot: L10n.text("Sapanı ger, doğru cevabın üstündeki karakteri vur.")
        case .basketball: L10n.text("Topu fırlat, doğru cevabın yazdığı potaya at.")
        case .balloon: L10n.text("Yükselen balonlardan doğru olanı dartla patlat.")
        case .penalty: L10n.text("Kaleciyi geç, topu doğru cevabın köşesine gönder.")
        case .fruit: L10n.text("Sepeti kaydır, doğru cevabın yazdığı meyveyi yakala.")
        }
    }

    /// Oyunun başında altta gösterilen kısa ipucu.
    var hint: String {
        switch self {
        case .slingshot: L10n.text("Ekranda geriye doğru çek, bırak ve doğru cevabı vur")
        case .basketball: L10n.text("Topu parmağınla yukarı doğru fırlat")
        case .balloon: L10n.text("Ekrana dokun, dart oraya fırlar")
        case .penalty: L10n.text("Topu kaleye doğru kaydır; eğri kaydırırsan falso verir")
        case .fruit: L10n.text("Sepeti sağa sola kaydır")
        }
    }

    func instruction(forward: Bool) -> String {
        switch self {
        case .slingshot, .balloon:
            forward ? L10n.text("Doğru anlamı vur!") : L10n.text("Doğru kelimeyi vur!")
        case .basketball, .penalty:
            forward ? L10n.text("Doğru anlama at!") : L10n.text("Doğru kelimeye at!")
        case .fruit:
            forward ? L10n.text("Doğru anlamı yakala!") : L10n.text("Doğru kelimeyi yakala!")
        }
    }

    /// Soru başına sınırlı atış/dart/şut var mı? (Meyve yakalamada yok.)
    var usesShots: Bool { self != .fruit }

    /// Rekor anahtarı: sapan oyununun eski anahtarı korunur.
    var bestKey: String { "lexa.game.\(rawValue).best" }
}
