import SwiftUI

/// Köprü Kur'un soru kartı: boşluklu örnek cümle ve çevirisi. Cevaptan sonra kelime boşluğa yerleşir.
struct SentenceGapCard: View {
    let model: WordGameModel

    var body: some View {
        if let q = model.current, let word = q.word {
            VStack(spacing: 7) {
                PuzzleHeader(model: model, question: q)
                Text(sentence(q, word))
                    .font(LexaFont.display(22))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .accessibilityLabel(String(sentence(q, word).characters).replacingOccurrences(of: Self.emptyGap, with: "…"))
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "lightbulb.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0xE59A00))
                    Text(clue(word))
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(hex: 0x4A525C))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                }
                PuzzleProgress(progress: model.progress).padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .frame(maxWidth: 520)
            .gamePill(radius: 20)
            .id(model.index)
            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.index)
        }
    }

    /// Cümlenin çevirisi; çevirisi olmayan açıklama dillerinde kelimenin anlamı.
    private func clue(_ word: Word) -> String {
        if let translation = word.exampleTr, !translation.isEmpty { return translation }
        return word.meaning
    }

    /// Boşluk karakterleri satır başında kırpılır; boşluğun genişliği görünmez harflerle verilir.
    /// Birleştirici (U+2060) boşluğun ortadan bölünmesini önler.
    private static let emptyGap = "mm?\u{2060}mm"

    private func sentence(_ q: WordGameModel.Question, _ word: Word) -> AttributedString {
        let parts = q.prompt.components(separatedBy: QuizBuilder.blankMark)
        let isAnswered = model.phase != .aiming
        let original = word.example.flatMap { example in QuizBuilder.blank(in: word).map { String(example[$0]) } }
        var text = AttributedString(parts.first ?? "")
        text.foregroundColor = Color(hex: 0x1D2230)
        let color = isAnswered ? Color(hex: 0x1F8F45) : Color(hex: 0x3B7FE0)
        var gap = AttributedString(isAnswered ? original ?? q.options[q.answerIndex] : Self.emptyGap)
        gap.foregroundColor = isAnswered ? color : .clear
        gap.underlineStyle = Text.LineStyle(pattern: .solid, color: color)
        if !isAnswered, let mark = gap.range(of: "?") { gap[mark].foregroundColor = color }
        var rest = AttributedString(parts.dropFirst().joined())
        rest.foregroundColor = Color(hex: 0x1D2230)
        return text + gap + rest
    }
}
