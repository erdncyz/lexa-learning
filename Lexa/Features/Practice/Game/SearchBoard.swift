import SwiftUI

/// Kelime Avı: anlamları verilen dört kelime harf tablosunda aranır, bulununca üstünden parmak geçirilir.
/// Süre bitmeden hepsi bulunursa kalan süre ek puan olur.
struct SearchBoard: View {
    let model: WordGameModel
    let question: WordGameModel.Question

    private typealias Cell = LetterGrid.Cell

    @State private var grid: LetterGrid?
    @State private var found: [Int] = []
    @State private var start: Cell?
    @State private var line: [Cell] = []
    @State private var missedLine: [Cell] = []
    @State private var hinted: Set<Cell> = []
    @State private var remaining: Double = 0
    @State private var isOver = false

    private static let ink = Color(hex: 0x1D2230)
    private static let markers: [UInt32] = [0xFF7FA8, 0x5DB4FF, 0xFFC02E, 0x54CE84]

    /// Çapraz kelimeler sonraki tablolarda çıkar; süre de biraz uzar.
    private var seconds: Double { 100 + Double(min(model.index, 2)) * 15 }
    private var directions: [LetterGrid.Direction] {
        switch model.index {
        case 0: [(0, 1), (1, 0)]
        case 1: [(0, 1), (1, 0), (1, 1)]
        default: [(0, 1), (1, 0), (1, 1), (-1, 1)]
        }
    }

    private func core(_ word: Word) -> [String] { (QuizBuilder.spelling(word)?.core ?? word.term).map(QuizBuilder.capital) }

    var body: some View {
        VStack(spacing: 10) {
            header
            clues
            table
            HintButton(model: model, freeTitle: L10n.text("İpucu: ilk harfi göster (%@)", "\(model.hintsLeft)"),
                       disabled: isOver || grid == nil, onHint: showFirstLetter)
                // Sonuç rozeti bu düğmenin yerinde belirir.
                .opacity(model.feedback == nil ? 1 : 0)
        }
        .task {
            build()
            await runClock()
        }
    }

    private var header: some View {
        VStack(spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    PuzzleHeader(model: model, question: question)
                    Text(model.kind.instruction(forward: true))
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(Self.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
                clock
            }
            PuzzleProgress(progress: model.progress + Double(found.count) / Double(max(1, question.words.count * model.total)))
                .animation(.easeOut(duration: 0.3), value: found.count)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .gamePill(radius: 20)
    }

    private var clock: some View {
        let left = Int(remaining.rounded(.up)), isShort = remaining < 15
        return HStack(spacing: 5) {
            Image(systemName: "timer")
            Text(String(format: "%d:%02d", left / 60, left % 60)).monospacedDigit()
        }
        .font(.system(size: 15, weight: .heavy, design: .rounded))
        .foregroundStyle(isShort ? .white : Self.ink)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(Capsule().fill(isShort ? Color(hex: 0xF0435A) : Color(hex: 0xFFE89A)))
        .scaleEffect(isShort && left.isMultiple(of: 2) && !isOver ? 1.08 : 1)
        .animation(.easeInOut(duration: 0.3), value: left)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("%@ saniye kaldı", "\(left)"))
    }

    // MARK: Anlamlar

    private var clues: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible())], spacing: 8) {
            ForEach(question.words.indices, id: \.self) { clue($0) }
        }
    }

    private func clue(_ i: Int) -> some View {
        let word = question.words[i]
        let isFound = found.contains(i), isShown = isFound || isOver
        let color = Color(hex: Self.markers[i % Self.markers.count])
        return HStack(spacing: 8) {
            ZStack {
                Circle().fill(color)
                Circle().strokeBorder(Self.ink, lineWidth: 1.8)
                if isFound {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .black))
                } else {
                    // Aranan kelimenin harf sayısı.
                    Text("\(core(word).count)").font(.system(size: 13, weight: .black, design: .rounded))
                }
            }
            .foregroundStyle(Self.ink)
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                if isShown {
                    Text(word.term)
                        .font(.custom("Newsreader", fixedSize: 18).weight(.semibold))
                        .foregroundStyle(isFound ? Self.ink : Color(hex: 0xD63B40))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                Text(word.meaning)
                    .font(.system(size: isShown ? 11 : 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(isShown ? Color(hex: 0x4A525C) : Self.ink)
                    .lineLimit(isShown ? 1 : 2)
                    .minimumScaleFactor(0.65)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Self.ink.opacity(0.2)).offset(y: 3))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(isFound ? color.opacity(0.2) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Self.ink, lineWidth: 2.2))
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: isShown)
        .accessibilityElement(children: .combine)
    }

    // MARK: Tablo

    private var table: some View {
        GeometryReader { geo in
            if let grid {
                let cell = min((geo.size.width - 18) / CGFloat(grid.columns), (geo.size.height - 18) / CGFloat(grid.rows))
                ZStack(alignment: .topLeading) {
                    if isOver {
                        ForEach(grid.placements.filter { !found.contains($0.word) }, id: \.word) { placement in
                            MarkerStroke(points: ends(placement.cells, cell: cell), width: cell * 0.8, color: Color(hex: 0xE5484D).opacity(0.35))
                        }
                    }
                    ForEach(found, id: \.self) { word in
                        if let placement = grid.placements.first(where: { $0.word == word }) {
                            MarkerStroke(points: ends(placement.cells, cell: cell), width: cell * 0.8, color: Color(hex: Self.markers[word % Self.markers.count]).opacity(0.62))
                        }
                    }
                    selection(cell)
                    ForEach(Array(hinted), id: \.self) { spot in
                        HintRing().frame(width: cell * 0.9, height: cell * 0.9).position(center(spot, cell: cell))
                    }
                    letters(grid, cell: cell)
                    ForEach(found, id: \.self) { word in
                        if let cells = grid.placements.first(where: { $0.word == word })?.cells, let first = cells.first, let last = cells.last {
                            StarBurst(reach: cell * 2.4).position(middle(center(first, cell: cell), center(last, cell: cell)))
                        }
                    }
                }
                .frame(width: cell * CGFloat(grid.columns), height: cell * CGFloat(grid.rows))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag(from: $0.startLocation, to: $0.location, cell: cell) }
                    .onEnded { _ in release() })
                .padding(9)
                .background(paper(cell))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L10n.text("Harf tablosu"))
            }
        }
    }

    /// Kareli defter sayfası.
    private func paper(_ cell: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
            // Gölge yalnız kâğıda: bütüne verilirse çizgiler çift görünür.
            .fill(Color(hex: 0xFFFDF6).shadow(.drop(color: .black.opacity(0.22), radius: 0, y: 5)))
            .overlay {
                Canvas { context, size in
                    var lines = Path()
                    for x in stride(from: 9 + cell, to: size.width - 10, by: cell) { lines.move(to: CGPoint(x: x, y: 8)); lines.addLine(to: CGPoint(x: x, y: size.height - 8)) }
                    for y in stride(from: 9 + cell, to: size.height - 10, by: cell) { lines.move(to: CGPoint(x: 8, y: y)); lines.addLine(to: CGPoint(x: size.width - 8, y: y)) }
                    context.stroke(lines, with: .color(Color(hex: 0xBFD9EE).opacity(0.75)), lineWidth: 1)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Self.ink, lineWidth: 2.5))
    }

    private func letters(_ grid: LetterGrid, cell: CGFloat) -> some View {
        Canvas { context, _ in
            for spot in grid.allCells {
                context.draw(Text(grid.letters[spot.row][spot.column])
                    .font(.system(size: cell * 0.52, weight: .heavy, design: .rounded))
                    .foregroundStyle(Self.ink), at: center(spot, cell: cell))
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func selection(_ cell: CGFloat) -> some View {
        let cells = missedLine.isEmpty ? line : missedLine
        if !cells.isEmpty {
            Path { path in
                let points = ends(cells, cell: cell)
                path.move(to: points.0)
                path.addLine(to: points.1)
            }
            .stroke(missedLine.isEmpty ? Color(hex: 0x3B7FE0).opacity(0.38) : Color(hex: 0xE5484D).opacity(0.45), style: StrokeStyle(lineWidth: cell * 0.8, lineCap: .round))
        }
    }

    private func center(_ spot: Cell, cell: CGFloat) -> CGPoint {
        CGPoint(x: (CGFloat(spot.column) + 0.5) * cell, y: (CGFloat(spot.row) + 0.5) * cell)
    }

    private func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }

    /// Tek harflik seçimde de yuvarlak uç çizilsin diye iki uç birbirinden hafifçe ayrılır.
    private func ends(_ cells: [Cell], cell: CGFloat) -> (CGPoint, CGPoint) {
        guard let first = cells.first, let last = cells.last else { return (.zero, .zero) }
        let a = center(first, cell: cell), b = center(last, cell: cell)
        return first == last ? (a, CGPoint(x: b.x + 0.1, y: b.y)) : (a, b)
    }

    // MARK: Oyun

    private func build() {
        guard grid == nil else { return }
        let words = question.words.map(core)
        let filler = (question.words.first?.lang.alphabet ?? []).compactMap { $0.first.map(QuizBuilder.capital) }.filter { $0 != "ß" }
        remaining = seconds
        grid = LetterGrid(words: words, columns: 8, rows: 8, directions: directions, filler: filler.isEmpty ? words.flatMap { $0 } : filler)
            ?? LetterGrid(words: words, columns: 8, rows: 10, directions: directions, filler: words.flatMap { $0 })
    }

    /// Çıkış sorusu açıkken, ipucu reklamı oynarken ve uygulama arka plandayken süre işlemez.
    private func runClock() async {
        var last = ContinuousClock.now
        while !Task.isCancelled, !isOver {
            try? await Task.sleep(for: .milliseconds(200))
            let now = ContinuousClock.now
            let passed = min(0.5, last.duration(to: now) / .seconds(1))
            last = now
            guard !Task.isCancelled, !isOver, !model.isPaused, !RewardedAds.shared.isPresenting,
                  model.phase == .aiming, grid != nil else { continue }
            remaining = max(0, remaining - passed)
            if remaining <= 0 {
                isOver = true
                line = []
                model.resolve(correct: false)
            }
        }
    }

    private func drag(from origin: CGPoint, to p: CGPoint, cell: CGFloat) {
        guard let grid, !isOver, model.phase == .aiming else { return }
        func spot(_ p: CGPoint) -> Cell {
            Cell(row: min(max(Int(p.y / cell), 0), grid.rows - 1), column: min(max(Int(p.x / cell), 0), grid.columns - 1))
        }
        if start == nil {
            start = spot(origin)
            missedLine = []
            model.markStarted()
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        guard let start else { return }
        let next = grid.line(from: start, to: spot(p))
        if next != line {
            line = next
            UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private func release() {
        defer { start = nil; line = [] }
        guard let grid, !isOver, line.count > 1 else { return }
        let picked = Set(line)
        if let hit = grid.placements.first(where: { !found.contains($0.word) && $0.cells.count == line.count && Set($0.cells) == picked }) {
            found.append(hit.word)
            hinted.subtract(hit.cells)
            model.addPoints(75)
            model.speak(question.words[hit.word].term)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if found.count == question.words.count {
                isOver = true
                let bonus = Int(remaining) * 2
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    model.resolve(correct: true, bonus: bonus)
                }
            }
        } else {
            missedLine = line
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.6)
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                missedLine = []
            }
        }
    }

    private func showFirstLetter() {
        guard let grid else { return }
        let waiting = grid.placements.filter { placement in !found.contains(placement.word) && !(placement.cells.first.map(hinted.contains) ?? true) }
        if let cell = waiting.randomElement()?.cells.first { hinted.insert(cell) }
    }
}

/// Keçeli kalemle çekilmiş gibi beliren çizgi.
private struct MarkerStroke: View {
    let points: (CGPoint, CGPoint)
    let width: CGFloat
    let color: Color
    @State private var progress: CGFloat = 0

    var body: some View {
        Path { path in
            path.move(to: points.0)
            path.addLine(to: points.1)
        }
        .trim(from: 0, to: progress)
        .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round))
        .onAppear { withAnimation(.easeOut(duration: 0.35)) { progress = 1 } }
    }
}

/// İpucu verilen harfin çevresinde atan halka.
private struct HintRing: View {
    @State private var isWide = false

    var body: some View {
        Circle()
            .fill(Color(hex: 0xFFE27A).opacity(0.6))
            .overlay(Circle().strokeBorder(Color(hex: 0xF09A1A), lineWidth: 3))
            .scaleEffect(isWide ? 1.12 : 0.88)
            .onAppear { withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { isWide = true } }
    }
}
