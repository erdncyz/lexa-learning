import Foundation

/// Kelime Avı tablosu: kelimeler yatay, dikey ya da çapraz yerleştirilir, kalan hücreler harflerle dolar.
struct LetterGrid {
    struct Cell: Hashable {
        let row: Int
        let column: Int
    }

    struct Placement {
        /// Kelimenin sorudaki sırası.
        let word: Int
        let cells: [Cell]
    }

    /// Satır ve sütun adımı.
    typealias Direction = (row: Int, column: Int)

    let columns: Int
    let rows: Int
    private(set) var letters: [[String]] = []
    private(set) var placements: [Placement] = []

    /// `words`: büyük harfe çevrilmiş harf dizileri. Yerleştirilemezse nil.
    init?(words: [[String]], columns: Int, rows: Int, directions: [Direction], filler: [String]) {
        self.columns = columns
        self.rows = rows
        guard !filler.isEmpty, words.allSatisfy({ !$0.isEmpty && $0.count <= max(columns, rows) }) else { return nil }
        for _ in 0..<80 {
            guard place(words, directions: directions) else { continue }
            if fill(words, filler: filler) { return }
        }
        return nil
    }

    // MARK: Kurulum

    private mutating func place(_ words: [[String]], directions: [Direction]) -> Bool {
        letters = Array(repeating: Array(repeating: "", count: columns), count: rows)
        placements = []
        for index in words.indices.sorted(by: { words[$0].count > words[$1].count }) {
            let word = words[index]
            var chosen: [Cell]?
            for direction in directions.shuffled() where chosen == nil {
                chosen = spots(for: word, direction: direction).randomElement()
            }
            guard let cells = chosen else { return false }
            for (cell, letter) in zip(cells, word) { letters[cell.row][cell.column] = letter }
            placements.append(Placement(word: index, cells: cells))
        }
        return true
    }

    /// Kelimenin verilen yönde sığdığı bütün yerler; aynı harfte kesişmeye izin verilir.
    private func spots(for word: [String], direction: Direction) -> [[Cell]] {
        allCells.compactMap { start in
            let cells = run(from: start, direction: direction, count: word.count)
            guard cells.count == word.count else { return nil }
            let fits = zip(cells, word).allSatisfy { cell, letter in
                let current = letters[cell.row][cell.column]
                return current.isEmpty || current == letter
            }
            return fits ? cells : nil
        }
    }

    /// Boş hücreleri doldurur; hiçbir kelime ikinci bir yerde kendiliğinden oluşmamalıdır.
    private mutating func fill(_ words: [[String]], filler: [String]) -> Bool {
        let placed = letters
        // Dolgunun yarısı aranan kelimelerin harfleridir: kelimeler harflerinden hemen seçilmesin.
        let common = words.flatMap { $0 }
        for _ in 0..<20 {
            letters = placed
            for cell in allCells where letters[cell.row][cell.column].isEmpty {
                letters[cell.row][cell.column] = (Bool.random() ? common.randomElement() : nil) ?? filler.randomElement() ?? "A"
            }
            if words.allSatisfy({ occurrences(of: $0) == 1 }) { return true }
        }
        return false
    }

    /// Kelimenin sekiz yönde geçtiği farklı yer sayısı.
    func occurrences(of word: [String]) -> Int {
        var found = Set<Set<Cell>>()
        for start in allCells where letters[start.row][start.column] == word.first {
            for row in -1...1 {
                for column in -1...1 where row != 0 || column != 0 {
                    let cells = run(from: start, direction: (row, column), count: word.count)
                    if cells.count == word.count, text(cells) == word { found.insert(Set(cells)) }
                }
            }
        }
        return found.count
    }

    // MARK: Okuma

    var allCells: [Cell] { (0..<rows).flatMap { row in (0..<columns).map { Cell(row: row, column: $0) } } }

    func text(_ cells: [Cell]) -> [String] { cells.map { letters[$0.row][$0.column] } }

    /// Tablo sınırları içinde kalan ardışık hücreler.
    private func run(from start: Cell, direction: Direction, count: Int) -> [Cell] {
        (0..<count).map { Cell(row: start.row + direction.row * $0, column: start.column + direction.column * $0) }
            .filter { (0..<rows).contains($0.row) && (0..<columns).contains($0.column) }
    }

    /// Parmağın gittiği yöne en yakın düz ya da çapraz çizgi.
    func line(from start: Cell, to end: Cell) -> [Cell] {
        let dx = Double(end.column - start.column), dy = Double(end.row - start.row)
        guard dx != 0 || dy != 0 else { return [start] }
        let turn = (atan2(dy, dx) / (.pi / 4)).rounded() * (.pi / 4)
        let direction = Direction(row: Int(sin(turn).rounded()), column: Int(cos(turn).rounded()))
        return run(from: start, direction: direction, count: Int(max(abs(dx), abs(dy))) + 1)
    }
}
