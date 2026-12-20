import SwiftUI
import WidgetKit

struct WordEntry: TimelineEntry {
    let date: Date
    let word: WidgetSnapshot.Entry
}

/// Uygulamanın App Group'a yazdığı kelimeleri seçilen sıklıkta döndürür.
/// Ağ isteği yapılmaz → pil dostu ve anında.
struct WordProvider: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry {
        WordEntry(date: .now, word: WidgetSnapshot.placeholder.entries[0])
    }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        let snapshot = SharedStore.read() ?? .placeholder
        let word = snapshot.current(at: .now)?.entry ?? WidgetSnapshot.placeholder.entries[0]
        completion(WordEntry(date: .now, word: word))
    }

    /// Uygulamanın yazdığı takvimi izler; uygulama da Bugün kartında aynı hesabı (`current(at:)`) kullanır.
    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        let snapshot = SharedStore.read() ?? .placeholder
        let now = Date()
        guard let current = snapshot.current(at: now) else {
            completion(Timeline(entries: [placeholder(in: context)], policy: .atEnd))
            return
        }
        var timeline = [WordEntry(date: now, word: current.entry)]
        for step in 1..<12 {
            let date = current.start.addingTimeInterval(TimeInterval(step) * snapshot.interval)
            if let next = snapshot.current(at: date) {
                timeline.append(WordEntry(date: date, word: next.entry))
            }
        }
        completion(Timeline(entries: timeline, policy: .atEnd))
    }
}

struct LexaWidgetView: View {
    let entry: WordEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        content
            .containerBackground(for: .widget) { containerBackground }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryRectangular:
            LockScreenRectangularWord(word: entry.word)
        case .accessoryInline:
            // Satır içi widget'ın yazı tipini ve rengini sistem belirler (saatle aynı stil).
            Text("\(entry.word.word) · \(entry.word.meaning)")
        default:
            HomeWidgetWord(word: entry.word, compact: family == .systemSmall, usesBrandColors: usesBrandColors)
        }
    }

    /// Ana ekranda opak marka degradesi (açık/koyu moda göre).
    /// Kilit ekranı ailelerinde kapsayıcı zemin boş bırakılır: iOS kilit ekranında bu zemini
    /// zaten çizmez; okunabilirlik için gereken buzlu zemin (`AccessoryWidgetBackground`)
    /// içeriğin kendisinde her bağlamda tek kez çizilir.
    @ViewBuilder
    private var containerBackground: some View {
        switch family {
        case .accessoryRectangular, .accessoryInline, .accessoryCircular:
            Color.clear
        default:
            LexaColor.widgetBackground
        }
    }

    /// Marka renkleri yalnızca tam renkli çizimde ve opak zemin görünürken kullanılır.
    /// Renkli (tinted) / şeffaf (clear) ana ekran, StandBy ve kilit ekranında zemin
    /// kaldırıldığı için anlamsal stillere (`.primary` / `.secondary`) geçilir.
    private var usesBrandColors: Bool {
        renderingMode == .fullColor && showsBackground
    }
}

/// Kilit ekranı dikdörtgen widget'ı.
/// Kilit ekranı widget'ları "vibrant" modda çizilir: renkler yok sayılır, yalnızca parlaklık
/// kullanılır. Bu yüzden özel renk / opaklık yerine `.primary` / `.secondary` kullanılır ve
/// metnin arkasına sistemin buzlu zemini (`AccessoryWidgetBackground`) konur; böylece metin
/// beyaz, koyu veya karmaşık her duvar kağıdında okunur.
private struct LockScreenRectangularWord: View {
    let word: WidgetSnapshot.Entry

    var body: some View {
        ZStack {
            // Sistemin standart, duvar kağıdına uyum sağlayan yarı saydam buzlu zemini.
            AccessoryWidgetBackground()
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            // Kısa kelimede: kelime + IPA + anlam, her biri tek satır.
            // Uzun ifadede (ör. "Más despacio, por favor") IPA'ya yer kalmaz: IPA düşer,
            // ifade iki satıra sarar, anlam alttaki satırda kalır. ViewThatFits ilk sığanı seçer.
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    wordText(size: 20, lines: 1)
                    if let ipa = word.ipa, !ipa.isEmpty {
                        Text(ipa)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    meaningText(lines: 1)
                }
                VStack(alignment: .leading, spacing: 0) {
                    wordText(size: 17, lines: 2)
                        .minimumScaleFactor(0.75)
                    meaningText(lines: 1)
                        .minimumScaleFactor(0.75)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func wordText(size: CGFloat, lines: Int) -> some View {
        Text(word.word)
            .font(.custom("Newsreader", size: size).weight(.bold))
            .foregroundStyle(.primary)
            .widgetAccentable()
            .lineLimit(lines)
    }

    private func meaningText(lines: Int) -> some View {
        Text(word.meaning)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(.primary)
            .lineLimit(lines)
    }
}

struct LexaWordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LexaWordWidget", provider: WordProvider()) { entry in
            LexaWidgetView(entry: entry)
        }
        .configurationDisplayName(L10n.text("Günün Kelimesi"))
        .description(L10n.text("Seçtiğin sıklıkta yeni bir kelime göster."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Ek tasarımlar

/// Ek ana ekran tasarımları (Sade, Kart, Vurgulu, Cümleli). Aynı takvimi (`WordProvider`) kullanır.
struct DesignedWidgetView: View {
    let entry: WordEntry
    let design: WidgetDesign
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.showsWidgetContainerBackground) private var showsBackground

    var body: some View {
        WidgetDesignContent(design: design, word: entry.word, size: size,
                            usesBrandColors: renderingMode == .fullColor && showsBackground)
            .containerBackground(for: .widget) {
                WidgetDesignBackground(design: design, word: entry.word)
            }
    }

    private var size: WidgetDesignSize {
        switch family {
        case .systemSmall: .small
        case .systemLarge, .systemExtraLarge: .large
        default: .medium
        }
    }
}

private func designedConfiguration(_ design: WidgetDesign, kind: String,
                                   families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: WordProvider()) { entry in
        DesignedWidgetView(entry: entry, design: design)
    }
    .configurationDisplayName(design.displayName)
    .description(design.summary)
    .supportedFamilies(families)
}

struct LexaMinimalWidget: Widget {
    var body: some WidgetConfiguration { designedConfiguration(.minimal, kind: "LexaMinimalWidget") }
}

struct LexaCardWidget: Widget {
    var body: some WidgetConfiguration { designedConfiguration(.card, kind: "LexaCardWidget") }
}

struct LexaBoldWidget: Widget {
    var body: some WidgetConfiguration { designedConfiguration(.bold, kind: "LexaBoldWidget") }
}

struct LexaSentenceWidget: Widget {
    var body: some WidgetConfiguration { designedConfiguration(.sentence, kind: "LexaSentenceWidget") }
}

/// Kilit ekranı — büyük: dikdörtgen alanı tam dolduran kelime + anlam; yuvarlak ve satır içi de var.
struct LexaLockBigWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LexaLockBigWidget", provider: WordProvider()) { entry in
            LockBigWidgetView(entry: entry)
        }
        .configurationDisplayName(L10n.text("Kilit Ekranı · Büyük"))
        .description(L10n.text("Kelime ve anlamı kilit ekranında büyük puntoyla."))
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

private struct LockBigWidgetView: View {
    let entry: WordEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                LockCircularWord(word: entry.word)
            case .accessoryInline:
                Label("\(entry.word.word) · \(entry.word.meaning)", systemImage: "character.book.closed.fill")
            default:
                LockBigWord(word: entry.word)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }
}

/// Kilit ekranı — cümleli: kelime, anlam ve örnek cümle.
struct LexaLockSentenceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LexaLockSentenceWidget", provider: WordProvider()) { entry in
            LockSentenceWord(word: entry.word)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName(L10n.text("Kilit Ekranı · Cümleli"))
        .description(L10n.text("Kelime, anlamı ve örnek cümle kilit ekranında."))
        .supportedFamilies([.accessoryRectangular])
    }
}

@main
struct LexaWidgetBundle: WidgetBundle {
    var body: some Widget {
        LexaWordWidget()
        LexaMinimalWidget()
        LexaCardWidget()
        LexaBoldWidget()
        LexaSentenceWidget()
        LexaLockBigWidget()
        LexaLockSentenceWidget()
    }
}

#Preview(as: .systemSmall) {
    LexaWordWidget()
} timeline: {
    WordEntry(date: .now, word: WidgetSnapshot.placeholder.entries[0])
}

#Preview(as: .systemMedium) {
    LexaWordWidget()
} timeline: {
    WordEntry(date: .now, word: WidgetSnapshot.placeholder.entries[0])
}

#Preview(as: .accessoryRectangular) {
    LexaWordWidget()
} timeline: {
    WordEntry(date: .now, word: WidgetSnapshot.placeholder.entries[0])
}
