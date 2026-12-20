import SwiftUI
import UIKit
import WidgetKit

/// Tasarım token'ları — Open Design export'undaki `:root` değişkenlerinden alındı.
/// Açık / koyu mod değerleri prototiple birebir aynıdır.
enum LexaColor {
    static let bg = dynamic(light: 0xE6E8EC, dark: 0x101214)
    static let surface = dynamic(light: 0xF7F8FA, dark: 0x1A1D22)
    static let surface2 = dynamic(light: 0xDDE1E6, dark: 0x262A30)
    static let paper = dynamic(light: 0xFBFBFC, dark: 0x171A1E)
    static let ink = dynamic(light: 0x14171C, dark: 0xF2F3F5)
    static let ink2 = dynamic(light: 0x3A414C, dark: 0xC5CAD1)
    static let ink3 = dynamic(light: 0x3E4652, dark: 0xB4BCC6)
    static let line = dynamic(light: 0xC5CAD3, dark: 0x343A42)
    static let accent = dynamic(light: 0x14555C, dark: 0xC5D4D2)
    static let accentPress = dynamic(light: 0x0E3E44, dark: 0xD5E2E0)
    static let onAccent = dynamic(light: 0xF4F8F8, dark: 0x121618)
    static let accentSoft = dynamic(light: 0xD5E4E3, dark: 0x24302F)
    static let accentInk = dynamic(light: 0x0C3E44, dark: 0xD7E6E4)
    static let danger = dynamic(light: 0x8C2E2A, dark: 0xE7B1AB)
    static let dangerSoft = dynamic(light: 0xF3E4E2, dark: 0x3A2422)
    static let dangerInk = dynamic(light: 0x6E2420, dark: 0xF0C8C3)
    static let wall = Color(hex: 0x16181C)

    /// Cam yüzeyler, alanlar ve ikon daireleri için zemin: açıkta beyaz, koyuda koyu gri.
    /// Kullanım: `LexaColor.glass.opacity(0.55)`
    static let glass = dynamic(light: 0xFFFFFF, dark: 0x2B3038)

    // Pastel tonlar (kartlar, seviye kutuları, yolculuk noktaları).
    // Koyu modda, açık renkli yazının okunabilmesi için derin tonlara döner.
    static let mint = dynamic(light: 0xBAE4D6, dark: 0x1F3D35)
    static let blue = dynamic(light: 0xBAD6F2, dark: 0x1F3349)
    static let lavender = dynamic(light: 0xD6CCEE, dark: 0x2F2947)
    static let pink = dynamic(light: 0xF4C6D8, dark: 0x46273A)
    static let peach = dynamic(light: 0xF6D6BC, dark: 0x47311F)
    static let cream = dynamic(light: 0xF6ECD0, dark: 0x3E3722)

    static func level(_ code: String) -> Color {
        // Uzaktan eklenen (ya da rengi değiştirilen) seviyeler: katalogdaki renk.
        if let hex = LevelColorStore.colors[code] { return Color(hex: hex) }
        switch code {
        case "A1": return Color(hex: 0x2F6F62)
        case "A2": return Color(hex: 0x3D6E86)
        case "B1": return Color(hex: 0x3E5680)
        case "B2": return Color(hex: 0x5C5278)
        case "C1": return Color(hex: 0x8A5A3A)
        case "C2": return Color(hex: 0x8A4450)
        case "": return Color(hex: 0x3A414C)
        default:
            // Katalogda rengi olmayan yeni seviye: koddan hep aynı tonu seç.
            let tones: [UInt32] = [0x2F6F62, 0x3D6E86, 0x3E5680, 0x5C5278, 0x8A5A3A, 0x8A4450]
            let sum = code.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            return Color(hex: tones[sum % tones.count])
        }
    }

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { trait in
            UIColor(hex: trait.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

enum LexaFont {
    /// Kelimeler ve başlıklar: Newsreader (serif)
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .custom("Newsreader", size: size).weight(weight)
    }

    static func displayItalic(_ size: CGFloat) -> Font {
        .custom("Newsreader", size: size).italic()
    }

    /// Arayüz metinleri: IBM Plex Sans
    static func ui(_ size: CGFloat, weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("IBM Plex Sans", size: size, relativeTo: style).weight(weight)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

extension LexaColor {
    static let widgetBackground = LinearGradient(
        colors: [
            dynamic(light: 0xFFFFFF, dark: 0x38383A),
            dynamic(light: 0xEDF3F0, dark: 0x252527)
        ],
        startPoint: .top, endPoint: .bottom
    )
    static let widgetTerm = dynamic(light: 0x096038, dark: 0x43E475)
    static let widgetText = dynamic(light: 0x14171C, dark: 0xFFFFFF)
    static let widgetDetail = dynamic(light: 0x454B53, dark: 0xD1D1D6)
}

/// Ana ekran widget’ı ve uygulama içindeki önizlemesi.
struct HomeWidgetWord: View {
    let word: WidgetSnapshot.Entry
    let compact: Bool
    var usesBrandColors = true

    var body: some View {
        ViewThatFits(in: .vertical) {
            if let example = word.example, !example.isEmpty,
               let translation = word.exampleTr, !translation.isEmpty {
                exampleBlock(example, translation, dense: false)
                exampleBlock(example, translation, dense: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                heading
                if compact, let ipa = word.ipa, !ipa.isEmpty {
                    Text(ipa).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.75)
                }
                meaning
            }
        }
        .foregroundStyle(detailStyle)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func exampleBlock(_ example: String, _ translation: String, dense: Bool) -> some View {
        let spacing: CGFloat = compact ? (dense ? 1 : 3) : (dense ? 2 : 5)
        let exampleSize: CGFloat = compact ? (dense ? 11 : 12) : (dense ? 12 : 14)
        let translationSize: CGFloat = compact ? 11 : (dense ? 12 : 13)
        return VStack(alignment: .leading, spacing: spacing) {
            heading
            meaning
            Rectangle().fill(detailStyle).opacity(0.25).frame(height: 1)
            Text(example)
                .font(.system(size: exampleSize, weight: .medium))
                .foregroundStyle(textStyle)
            Text(translation)
                .font(.system(size: translationSize))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var meaning: some View {
        Text(word.meaning)
            .font(.system(size: compact ? 14 : 16, weight: .medium))
            .foregroundStyle(textStyle)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    private var heading: some View {
        HStack(spacing: compact ? 4 : 8) {
            Text(word.word)
                .font(.system(size: compact ? 24 : 28, weight: .bold))
                .foregroundStyle(termStyle)
                .widgetAccentable()
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .layoutPriority(1)
            if !compact, let ipa = word.ipa, !ipa.isEmpty {
                ViewThatFits(in: .horizontal) {
                    Text(ipa).font(.system(size: 12)).fixedSize()
                    Color.clear.frame(width: 0, height: 0)
                }
            }
            Spacer(minLength: 0)
            if !compact, let level = word.level {
                Text(level)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(textStyle)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(textStyle).opacity(0.14))
                    .fixedSize()
            }
            if let language = word.speechCode {
                Button(intent: SpeakWidgetWord(term: word.word, example: word.example, language: language)) {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.system(size: compact ? 14 : 16))
                        .foregroundStyle(termStyle)
                        .frame(width: compact ? 30 : 34, height: compact ? 30 : 34)
                        .background(Circle().fill(termStyle).opacity(0.12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.text(word.example?.isEmpty == false ? "Kelimeyi ve cümleyi dinle" : "Kelimeyi dinle"))
            }
        }
    }

    private var termStyle: AnyShapeStyle {
        usesBrandColors ? AnyShapeStyle(LexaColor.widgetTerm) : AnyShapeStyle(HierarchicalShapeStyle.primary)
    }

    private var textStyle: AnyShapeStyle {
        usesBrandColors ? AnyShapeStyle(LexaColor.widgetText) : AnyShapeStyle(HierarchicalShapeStyle.primary)
    }

    private var detailStyle: AnyShapeStyle {
        usesBrandColors ? AnyShapeStyle(LexaColor.widgetDetail) : AnyShapeStyle(HierarchicalShapeStyle.secondary)
    }
}

/// Katalogdaki seviye renkleri ("A1" → 0x2F6F62). Uygulama yazar, widget da App Group'tan okur.
enum LevelColorStore {
    private static let key = "lexa.levelColors"
    private static let store = UserDefaults(suiteName: SharedStore.appGroup) ?? .standard
    private static let lock = NSLock()
    nonisolated(unsafe) private static var memo: [String: UInt32]?

    static var colors: [String: UInt32] {
        lock.lock()
        defer { lock.unlock() }
        if let memo { return memo }
        let raw = store.dictionary(forKey: key) as? [String: String] ?? [:]
        let parsed = raw.compactMapValues(parse)
        memo = parsed
        return parsed
    }

    /// "#RRGGBB" değerlerini kaydeder (değişmediyse yazmaz).
    static func save(_ hexByCode: [String: String]) {
        let parsed = hexByCode.compactMapValues(parse)
        lock.lock()
        let changed = memo != parsed
        memo = parsed
        lock.unlock()
        guard changed else { return }
        store.set(hexByCode.filter { parse($0.value) != nil }, forKey: key)
    }

    private static func parse(_ text: String) -> UInt32? {
        var hex = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6 else { return nil }
        return UInt32(hex, radix: 16)
    }
}
