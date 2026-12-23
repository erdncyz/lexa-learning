import Foundation

/// Pratik > Oyun sekmesindeki kelime oyunları. Hepsi aynı kurallarla çalışır
/// (3 can, ödüllü reklamla +1 can); yalnız sahne ve kontrol değişir.
/// Bulmaca oyunları (`isPuzzle`) SpriteKit sahnesi yerine SwiftUI ile çizilir.
///
/// Sıra listedeki sıradır: her bölümde önce yeni oyunlar gelir.
enum GameKind: String, CaseIterable, Identifiable {
    case fishing, space, frog, rally, mole, tower
    case slingshot, basketball, balloon, penalty, fruit
    case memory, wheel, search, bridge
    case hangman, riddle, sentence, fast
    case listen, speak

    /// Hedef vurma yerine yazım, ipucu, dinleme, cümle, kart ve konuşma üzerine kurulu oyunlar.
    var isPuzzle: Bool {
        switch self {
        case .hangman, .riddle, .listen, .sentence, .speak, .fast, .memory, .wheel, .search: true
        default: false
        }
    }

    /// Soruları üç seçenekli çeviri sorusu değil, oyuna özel hazırlanır (`QuizBuilder.puzzle`).
    var hasOwnQuestions: Bool { isPuzzle || self == .bridge }

    /// Bir soruda birden çok kelime sorulan tablo oyunları (`Question.words`).
    var isBoard: Bool { self == .memory || self == .search }

    /// Süreye karşı oynanır: can yerine saat, yanlış cevap süre götürür.
    var isTimed: Bool { self == .fast }

    /// Oyundaki soru sayısı. Hızlı turda süre bitene kadar yetecek kadar kart hazırlanır;
    /// tablo oyunlarında her soru birkaç kelimelik bir tablodur.
    var questionCount: Int {
        switch self {
        case .fast: 60
        case .memory, .search: 3
        default: 8
        }
    }

    var id: String { rawValue }

    // MARK: Liste

    /// Oyun listesindeki bölümler.
    enum Section: CaseIterable, Identifiable {
        case action, words, voice

        var id: Self { self }

        var title: String {
            switch self {
            case .action: L10n.text("Aksiyon Oyunları")
            case .words: L10n.text("Kelime Bulmacaları")
            case .voice: L10n.text("Dinle ve Konuş")
            }
        }
    }

    var section: Section {
        switch self {
        case .fishing, .space, .frog, .rally, .mole, .tower, .slingshot, .basketball, .balloon, .penalty, .fruit: .action
        case .memory, .wheel, .search, .bridge, .hangman, .riddle, .sentence, .fast: .words
        case .listen, .speak: .voice
        }
    }

    /// Son eklenen oyunlar: bir kez oynanana kadar listede "YENİ" rozeti taşır.
    var isNew: Bool {
        switch self {
        case .fishing, .space, .frog, .rally, .mole, .tower, .memory, .wheel, .search, .bridge: true
        default: false
        }
    }

    // MARK: Metinler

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
        case .fishing: L10n.text("Balık Avı")
        case .space: L10n.text("Uzay Görevi")
        case .frog: L10n.text("Kurbağa Göleti")
        case .rally: L10n.text("Kelime Rallisi")
        case .mole: L10n.text("Köstebek Vurma")
        case .tower: L10n.text("Kule Yap")
        case .bridge: L10n.text("Köprü Kur")
        case .memory: L10n.text("Hafıza Kartları")
        case .wheel: L10n.text("Harf Çarkı")
        case .search: L10n.text("Kelime Avı")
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
        case .fishing: L10n.text("Oltanı suya indir, doğru cevabı taşıyan balığı yakala.")
        case .space: L10n.text("Roketi kaydır, doğru göktaşını Dünya’ya düşmeden vur.")
        case .frog: L10n.text("Nilüferden nilüfere zıpla, gölü doğru cevaplarla geç.")
        case .rally: L10n.text("Direksiyona geç, doğru cevabın kapısından geç.")
        case .mole: L10n.text("Köstebekler saklanmadan doğru tabelayı tokmakla.")
        case .tower: L10n.text("Vinçteki doğru bloğu tam zamanında bırak, kuleni göğe yükselt.")
        case .bridge: L10n.text("Cümledeki boşluğa uyan kalası bul, kanyonu geç.")
        case .memory: L10n.text("Kartları çevir, kelimeleri anlamlarıyla eşleştir.")
        case .wheel: L10n.text("Çarktaki harfleri parmağınla birleştir, kelimeyi yaz.")
        case .search: L10n.text("Harf tablosunda saklanan kelimeleri anlamlarından bul.")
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
        case .fishing: L10n.text("Parmağını suda gezdir, kanca seni izler")
        case .space: L10n.text("Kaydırarak nişan al, bırakınca ateş et")
        case .frog: L10n.text("Basılı tut, işaret nilüfere gelince bırak")
        case .rally: L10n.text("Şerit değiştirmek için dokun ya da kaydır")
        case .mole: L10n.text("Doğru tabelayı tutan köstebeğe dokun")
        case .tower: L10n.text("Doğru blok kulenin üstüne gelince dokun")
        case .bridge: L10n.text("Doğru kalası boşluğa sürükle")
        case .memory: L10n.text("İki kart çevir, eşini bul")
        case .wheel: L10n.text("Harflerin üzerinden parmağını kaydır")
        case .search: L10n.text("Kelimenin üzerinden parmağını kaydır")
        }
    }

    func instruction(forward: Bool) -> String {
        switch self {
        case .slingshot, .balloon, .space, .mole:
            forward ? L10n.text("Doğru anlamı vur!") : L10n.text("Doğru kelimeyi vur!")
        case .basketball, .penalty:
            forward ? L10n.text("Doğru anlama at!") : L10n.text("Doğru kelimeye at!")
        case .fruit, .fishing:
            forward ? L10n.text("Doğru anlamı yakala!") : L10n.text("Doğru kelimeyi yakala!")
        case .frog:
            forward ? L10n.text("Doğru anlama zıpla!") : L10n.text("Doğru kelimeye zıpla!")
        case .rally:
            forward ? L10n.text("Doğru anlama sür!") : L10n.text("Doğru kelimeye sür!")
        case .tower:
            forward ? L10n.text("Doğru anlamı yerleştir!") : L10n.text("Doğru kelimeyi yerleştir!")
        case .bridge: L10n.text("Boşluğa hangi kelime gelir?")
        case .hangman: L10n.text("Kelimeyi harf harf bul!")
        case .riddle: L10n.text("Hangi kelime?")
        case .listen: L10n.text("Duyduğun kelimeyi seç!")
        case .sentence: L10n.text("Cümleyi kur!")
        case .speak: L10n.text("Kelimeyi sesli söyle!")
        case .fast: L10n.text("Bu anlam doğru mu?")
        case .memory: L10n.text("Kelimeleri anlamlarıyla eşleştir!")
        case .wheel: L10n.text("Harfleri birleştir, kelimeyi bul!")
        case .search: L10n.text("Bu anlamların kelimelerini bul!")
        }
    }

    // MARK: Kurallar ve görünüm

    /// Soru başına sınırlı atış/dart/şut/zıplama var mı?
    var usesShots: Bool {
        switch self {
        case .slingshot, .basketball, .balloon, .penalty, .frog, .tower: true
        default: false
        }
    }

    /// Nişan alınıp atış yapılan oyunlar; sonuç başlığında "atış" sözü yalnızca bunlarda geçer.
    var isShooting: Bool {
        switch self {
        case .slingshot, .basketball, .balloon, .penalty, .space: true
        default: false
        }
    }

    /// Sahne yüklenene kadar ve bulmacalarda arkada duran renk.
    var backdrop: UInt32 {
        switch self {
        case .space: 0x141438
        case .fishing: 0x8FD6F2
        case .frog: 0x1F9C93
        case .rally: 0x5B4B9A
        case .mole: 0x9BDCF5
        case .tower: 0x8CCBF2
        case .bridge: 0xBFE3F2
        case .memory: 0x5A45A8
        case .wheel: 0x2E9E96
        case .search: 0xEFC98F
        default: 0xA9D8F7
        }
    }

    /// Rekor anahtarı: sapan oyununun eski anahtarı korunur.
    var bestKey: String { "lexa.game.\(rawValue).best" }
}
