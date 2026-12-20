import Foundation

/// Pratik > Oyun sekmesindeki kelime oyunları. Hepsi aynı kurallarla çalışır
/// (8 soru, 3 can, ödüllü reklamla +1 can); yalnız sahne ve kontrol değişir.
/// Bulmaca oyunları (`isPuzzle`) SpriteKit sahnesi yerine SwiftUI ile çizilir.
enum GameKind: String, CaseIterable, Identifiable {
    case slingshot, basketball, balloon, penalty, fruit
    case hangman, riddle, listen
    case sentence, speak, fast

    /// Hedef vurma yerine yazım, ipucu, dinleme, cümle ve konuşma üzerine kurulu oyunlar.
    var isPuzzle: Bool {
        switch self {
        case .hangman, .riddle, .listen, .sentence, .speak, .fast: true
        default: false
        }
    }

    /// Süreye karşı oynanır: can yerine saat, yanlış cevap süre götürür.
    var isTimed: Bool { self == .fast }

    /// Oyundaki soru sayısı. Hızlı turda süre bitene kadar yetecek kadar kart hazırlanır.
    var questionCount: Int { isTimed ? 60 : 8 }

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slingshot: L10n.text("Sapan Oyunu")
        case .basketball: L10n.text("Basket Atışı")
        case .balloon: L10n.text("Balon Patlatma")
        case .penalty: L10n.text("Penaltı")
        case .fruit: L10n.text("Meyve Yakalama")
        case .hangman: L10n.text("Harf Tahmini")
        case .riddle: L10n.text("Bilmece")
        case .listen: L10n.text("Dinle ve Bul")
        case .sentence: L10n.text("Cümle Kur")
        case .speak: L10n.text("Söyle Bakalım")
        case .fast: L10n.text("Hızlı Tur")
        }
    }

    var summary: String {
        switch self {
        case .slingshot: L10n.text("Sapanı ger, doğru cevabın üstündeki karakteri vur.")
        case .basketball: L10n.text("Topu fırlat, doğru cevabın yazdığı potaya at.")
        case .balloon: L10n.text("Yükselen balonlardan doğru olanı dartla patlat.")
        case .penalty: L10n.text("Kaleciyi geç, topu doğru cevabın köşesine gönder.")
        case .fruit: L10n.text("Sepeti kaydır, doğru cevabın yazdığı meyveyi yakala.")
        case .hangman: L10n.text("Anlamdan yola çık, kelimeyi harf harf tahmin et. Balonlar bitmeden bul.")
        case .riddle: L10n.text("İpuçları tek tek açılır. Ne kadar az ipucuyla bilirsen o kadar çok puan.")
        case .listen: L10n.text("Kelimeyi dinle, doğru yazılışı seç.")
        case .sentence: L10n.text("Karışık kelimeleri doğru sıraya diz, cümleyi kur.")
        case .speak: L10n.text("Kelimeyi sesli söyle, telaffuzun doğru mu öğren.")
        case .fast: L10n.text("60 saniye: anlam doğruysa sağa, yanlışsa sola kaydır.")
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
        case .hangman: L10n.text("Harflere dokunarak tahmin et")
        case .riddle: L10n.text("Bilemezsen yeni ipucu aç")
        case .listen: L10n.text("Hoparlöre dokunup tekrar dinleyebilirsin")
        case .sentence: L10n.text("Kelimelere sırayla dokun")
        case .speak: L10n.text("Mikrofona dokun ve kelimeyi söyle")
        case .fast: L10n.text("Kartı sağa ya da sola kaydır")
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
        case .hangman: L10n.text("Kelimeyi harf harf bul!")
        case .riddle: L10n.text("Hangi kelime?")
        case .listen: L10n.text("Duyduğun kelimeyi seç!")
        case .sentence: L10n.text("Cümleyi kur!")
        case .speak: L10n.text("Kelimeyi sesli söyle!")
        case .fast: L10n.text("Bu anlam doğru mu?")
        }
    }

    /// Soru başına sınırlı atış/dart/şut var mı? (Meyve yakalamada yok.)
    var usesShots: Bool { self != .fruit && !isPuzzle }

    /// Rekor anahtarı: sapan oyununun eski anahtarı korunur.
    var bestKey: String { "lexa.game.\(rawValue).best" }
}
