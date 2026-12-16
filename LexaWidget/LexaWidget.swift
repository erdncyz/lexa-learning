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

    var body: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.word.word)
                    .font(.custom("Newsreader", size: 20).weight(.semibold))
                    .widgetAccentable()
                    .minimumScaleFactor(0.7)
                if let ipa = entry.word.ipa {
                    Text(ipa).font(.system(size: 11)).opacity(0.8)
                }
                Text(entry.word.meaning).font(.system(size: 13, weight: .semibold)).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .accessoryInline:
            Text("\(entry.word.word) · \(entry.word.meaning)")
        case .systemMedium:
            HStack(alignment: .top) {
                homeWord(size: 34)
                Spacer()
                if let level = entry.word.level {
                    Text(level)
                        .font(.custom("IBM Plex Sans", size: 12).weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .foregroundStyle(LexaColor.widgetText)
                        .background(Capsule().fill(LexaColor.widgetText.opacity(0.14)))
                }
            }
        default:
            homeWord(size: 26)
        }
    }

    private func homeWord(size: CGFloat) -> some View {
        HomeWidgetWord(term: entry.word.word, ipa: entry.word.ipa, meaning: entry.word.meaning, size: size)
    }
}

struct LexaWordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LexaWordWidget", provider: WordProvider()) { entry in
            LexaWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LexaColor.widgetBackground
                }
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
