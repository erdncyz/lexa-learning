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
            VStack(alignment: .leading, spacing: 0) {
                Text(word.word)
                    .font(.custom("Newsreader", size: 20).weight(.bold))
                    .foregroundStyle(.primary)
                    .widgetAccentable()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let ipa = word.ipa, !ipa.isEmpty {
                    Text(ipa)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Text(word.meaning)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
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

@main
struct LexaWidgetBundle: WidgetBundle {
    var body: some Widget {
        LexaWordWidget()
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
