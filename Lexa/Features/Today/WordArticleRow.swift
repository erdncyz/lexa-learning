import SwiftUI

/// Kelimenin geçtiği makale. Kart göründükten sonra aranır; dokununca makale uygulama içinde açılır.
/// Makale bulunamazsa ya da internet yoksa satır kaybolur.
struct WordArticleRow: View {
    let word: Word
    /// Kart kaydırılırken parmak satırın üstünde kalksa da makale açılmaz.
    var isCardMoving = false

    private enum Phase: Equatable { case searching, found(WordArticle), none }

    @State private var phase: Phase = .searching
    @State private var isReading = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch phase {
            case .searching: row(article: nil)
            case .found(let article):
                Button { if !isCardMoving { isReading = true } } label: { row(article: article) }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint(L10n.text("Makaleyi açar"))
                    .sheet(isPresented: $isReading) { SafariSheet(url: article.url).ignoresSafeArea() }
            case .none: EmptyView()
            }
        }
        .task(id: word.id) { await find() }
    }

    private func find() async {
        phase = .searching
        // Kelimeler hızla geçilirken her biri için arama yapma.
        try? await Task.sleep(for: .seconds(0.7))
        guard !Task.isCancelled else { return }
        let article = await ArticleService.shared.article(id: word.id, term: word.bareTerm, isNoun: word.isNoun, lang: word.lang.rawValue)
        guard !Task.isCancelled else { return }
        withAnimation(LexaMotion.base) { phase = article.map(Phase.found) ?? .none }
    }

    private func row(article: WordArticle?) -> some View {
        HStack(alignment: .top, spacing: LexaSpacing.m) {
            Image(systemName: "newspaper")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(LexaColor.accent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(LexaColor.accentSoft.opacity(0.8)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text("Kelimenin geçtiği makale"))
                    .font(LexaFont.ui(12, weight: .semibold))
                    .foregroundStyle(LexaColor.accent)
                if let article {
                    Text(article.title)
                        .font(LexaFont.ui(16, weight: .semibold))
                        .foregroundStyle(LexaColor.ink)
                        .lineLimit(2)
                    Text(highlighted(article.excerpt))
                        .font(LexaFont.ui(14))
                        .foregroundStyle(LexaColor.ink2)
                        .lineLimit(3)
                    Text(article.source)
                        .font(LexaFont.ui(12))
                        .foregroundStyle(LexaColor.ink2)
                } else {
                    Text(L10n.text("Makale aranıyor…"))
                        .font(LexaFont.ui(14))
                        .foregroundStyle(LexaColor.ink2)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if article == nil {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(LexaColor.ink2)
                    .accessibilityHidden(true)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: LexaRadius.control, style: .continuous).fill(LexaColor.glass.opacity(0.55)))
        .overlay(RoundedRectangle(cornerRadius: LexaRadius.control, style: .continuous).strokeBorder(LexaColor.glass.opacity(0.8)))
        .contentShape(Rectangle())
        .padding(.top, LexaSpacing.m)
    }

    /// Makaleden alınan parçada kelimenin kendisi kalın görünür ("art" ararken "party" değil).
    private func highlighted(_ excerpt: String) -> AttributedString {
        var text = AttributedString(excerpt)
        let whole = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: word.bareTerm) + "(?![\\p{L}\\p{M}\\p{N}])"
        if let match = excerpt.range(of: whole, options: [.regularExpression, .caseInsensitive]),
           let range = Range<AttributedString.Index>(match, in: text) {
            text[range].font = LexaFont.ui(14, weight: .bold)
            text[range].foregroundColor = LexaColor.ink
        }
        return text
    }
}
