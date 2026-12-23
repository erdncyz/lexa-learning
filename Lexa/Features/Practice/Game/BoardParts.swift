import SwiftUI

/// Bulmacaların arka planı: kart, çark ve harf tablosunda çizim; ötekilerde düz renk.
struct BoardBackdrop: View {
    let kind: GameKind
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(hex: kind.backdrop)
                if let image { Image(uiImage: image).resizable() }
            }
            .onAppear { draw(geo.size) }
            .onChange(of: geo.size) { _, size in draw(size) }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ size: CGSize) {
        guard size.width > 50, size.height > 50 else { return }
        switch kind {
        case .memory: image = GameArt.magicNight(size: size)
        case .wheel: image = GameArt.lagoon(size: size)
        case .search: image = GameArt.woodenDesk(size: size)
        default: break
        }
    }
}

/// Bir soruda kalan deneme hakkı.
struct TryDots: View {
    let left: Int
    let total: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < left ? Color(hex: 0xF5A623) : Color(hex: 0xDDD8CC))
                    .frame(width: 9, height: 9)
                    .scaleEffect(i < left ? 1 : 0.75)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.5), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ deneme kaldı", "\(left)"))
    }
}

/// Eşleşen kartın ve bulunan kelimenin çevresine saçılan yıldızlar.
struct StarBurst: View {
    var reach: CGFloat = 78
    @State private var isOut = false

    private static let colors: [UInt32] = [0xFFC93B, 0xFF7FA8, 0x7FD3FF, 0x8FE3A0]

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let angle = Double(i) / 12 * .pi * 2
                let distance = isOut ? reach * (i.isMultiple(of: 2) ? 1 : 0.72) : 8
                Image(systemName: "star.fill")
                    .font(.system(size: i.isMultiple(of: 2) ? 15 : 10, weight: .bold))
                    .foregroundStyle(Color(hex: Self.colors[i % Self.colors.count]))
                    .rotationEffect(.degrees(isOut ? 160 : 0))
                    .scaleEffect(isOut ? 0.3 : 1)
                    .offset(x: cos(angle) * distance, y: sin(angle) * distance)
                    .opacity(isOut ? 0 : 1)
            }
        }
        .onAppear { withAnimation(.easeOut(duration: 0.75)) { isOut = true } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum BoardText {
    /// En uzun kelimenin tek satıra sığdığı yazı boyu: kelimeler ortadan bölünmez.
    static func size(_ text: String, width: CGFloat, base: CGFloat, minimum: CGFloat = 9, font: (CGFloat) -> UIFont) -> CGFloat {
        let longest = text.components(separatedBy: .whitespacesAndNewlines).max { $0.count < $1.count } ?? text
        var size = base
        while size > minimum, (longest as NSString).size(withAttributes: [.font: font(size)]).width > width { size -= 0.5 }
        return size
    }

    static func serif(_ size: CGFloat) -> UIFont {
        UIFont(name: "Newsreader", size: size) ?? UIFont.systemFont(ofSize: size, weight: .semibold)
    }
}
