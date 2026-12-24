import Foundation

/// Günlük pratik ve alıştırmalarda kullanılan soru tipleri.
enum QuizQuestion: Identifiable, Equatable {
    case multipleChoice(MultipleChoice)
    case match(Match)

    struct MultipleChoice: Equatable {
        let id = UUID()
        /// Gösterilen kelime (EN→TR'de yabancı kelime, TR→EN'de Türkçe anlam)
        let prompt: String
        let answer: String
        let options: [String]
        /// Kelime kartındaki dil (seslendirme için)
        let speakable: Bool
        /// Sorulan kelimenin kimliği (sonuçta "Biliyorum" önerisi için)
        var wordId: String? = nil
        /// Eş / zıt anlam sorusuysa sorulan ilişki; anlam sorularında yoktur.
        var relation: WordRelation? = nil
        /// Cevaptan sonra gösterilen anlamlar: sorulan kelimenin ve seçeneklerin yazılışından anlamına.
        var meanings: [String: String] = [:]
    }

    struct Match: Equatable {
        let id = UUID()
        /// (kelime, anlam) çiftleri
        let pairs: [(String, String)]
        /// Anlam sütununun karıştırılmış sırası (pairs indeksleri)
        let meaningOrder: [Int]
        /// `pairs` ile aynı sırada kelime kimlikleri
        var wordIds: [String] = []

        static func == (lhs: Match, rhs: Match) -> Bool { lhs.id == rhs.id }
    }

    var id: UUID {
        switch self {
        case .multipleChoice(let q): q.id
        case .match(let q): q.id
        }
    }
}
