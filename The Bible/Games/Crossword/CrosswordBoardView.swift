import SwiftUI

/// Draws a crossword grid: black squares, clue numbers, the player's letters, and the
/// selected word. It holds no game state; the game screen passes everything in.
struct CrosswordBoardView: View {
    @Environment(\.gameColorBlindMode) private var colorBlind
    let puzzle: CrosswordPuzzle
    /// Letters the player has typed, keyed by cell.
    let guesses: [CrosswordPuzzle.Cell: Character]
    /// Cells filled in by a hint, drawn in a different color.
    let revealedCells: Set<CrosswordPuzzle.Cell>
    let selectedCell: CrosswordPuzzle.Cell?
    let selectedDirection: CrosswordPuzzle.Direction
    /// Wrong letters found by Check, marked with a red slash.
    var wrongCells: Set<CrosswordPuzzle.Cell> = []
    /// Letters entered in pencil mode, drawn in gray.
    var pencilCells: Set<CrosswordPuzzle.Cell> = []
    var tint: Color = .accentColor
    var hasKeyboardFocus = false
    let onTapCell: (CrosswordPuzzle.Cell) -> Void

    /// The cells of the word the selected cell belongs to, in the selected direction.
    private var highlightedCells: Set<CrosswordPuzzle.Cell> {
        guard let selectedCell else { return [] }
        let entry = puzzle.entry(containing: selectedCell, direction: selectedDirection)
            ?? puzzle.entry(containing: selectedCell, direction: selectedDirection.other)
        return Set(entry?.cells ?? [])
    }

    var body: some View {
        let highlighted = highlightedCells
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cellSize = side / CGFloat(puzzle.size)

            VStack(spacing: 0) {
                ForEach(0..<puzzle.size, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<puzzle.size, id: \.self) { col in
                            let cell = CrosswordPuzzle.Cell(row: row, col: col)
                            cellView(cell, size: cellSize, highlighted: highlighted)
                        }
                    }
                }
            }
            .frame(width: side, height: side)
            .overlay(Rectangle().stroke(Color.primary.opacity(0.6), lineWidth: 1.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func cellView(_ cell: CrosswordPuzzle.Cell, size: CGFloat, highlighted: Set<CrosswordPuzzle.Cell>) -> some View {
        if puzzle.letter(at: cell) != nil {
            let guess = guesses[cell]
            let isWrong = wrongCells.contains(cell)
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(fillColor(for: cell, highlighted: highlighted))
                if let number = puzzle.number(at: cell) {
                    Text("\(number)")
                        .font(.system(size: max(7, size * 0.26), weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.leading, size * 0.06)
                        .padding(.top, size * 0.02)
                }
                Text(guess.map(String.init) ?? "")
                    .font(.system(size: size * 0.55, weight: .bold, design: .rounded))
                    .foregroundStyle(letterColor(for: cell, isWrong: isWrong))
                    .frame(width: size, height: size)
                    .offset(y: size * 0.05)
                if revealedCells.contains(cell) {
                    // A corner mark, so hint letters read as hints and not as the keyboard's blue.
                    Path { path in
                        path.move(to: CGPoint(x: size * 0.72, y: 0))
                        path.addLine(to: CGPoint(x: size, y: 0))
                        path.addLine(to: CGPoint(x: size, y: size * 0.28))
                        path.closeSubpath()
                    }
                    .fill(Self.hintColor)
                }
                if isWrong {
                    Path { path in
                        path.move(to: CGPoint(x: size * 0.15, y: size * 0.85))
                        path.addLine(to: CGPoint(x: size * 0.85, y: size * 0.15))
                    }
                    .stroke(GameFeedbackColor.wrong(colorBlind: colorBlind).opacity(0.7), lineWidth: 1.5)
                }
            }
            .frame(width: size, height: size)
            .overlay {
                Rectangle()
                    .stroke(
                        cell == selectedCell
                            ? tint.opacity(hasKeyboardFocus ? 1 : 0.8)
                            : Color.primary.opacity(0.35),
                        lineWidth: cell == selectedCell ? max(2, size * 0.07) : 0.5
                    )
                    .padding(cell == selectedCell ? 1 : 0)
            }
            .contentShape(Rectangle())
            .hoverEffect(.highlight)
            .onTapGesture { onTapCell(cell) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityLabel(for: cell, guess: guess))
            .accessibilityAddTraits(cell == selectedCell ? [.isButton, .isSelected] : .isButton)
        } else {
            Rectangle()
                .fill(Color.black)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    /// White in light mode and a mid gray in dark mode, so black squares always stand out.
    private static let letterCellColor = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark ? .systemGray4 : .white
    })

    /// Letters revealed with a hint, and their corner mark.
    static let hintColor = Color.purple

    /// The selected square and its answer are the square color mixed with the tint, so they
    /// stay bright in Dark Mode (a see-through tint over the dark board looked dim brown).
    private func fillColor(for cell: CrosswordPuzzle.Cell, highlighted: Set<CrosswordPuzzle.Cell>) -> Color {
        if cell == selectedCell { return Self.letterCellColor.mix(with: tint, by: 0.55) }
        if highlighted.contains(cell) { return Self.letterCellColor.mix(with: tint, by: 0.28) }
        return Self.letterCellColor
    }

    private func letterColor(for cell: CrosswordPuzzle.Cell, isWrong: Bool) -> Color {
        if isWrong { return GameFeedbackColor.wrong(colorBlind: colorBlind) }
        if revealedCells.contains(cell) { return Self.hintColor }
        if pencilCells.contains(cell) { return .secondary }
        return .primary
    }

    private func accessibilityLabel(for cell: CrosswordPuzzle.Cell, guess: Character?) -> String {
        var parts: [String] = []
        if let number = puzzle.number(at: cell) {
            parts.append(String(localized: "\(number)"))
        }
        parts.append(String(localized: "Row \(cell.row + 1), column \(cell.col + 1)"))
        parts.append(guess.map { String($0) } ?? String(localized: "Empty"))
        if guess != nil, pencilCells.contains(cell) {
            parts.append(String(localized: "Pencil"))
        }
        return parts.joined(separator: ", ")
    }
}

/// Large answer-entry strip used automatically at accessibility text sizes.
struct CrosswordAccessibleEntryView: View {
    let entry: CrosswordPuzzle.Entry
    let guesses: [CrosswordPuzzle.Cell: Character]
    let revealedCells: Set<CrosswordPuzzle.Cell>
    let selectedCell: CrosswordPuzzle.Cell?
    let tint: Color
    let onTapCell: (CrosswordPuzzle.Cell) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(entry.cells, id: \.self) { cell in
                    let position = (entry.cells.firstIndex(of: cell) ?? 0) + 1
                    CrosswordAccessibleCell(
                        letter: guesses[cell].map(String.init) ?? "",
                        isSelected: cell == selectedCell,
                        isRevealed: revealedCells.contains(cell),
                        tint: tint,
                        position: position,
                        action: { onTapCell(cell) }
                    )
                }
            }
            .padding(.horizontal, 4)
        }
        .frame(height: 64)
        .accessibilityLabel("Large answer entry for \(entry.number)")
    }
}

private struct CrosswordAccessibleCell: View {
    let letter: String
    let isSelected: Bool
    let isRevealed: Bool
    let tint: Color
    let position: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(letter)
                .font(.title2.weight(.bold).monospaced())
                .frame(width: 52, height: 56)
                .background(isSelected ? tint.opacity(0.28) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isRevealed ? CrosswordBoardView.hintColor : tint.opacity(0.5), lineWidth: isSelected ? 2 : 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Letter \(position)")
    }
}

#if DEBUG
private struct CrosswordBoardPreview: View {
    @State private var selectedCell: CrosswordPuzzle.Cell?
    @State private var direction: CrosswordPuzzle.Direction = .across
    @State private var puzzle = CrosswordGenerator.generate(from: Self.sampleClues, preferredSize: 11)

    static let sampleClues: [CrosswordClueEntry] = [
        "NOAH", "ABRAHAM", "ISAAC", "JACOB", "JOSEPH", "MOSES", "AARON", "MIRIAM", "JOSHUA", "GIDEON",
        "SAMSON", "SAMUEL", "DAVID", "SOLOMON", "ELIJAH", "ELISHA", "ISAIAH", "JEREMIAH", "DANIEL", "JONAH",
        "PETER", "ANDREW", "JAMES", "PHILIP", "THOMAS", "MATTHEW", "SIMON", "PAUL", "BARNABAS", "TIMOTHY",
        "LYDIA", "MARTHA", "LAZARUS", "ZACCHAEUS", "HEROD", "PILATE", "CANAAN", "EGYPT", "SINAI", "JORDAN",
        "JERICHO", "BETHEL", "HEBRON", "BETHLEHEM", "NAZARETH", "GALILEE", "SAMARIA", "CORINTH", "EPHESUS", "MANNA",
        "COVENANT", "TABERNACLE", "TEMPLE", "ALTAR", "GENESIS", "EXODUS", "RUTH", "ESTHER", "GOLIATH", "RACHEL",
        "REBEKAH", "SARAH", "BENJAMIN", "GOSPEL", "GRACE", "MERCY", "FAITH", "PRAYER", "SABBATH", "PASSOVER",
    ].enumerated().map { offset, answer in
        CrosswordClueEntry(id: "preview-\(offset)", answer: answer, clue: "Clue for \(answer)", reference: "", difficulty: "easy")
    }

    var body: some View {
        VStack {
            if let puzzle {
                CrosswordBoardView(
                    puzzle: puzzle,
                    guesses: [:],
                    revealedCells: [],
                    selectedCell: selectedCell,
                    selectedDirection: direction,
                    onTapCell: { cell in
                        // Tapping the selected cell again switches between Across and Down.
                        if cell == selectedCell { direction = direction.other }
                        selectedCell = cell
                    }
                )
                .padding()
            }
            Button("New Board") {
                puzzle = CrosswordGenerator.generate(from: Self.sampleClues, preferredSize: 11)
                selectedCell = nil
            }
        }
    }
}

#Preview {
    CrosswordBoardPreview()
}
#endif
