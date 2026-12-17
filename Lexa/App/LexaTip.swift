import SwiftUI
import TipKit

enum LexaTip: String, Tip {
    case swipeWord, searchWords, dailyPractice

    // Her ipucu, kart veya arayüz dili değişse de aynı kimliği korur.
    var id: String { "lexa.\(rawValue)" }

    var options: [TipOption] { MaxDisplayCount(1) }

    var title: Text {
        switch self {
        case .swipeWord: Text(L10n.text("Kartı kaydır"))
        case .searchWords: Text(L10n.text("Kelime ara ve kaydet"))
        case .dailyPractice: Text(L10n.text("Günlük pratiğe başla"))
        }
    }

    var message: Text? {
        let message = switch self {
        case .swipeWord:
            L10n.text("Kelimeyi biliyorsan sağa, öğrenmek istiyorsan sola kaydır.")
        case .searchWords:
            L10n.text("Bir kelime ara. Kelimelerim’e eklemek için yanındaki yer imine dokun.")
        case .dailyPractice:
            L10n.text("Her gün 5 soru çöz. Daha fazla çalışmak için Alıştırmalar’a geç.")
        }
        return Text(message).foregroundStyle(LexaColor.ink2)
    }

    var image: Image? {
        switch self {
        case .swipeWord: Image(systemName: "hand.draw")
        case .searchWords: Image(systemName: "bookmark")
        case .dailyPractice: Image(systemName: "target")
        }
    }
}

/// Üst görünüm (ör. arama alanı) her yeniden çizildiğinde TipView'ın yeniden
/// oluşturulup MaxDisplayCount(1) nedeniyle erken kapanmasını engeller.
struct LexaTipView: View, Equatable {
    let tip: LexaTip
    let arrowEdge: Edge?

    init(_ tip: LexaTip, arrowEdge: Edge? = nil) {
        self.tip = tip
        self.arrowEdge = arrowEdge
    }

    var body: some View {
        TipView(tip, arrowEdge: arrowEdge)
    }
}
