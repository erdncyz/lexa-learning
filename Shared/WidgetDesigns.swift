import AppIntents
import SwiftUI
import WidgetKit

/// Ana ekran widget tasarımları. `classic` mevcut "Günün Kelimesi" widget'ıdır (`HomeWidgetWord`);
/// diğerleri widget galerisinde ayrı birer seçenek olarak görünür.
enum WidgetDesign: String, CaseIterable, Identifiable {
    case classic, minimal, card, bold, sentence

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: L10n.text("Klasik")
        case .minimal: L10n.text("Sade")
        case .card: L10n.text("Kart")
        case .bold: L10n.text("Vurgulu")
        case .sentence: L10n.text("Cümleli")
        }
    }

    /// Widget galerisinde görünen ad.
    var displayName: String {
        self == .classic ? L10n.text("Günün Kelimesi") : L10n.text("Günün Kelimesi · %@", title)
    }

    var summary: String {
        switch self {
        case .classic: L10n.text("Seçtiğin sıklıkta yeni bir kelime göster.")
        case .minimal: L10n.text("Yalın, serif yazılı sade görünüm.")
        case .card: L10n.text("Kelime kartı görünümü: kelime, okunuş ve anlam.")
        case .bold: L10n.text("Seviye renginde, büyük ve canlı görünüm.")
        case .sentence: L10n.text("Kelimeyi örnek cümlenin içinde gösterir.")
        }
    }
}

enum WidgetDesignSize {
    case small, medium, large
}

extension LexaFont {
    /// Widget'ta yerleşim taşmasın diye Dynamic Type ile büyümeyen sabit boyutlar.
    static func widgetDisplay(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .custom("Newsreader", fixedSize: size).weight(weight)
    }

    static func widgetItalic(_ size: CGFloat) -> Font {
        .custom("Newsreader", fixedSize: size).italic()
    }

    static func widgetUI(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .custom("IBM Plex Sans", fixedSize: size).weight(weight)
    }
}

extension LexaColor {
    /// Cümleli tasarımın sıcak zemini.
    static let widgetSentenceBackground = LinearGradient(colors: [cream, peach], startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Vurgulu tasarım: kelimenin seviye renginden koyuya inen zemin.
    static func widgetBoldBackground(level: String?) -> LinearGradient {
        let base = LexaColor.level(level ?? "")
        return LinearGradient(colors: [base, base.mix(with: .black, by: 0.38)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private extension Color {
    /// `Color.mix` iOS 18 ile geldi; iOS 17 için elle karışım.
    func mix(with other: Color, by amount: CGFloat) -> Color {
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(self).getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        UIColor(other).getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return Color(.sRGB, red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount,
                     blue: b1 + (b2 - b1) * amount, opacity: 1)
    }
}

// MARK: - Ortak parçalar

/// Tasarımın zemini (widget'ta `containerBackground`, uygulamada önizleme zemini).
struct WidgetDesignBackground: View {
    let design: WidgetDesign
    let word: WidgetSnapshot.Entry

    var body: some View {
        switch design {
        case .classic: Rectangle().fill(LexaColor.widgetBackground)
        case .minimal: Rectangle().fill(LexaColor.paper)
        case .card: Rectangle().fill(LexaColor.accentSoft)
        case .bold: Rectangle().fill(LexaColor.widgetBoldBackground(level: word.level))
        case .sentence: Rectangle().fill(LexaColor.widgetSentenceBackground)
        }
    }
}

/// Sesli okuma düğmesi — mevcut `SpeakWidgetWord` intent'ini kullanır.
private struct WidgetSpeakButton: View {
    let word: WidgetSnapshot.Entry
    let diameter: CGFloat
    let icon: AnyShapeStyle
    let fill: AnyShapeStyle

    var body: some View {
        if let language = word.speechCode {
            Button(intent: SpeakWidgetWord(term: word.word, example: word.example, language: language)) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: diameter * 0.44, weight: .semibold))
                    .foregroundStyle(icon)
                    .frame(width: diameter, height: diameter)
                    .background(Circle().fill(fill))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.text(word.example?.isEmpty == false ? "Kelimeyi ve cümleyi dinle" : "Kelimeyi dinle"))
        }
    }
}

private extension WidgetSnapshot.Entry {
    var hasExample: Bool { example?.isEmpty == false }
    var cleanIPA: String? { ipa.flatMap { $0.isEmpty ? nil : $0 } }
}

/// Seçilen tasarımı çizer. Zemin dahil değildir (bkz. `WidgetDesignBackground`).
struct WidgetDesignContent: View {
    let design: WidgetDesign
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    /// Renkli (tinted) / şeffaf ana ekranda ve StandBy'da zemin kaldırılır; o zaman anlamsal stiller kullanılır.
    var usesBrandColors = true

    var body: some View {
        switch design {
        case .classic: HomeWidgetWord(word: word, compact: size == .small, usesBrandColors: usesBrandColors)
        case .minimal: MinimalWidgetWord(word: word, size: size, brand: usesBrandColors)
        case .card: CardWidgetWord(word: word, size: size, brand: usesBrandColors)
        case .bold: BoldWidgetWord(word: word, size: size, brand: usesBrandColors)
        case .sentence: SentenceWidgetWord(word: word, size: size, brand: usesBrandColors)
        }
    }
}

private func style(_ brand: Bool, _ color: Color, fallback: HierarchicalShapeStyle = .primary) -> AnyShapeStyle {
    brand ? AnyShapeStyle(color) : AnyShapeStyle(fallback)
}

// MARK: - Sade

private struct MinimalWidgetWord: View {
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    let brand: Bool

    private var wordSize: CGFloat { size == .small ? 30 : size == .medium ? 40 : 52 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("LEXA")
                    .font(LexaFont.widgetUI(10, weight: .bold)).tracking(1.6)
                    .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                Spacer(minLength: 0)
                if let level = word.level {
                    Text(level)
                        .font(LexaFont.widgetUI(10, weight: .semibold)).tracking(0.8)
                        .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                }
            }
            Spacer(minLength: 4)
            Text(word.word)
                .font(LexaFont.widgetDisplay(wordSize, weight: .medium))
                .foregroundStyle(style(brand, LexaColor.ink))
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let ipa = word.cleanIPA {
                Text(ipa)
                    .font(.system(size: size == .small ? 12 : 13))
                    .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Rectangle()
                .fill(style(brand, LexaColor.accent))
                .frame(width: 28, height: 2)
                .padding(.vertical, size == .small ? 7 : 9)
            HStack(alignment: .bottom, spacing: 8) {
                Text(word.meaning)
                    .font(LexaFont.widgetUI(size == .small ? 14 : 16))
                    .foregroundStyle(style(brand, LexaColor.ink2))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if size != .large { speaker }
            }
            if size == .large {
                Spacer(minLength: 8)
                if let example = word.example, word.hasExample {
                    Text(example)
                        .font(LexaFont.widgetItalic(19))
                        .foregroundStyle(style(brand, LexaColor.ink))
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                    if let translation = word.exampleTr, !translation.isEmpty {
                        Text(translation)
                            .font(LexaFont.widgetUI(14))
                            .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .padding(.top, 4)
                    }
                }
                Spacer(minLength: 8)
                HStack {
                    Spacer(minLength: 0)
                    speaker
                }
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var speaker: some View {
        WidgetSpeakButton(word: word, diameter: size == .large ? 38 : 30,
                          icon: style(brand, LexaColor.accent),
                          fill: AnyShapeStyle(Color.clear))
            .overlay(Circle().strokeBorder(style(brand, LexaColor.line, fallback: .tertiary), lineWidth: 1).allowsHitTesting(false))
            .opacity(word.speechCode == nil ? 0 : 1)
    }
}

// MARK: - Kart

private struct CardWidgetWord: View {
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    let brand: Bool

    private var small: Bool { size == .small }

    var body: some View {
        VStack(alignment: .leading, spacing: small ? 6 : 8) {
            HStack(spacing: 6) {
                if !small {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.system(size: 10, weight: .bold))
                    Text(L10n.text("GÜNÜN KELİMESİ"))
                        .font(LexaFont.widgetUI(10, weight: .bold)).tracking(1)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                if let level = word.level {
                    Text(level)
                        .font(LexaFont.widgetUI(10, weight: .bold))
                        .foregroundStyle(brand ? AnyShapeStyle(LexaColor.onAccent) : AnyShapeStyle(.primary))
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(brand ? AnyShapeStyle(LexaColor.accent) : AnyShapeStyle(Color.primary.opacity(0.18))))
                        .fixedSize()
                }
                if small {
                    Spacer(minLength: 0)
                    speaker(26)
                }
            }
            .foregroundStyle(style(brand, LexaColor.accentInk, fallback: .secondary))

            panel {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: small ? 1 : 3) {
                        Text(word.word)
                            .font(LexaFont.widgetDisplay(small ? 24 : size == .medium ? 30 : 36, weight: .bold))
                            .foregroundStyle(style(brand, LexaColor.ink))
                            .widgetAccentable()
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        if let ipa = word.cleanIPA {
                            Text(ipa)
                                .font(.system(size: small ? 11 : 12))
                                .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        Text(word.meaning)
                            .font(LexaFont.widgetUI(small ? 13 : 15, weight: .medium))
                            .foregroundStyle(style(brand, LexaColor.accentInk))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .padding(.top, small ? 2 : 3)
                    }
                    Spacer(minLength: 0)
                    if !small { speaker(38) }
                }
            }

            if size == .large, let example = word.example, word.hasExample {
                panel {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.text("Örnek cümle").uppercased(with: AppLanguage.current.locale))
                            .font(LexaFont.widgetUI(10, weight: .bold)).tracking(1)
                            .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                        Text(example)
                            .font(LexaFont.widgetUI(15, weight: .medium))
                            .foregroundStyle(style(brand, LexaColor.ink))
                            .lineLimit(3).minimumScaleFactor(0.8)
                        if let translation = word.exampleTr, !translation.isEmpty {
                            Text(translation)
                                .font(LexaFont.widgetUI(13))
                                .foregroundStyle(style(brand, LexaColor.ink3, fallback: .secondary))
                                .lineLimit(2).minimumScaleFactor(0.8)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, small ? 10 : 14)
            .padding(.vertical, small ? 8 : 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: small ? 13 : 15, style: .continuous)
                    .fill(brand ? AnyShapeStyle(LexaColor.paper) : AnyShapeStyle(Color.primary.opacity(0.1)))
            )
    }

    private func speaker(_ diameter: CGFloat) -> some View {
        WidgetSpeakButton(word: word, diameter: diameter,
                          icon: brand ? AnyShapeStyle(LexaColor.onAccent) : AnyShapeStyle(.primary),
                          fill: brand ? AnyShapeStyle(LexaColor.accent) : AnyShapeStyle(Color.primary.opacity(0.18)))
    }
}

// MARK: - Vurgulu

private struct BoldWidgetWord: View {
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    let brand: Bool

    private var small: Bool { size == .small }
    private var ink: AnyShapeStyle { brand ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary) }
    private var soft: AnyShapeStyle { brand ? AnyShapeStyle(Color.white.opacity(0.78)) : AnyShapeStyle(.secondary) }
    private var tint: Color { LexaColor.level(word.level ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let level = word.level {
                    Text(level)
                        .font(LexaFont.widgetUI(11, weight: .bold))
                        .foregroundStyle(ink)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .overlay(Capsule().strokeBorder(soft, lineWidth: 1))
                        .fixedSize()
                }
                Spacer(minLength: 0)
                WidgetSpeakButton(word: word, diameter: small ? 30 : 36,
                                  icon: brand ? AnyShapeStyle(tint) : AnyShapeStyle(.primary),
                                  fill: brand ? AnyShapeStyle(Color.white) : AnyShapeStyle(Color.primary.opacity(0.18)))
            }
            Spacer(minLength: 4)
            Text(word.word)
                .font(LexaFont.widgetUI(small ? 30 : size == .medium ? 42 : 50, weight: .bold))
                .foregroundStyle(ink)
                .widgetAccentable()
                .lineLimit(1)
                .minimumScaleFactor(0.45)
            if !small, let ipa = word.cleanIPA {
                Text(ipa)
                    .font(.system(size: 13))
                    .foregroundStyle(soft)
                    .lineLimit(1)
            }
            Text(word.meaning)
                .font(LexaFont.widgetUI(small ? 14 : 17, weight: .medium))
                .foregroundStyle(ink)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.top, small ? 2 : 4)
            if size == .large, let example = word.example, word.hasExample {
                Spacer(minLength: 10)
                VStack(alignment: .leading, spacing: 5) {
                    Text(example)
                        .font(LexaFont.widgetUI(16, weight: .semibold))
                        .foregroundStyle(ink)
                        .lineLimit(3).minimumScaleFactor(0.8)
                    if let translation = word.exampleTr, !translation.isEmpty {
                        Text(translation)
                            .font(LexaFont.widgetUI(13))
                            .foregroundStyle(soft)
                            .lineLimit(2).minimumScaleFactor(0.8)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(brand ? AnyShapeStyle(Color.white.opacity(0.14)) : AnyShapeStyle(Color.primary.opacity(0.1))))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Cümleli

private struct SentenceWidgetWord: View {
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    let brand: Bool

    private var small: Bool { size == .small }
    private var sentenceSize: CGFloat { small ? 15 : size == .medium ? 19 : 26 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let example = word.example, word.hasExample {
                Text("“")
                    .font(LexaFont.widgetDisplay(small ? 30 : 40, weight: .bold))
                    .foregroundStyle(style(brand, LexaColor.accent, fallback: .secondary))
                    .frame(height: small ? 16 : 22, alignment: .top)
                Text(highlighted(example))
                    .font(LexaFont.widgetDisplay(sentenceSize, weight: .regular))
                    .foregroundStyle(style(brand, LexaColor.ink))
                    .lineLimit(small ? 4 : size == .medium ? 2 : 5)
                    .minimumScaleFactor(0.7)
                if size == .large, let translation = word.exampleTr, !translation.isEmpty {
                    Text(translation)
                        .font(LexaFont.widgetUI(15))
                        .foregroundStyle(style(brand, LexaColor.ink2, fallback: .secondary))
                        .lineLimit(3).minimumScaleFactor(0.8)
                        .padding(.top, 8)
                }
                Spacer(minLength: small ? 4 : 6)
                if !small {
                    Rectangle().fill(style(brand, LexaColor.ink, fallback: .secondary)).opacity(0.18).frame(height: 1)
                        .padding(.bottom, 7)
                }
            } else {
                Spacer(minLength: 0)
            }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(word.word)
                        .font(LexaFont.widgetUI(small ? 14 : 16, weight: .bold))
                        .foregroundStyle(style(brand, LexaColor.accentInk))
                        .widgetAccentable()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(word.meaning)
                        .font(LexaFont.widgetUI(small ? 12 : 14))
                        .foregroundStyle(style(brand, LexaColor.ink2, fallback: .secondary))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 0)
                WidgetSpeakButton(word: word, diameter: small ? 28 : 34,
                                  icon: brand ? AnyShapeStyle(LexaColor.onAccent) : AnyShapeStyle(.primary),
                                  fill: brand ? AnyShapeStyle(LexaColor.accent) : AnyShapeStyle(Color.primary.opacity(0.18)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    /// Cümlede geçen kelimeyi kalın + vurgu rengiyle işaretler.
    private func highlighted(_ sentence: String) -> AttributedString {
        var text = AttributedString(sentence)
        // Çekimli halleri de yakalamak için kelimenin köküne yakın bir önek aranır ("thrive" → "thriv").
        let stem = word.word.count > 4 ? String(word.word.dropLast()) : word.word
        if let range = text.range(of: stem, options: [.caseInsensitive, .diacriticInsensitive]) {
            var end = range.upperBound
            while end < text.endIndex, text.characters[end].isLetter {
                end = text.characters.index(after: end)
            }
            text[range.lowerBound..<end].font = LexaFont.widgetDisplay(sentenceSize, weight: .bold)
            if brand { text[range.lowerBound..<end].foregroundColor = LexaColor.accent }
        }
        return text
    }
}

// MARK: - Kilit ekranı

/// Kilit ekranı tasarımları. Kilit ekranı widget'ları "vibrant" modda tek renk çizilir:
/// renk yerine yalnızca `.primary` / `.secondary` parlaklık kademeleri kullanılır.
enum LockWidgetDesign: String, CaseIterable, Identifiable {
    /// Mevcut tasarım: buzlu zemin üstünde kelime, okunuş, anlam.
    case classic
    /// Alanı tam dolduran büyük kelime + anlam.
    case big
    /// Kelime, anlam ve örnek cümle.
    case sentence

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: L10n.text("Klasik")
        case .big: L10n.text("Büyük")
        case .sentence: L10n.text("Cümleli")
        }
    }
}

/// Dikdörtgen (kilit ekranındaki en büyük aile) — alanı tam dolduran büyük kelime.
struct LockBigWord: View {
    let word: WidgetSnapshot.Entry

    var body: some View {
        HStack(spacing: 7) {
            Capsule()
                .fill(.primary)
                .frame(width: 3.5)
                .widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text(word.word)
                    .font(LexaFont.widgetDisplay(27, weight: .bold))
                    .foregroundStyle(.primary)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(word.meaning)
                    .font(LexaFont.widgetUI(15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// Dikdörtgen — kelime · anlam ve altında örnek cümle.
struct LockSentenceWord: View {
    let word: WidgetSnapshot.Entry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                (Text(word.word).font(LexaFont.widgetDisplay(17, weight: .bold))
                    + Text("  \(word.meaning)").font(LexaFont.widgetUI(13, weight: .semibold)))
                    .foregroundStyle(.primary)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let example = word.example, word.hasExample {
                    Text(example)
                        .font(LexaFont.widgetUI(12.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                } else if let ipa = word.cleanIPA {
                    Text(ipa).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

/// Yuvarlak — seviye ve kelime.
struct LockCircularWord: View {
    let word: WidgetSnapshot.Entry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text(word.level ?? "LEXA")
                    .font(LexaFont.widgetUI(9, weight: .bold)).tracking(0.6)
                    .foregroundStyle(.secondary)
                Text(word.word)
                    .font(LexaFont.widgetDisplay(15, weight: .bold))
                    .foregroundStyle(.primary)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .padding(.top, 1)
            }
            .padding(.horizontal, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Uygulama içi önizleme

/// Tasarımı gerçek widget ölçülerinde (zemin + kenar boşluğu + köşe) gösterir.
struct WidgetDesignPreview: View {
    let design: WidgetDesign
    let word: WidgetSnapshot.Entry
    let size: WidgetDesignSize
    /// Orta / büyük boyda genişlik kabı doldursun mu (false: gerçek widget genişliği).
    var fillsWidth = false

    var body: some View {
        WidgetDesignContent(design: design, word: word, size: size)
            .padding(16)
            .frame(width: size == .small ? 158 : (fillsWidth ? nil : 338), height: size == .large ? 354 : 158)
            .frame(maxWidth: fillsWidth && size != .small ? .infinity : nil)
            .background(WidgetDesignBackground(design: design, word: word))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
