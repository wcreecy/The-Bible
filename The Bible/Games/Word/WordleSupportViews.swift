import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct WordSetupControls: View {
    @Binding var mode: WordleView.Mode
    @Binding var hardModeEnabled: Bool
    /// A review picks its mode from the modes ready for review instead.
    @Environment(\.reviewRoundContext) private var reviewRound

    var body: some View {
        // Daily or Practice and Normal or Hard are WORD's one-tap choices, like difficulty in
        // the other games. Color preferences live in Settings > Games.
        VStack(alignment: .leading, spacing: 16) {
            if reviewRound == nil {
                GameSegmentedSetting(
                    title: Text("Game type"),
                    tint: .mint,
                    selection: $mode,
                    options: WordleView.Mode.allCases,
                    label: { Text($0.title) },
                    detail: { mode in
                        switch mode {
                        case .daily: Text("One puzzle a day. Counts toward your Daily streak.")
                        case .practice: Text("Unlimited puzzles with a separate streak.")
                        }
                    },
                    icon: \.icon
                )
            }

            GameSegmentedSetting(
                title: Text("Difficulty"),
                tint: .mint,
                selection: $hardModeEnabled,
                options: [false, true],
                label: { $0 ? Text("Hard") : Text("Normal") },
                detail: { $0 ? Text("Reuse confirmed letters in every guess.") : Text("Guess any five-letter word.") },
                icon: { $0 ? "flame.fill" : "target" }
            )
        }
    }
}

struct WordGameResponsiveLayout<
    Scoreboard: View, Board: View, Feedback: View, LetterTray: View, InputControls: View
>: View {
    let usesWideLayout: Bool
    let availableHeight: CGFloat
    let showsKeyboardCard: Bool
    let allowsKeyboardVisibilityToggle: Bool
    let showsBoardCardSecond: Bool
    let toggleKeyboardCard: () -> Void
    let swapCards: () -> Void
    let scoreboard: Scoreboard
    let board: Board
    let feedback: Feedback
    let letterTray: LetterTray
    /// Builds the keyboard (or end-of-round controls) for a given key height. The wide
    /// layout passes a height that fits the space left under the cards; the stacked
    /// layout passes nil and the caller uses its own size.
    let inputControls: (_ wideKeyHeight: CGFloat?) -> InputControls

    /// Measured height of the board and letter-tray row, which can grow past its minimum.
    @State private var mainRowHeight: CGFloat = 0

    init(
        usesWideLayout: Bool,
        availableHeight: CGFloat,
        showsKeyboardCard: Bool,
        allowsKeyboardVisibilityToggle: Bool,
        showsBoardCardSecond: Bool,
        toggleKeyboardCard: @escaping () -> Void,
        swapCards: @escaping () -> Void,
        @ViewBuilder scoreboard: () -> Scoreboard,
        @ViewBuilder board: () -> Board,
        @ViewBuilder feedback: () -> Feedback,
        @ViewBuilder letterTray: () -> LetterTray,
        @ViewBuilder inputControls: @escaping (_ wideKeyHeight: CGFloat?) -> InputControls
    ) {
        self.usesWideLayout = usesWideLayout
        self.availableHeight = availableHeight
        self.showsKeyboardCard = showsKeyboardCard
        self.allowsKeyboardVisibilityToggle = allowsKeyboardVisibilityToggle
        self.showsBoardCardSecond = showsBoardCardSecond
        self.toggleKeyboardCard = toggleKeyboardCard
        self.swapCards = swapCards
        self.scoreboard = scoreboard()
        self.board = board()
        self.feedback = feedback()
        self.letterTray = letterTray()
        self.inputControls = inputControls
    }

    /// Key height that lets all four keyboard rows, including Enter, fit below the cards.
    /// Subtracts the space between the row and the keyboard card (18), the card's padding
    /// (32), the keyboard's top padding (6), and the gaps between rows (3 × 8); each key
    /// also adds 16 of vertical padding.
    private func wideKeyHeight(mainCardHeight: CGFloat) -> CGFloat {
        let rowHeight = max(mainRowHeight, mainCardHeight)
        let keyboardSpace = availableHeight - rowHeight - 18 - 32 - 6 - 24
        return min(64, max(40, keyboardSpace / 4 - 16))
    }

    var body: some View {
        if usesWideLayout {
            let mainCardHeight = showsKeyboardCard
                ? max(360, availableHeight * 0.56)
                : max(600, availableHeight * 0.92)

            VStack(spacing: 18) {
                HStack(alignment: .top, spacing: 18) {
                    if showsBoardCardSecond {
                        letterTrayCard(height: mainCardHeight)
                        boardCard(height: mainCardHeight)
                    } else {
                        boardCard(height: mainCardHeight)
                        letterTrayCard(height: mainCardHeight)
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { mainRowHeight = $0 }

                if showsKeyboardCard {
                    VStack(spacing: 14) {
                        inputControls(wideKeyHeight(mainCardHeight: mainCardHeight))
                    }
                    .padding(AppDesignMetrics.cardPadding)
                    // Sized to its content: the keyboard while playing, and just the two rows of
                    // end-of-round buttons afterward (a fixed minimum left the lower half blank).
                    .frame(maxWidth: .infinity, alignment: .top)
                    .heroCardSurface()
                }
            }
            .frame(maxWidth: 1_180)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
        } else {
            VStack(spacing: 12) {
                scoreboard
                board
                    // On phones the board has no card of its own, so the wash sits just
                    // behind it without changing the layout.
                    .background {
                        boardWash(cornerRadius: 18)
                            .padding(-10)
                    }
                feedback
                inputControls(nil)
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
        }
    }

    private func boardCard(height: CGFloat) -> some View {
        VStack(spacing: 16) {
            HStack {
                Spacer()

                Button(action: swapCards) {
                    Label("Swap Cards", systemImage: "arrow.left.arrow.right")
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .controlSize(.small)
                .accessibilityHint("Switches the game board and letter tray cards to opposite sides")

                Button(action: toggleKeyboardCard) {
                    if showsKeyboardCard {
                        Label("Hide Keyboard", systemImage: "keyboard.chevron.compact.down")
                    } else {
                        Label("Show Keyboard", systemImage: "keyboard")
                    }
                }
                .disabled(!allowsKeyboardVisibilityToggle)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .controlSize(.small)
            }

            Spacer(minLength: 0)
            board
            feedback
            Spacer(minLength: 0)
        }
        .padding(AppDesignMetrics.cardPadding)
        .frame(maxWidth: .infinity, minHeight: height)
        .background { boardWash(cornerRadius: AppDesignMetrics.cardCornerRadius) }
        .heroCardSurface()
    }

    /// WORD's mint, faint at the top and fading out, so the board feels part of the game
    /// without competing with the tile colors.
    private func boardWash(cornerRadius: CGFloat) -> some View {
        LinearGradient(
            colors: [Color.mint.opacity(0.08), Color.mint.opacity(0.01)],
            startPoint: .top,
            endPoint: .bottom
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private func letterTrayCard(height: CGFloat) -> some View {
        VStack(spacing: 16) {
            letterTray
            Spacer(minLength: 0)
            scoreboard
        }
        .padding(AppDesignMetrics.cardPadding)
        .frame(maxWidth: .infinity, minHeight: height)
        .heroCardSurface()
    }
}

/// The letter tray beside the board on wide layouts. While the on-screen keyboard is hidden
/// (a hardware keyboard is in use), it shows the colored keyboard so every guessed letter's
/// result stays visible; the found letters below can be shuffled to help spot the word.
/// Takes the scoreboard's place in a friend's challenge, which counts toward no score:
/// what kind of round this is and the result to beat.
struct WordChallengeBanner: View {
    let challenge: WordChallenge

    private var detail: String {
        let result = challenge.senderGuesses.map { String(localized: "Your friend solved it in \($0)/6.") }
            ?? String(localized: "It stumped your friend.")
        let mode = challenge.hardMode ? String(localized: "Hard Mode. ") : ""
        return mode + result + " " + String(localized: "This round doesn’t affect your stats.")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.2.fill")
                .font(.title3)
                .foregroundStyle(.mint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Friend’s Challenge")
                    .font(.headline)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroCardSurface()
        .accessibilityElement(children: .combine)
    }
}

struct WordTriedLettersCard<Keyboard: View>: View {
    let lettersInWord: [Character]
    let keyStates: [Character: WordleKeyState]
    let letterCopies: [Character: WordleLetterCopies]
    let showsKeyboard: Bool
    /// Fills the space above the scoreboard; nil once the round is over.
    var guessDistribution: WordTrayGuessDistribution? = nil
    @ViewBuilder let keyboard: () -> Keyboard

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsKeyboard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Letters")
                        .font(.subheadline.weight(.semibold))
                    keyboard()
                }
                .padding(12)
                .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            WordLetterBox(
                title: "Letters in Word",
                letters: lettersInWord,
                keyStates: keyStates,
                letterCopies: letterCopies,
                allowsShuffle: true
            )

            if let guessDistribution {
                guessDistribution
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Past wins by guess count, shown in the letter tray while a round is played. The bar for
/// the guess being entered is highlighted, so it reads as "solving now would land here".
struct WordTrayGuessDistribution: View {
    let winsByGuess: [Int]
    let averageGuesses: Double
    /// 1 through 6: the guess currently being entered.
    let currentGuess: Int
    let isDaily: Bool

    private var hasWins: Bool { winsByGuess.contains { $0 > 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(isDaily ? "Daily Guess Distribution" : "Practice Guess Distribution", systemImage: "chart.bar.fill")
                    .font(.subheadline.weight(.semibold))

                Spacer()

                if hasWins {
                    Text("Avg \(averageGuesses, format: .number.precision(.fractionLength(1)))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Average \(averageGuesses, format: .number.precision(.fractionLength(1))) guesses per win")
                }
            }

            if hasWins {
                columns
            } else {
                Text("Win a round to see how many guesses you usually need.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Six short columns side by side, so the chart fits the tray beside the keyboard.
    private var columns: some View {
        let maxWins = max(1, winsByGuess.max() ?? 0)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(winsByGuess.enumerated()), id: \.offset) { index, wins in
                let guess = index + 1
                let isCurrent = guess == currentGuess
                VStack(spacing: 3) {
                    Text(wins, format: .number)
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(isCurrent ? Color.primary : Color.secondary)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isCurrent ? Color.mint : Color.secondary.opacity(0.35))
                        .frame(height: max(4, 32 * CGFloat(wins) / CGFloat(maxWins)))
                    Text(guess, format: .number)
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isCurrent ? Color.primary : Color.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Guess \(guess)")
                .accessibilityValue(isCurrent ? "\(wins) wins, current guess" : "\(wins) wins")
            }
        }
    }
}

struct WordLetterBox: View {
    let title: LocalizedStringResource
    let letters: [Character]
    /// Colors each letter the way the board judged it.
    let keyStates: [Character: WordleKeyState]
    /// A letter in the word more than once gets a tile per known copy, each in its own color.
    let letterCopies: [Character: WordleLetterCopies]
    let allowsShuffle: Bool

    /// One tile: a letter, which of its copies this is, and how that copy was judged.
    private struct Tile: Hashable {
        let letter: Character
        let copy: Int
        let state: WordleKeyState
    }

    @State private var shuffledOrder: [Tile] = []
    @Environment(\.gameColorBlindMode) private var colorBlind

    private let columns = [GridItem(.adaptive(minimum: 42), spacing: 8)]

    /// Green copies first, then yellow ones, letter by letter.
    private var tiles: [Tile] {
        letters.flatMap { letter -> [Tile] in
            guard let copies = letterCopies[letter], copies.total > 1 else {
                return [Tile(letter: letter, copy: 0, state: keyStates[letter] ?? .unknown)]
            }
            let states = Array(repeating: WordleKeyState.correct, count: copies.placed)
                + Array(repeating: WordleKeyState.present, count: copies.misplaced)
            return states.enumerated().map { Tile(letter: letter, copy: $0.offset, state: $0.element) }
        }
    }

    private var displayedTiles: [Tile] {
        let current = tiles
        let retained = shuffledOrder.filter { current.contains($0) }
        let additions = current.filter { !retained.contains($0) }
        return retained + additions
    }

    var body: some View {
        let tiles = displayedTiles
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title)
                    .font(.subheadline.weight(.semibold))

                Spacer()

                Text(tiles.count, format: .number)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                if allowsShuffle {
                    Button {
                        shuffledOrder = tiles.shuffled()
                    } label: {
                        Label("Shuffle Letters in Word", systemImage: "shuffle")
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .disabled(tiles.count < 2)
                }
            }

            if tiles.isEmpty {
                Text("No letters yet")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(tiles, id: \.self) { tile in
                        Text(String(tile.letter))
                            .font(.headline.monospaced().weight(.bold))
                            .foregroundStyle(tile.state.foreground(colorBlind: colorBlind))
                            .frame(maxWidth: .infinity, minHeight: 42)
                            // A clipped color, like the keys, so the tile matches the board's
                            // colors exactly; a filled shape renders darker on this card.
                            .background(
                                tile.state.fill(colorBlind: colorBlind)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            )
                            .accessibilityLabel(accessibilityLabel(for: tile))
                    }
                }
            }
        }
        .padding(12)
        .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func accessibilityLabel(for tile: Tile) -> String {
        let letter = String(tile.letter)
        return switch tile.state {
        case .correct: String(localized: "Letter \(letter), in the right spot")
        case .present: String(localized: "Letter \(letter), in the word, wrong spot")
        case .absent, .unknown: String(localized: "Letter \(letter)")
        }
    }
}

// MARK: - Filled key style for evaluated keys (absent/present/correct)
struct FilledGameKeyButtonStyle: ButtonStyle {
    var fills: [Color]
    var foreground: Color = .white
    /// Shows the key pressed without a touch, such as when its key is typed on a hardware keyboard.
    var showsPressed = false
    @Environment(\.isEnabled) private var isEnabled

    init(fill: Color, foreground: Color = .white, showsPressed: Bool = false) {
        self.init(fills: [fill], foreground: foreground, showsPressed: showsPressed)
    }

    init(fills: [Color], foreground: Color = .white, showsPressed: Bool = false) {
        self.fills = fills
        self.foreground = foreground
        self.showsPressed = showsPressed
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        // A typed key isn't covered by a finger, so it flashes brighter and shrinks further.
        let typed = showsPressed && isEnabled
        configuration.label
            .foregroundStyle(isEnabled ? foreground : .secondary)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(
                SegmentedKeyFill(colors: fills)
                    .opacity(isEnabled ? 1.0 : 0.5)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(typed ? 0.35 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(typed ? foreground : Color.white.opacity(0.12), lineWidth: typed ? 2 : 1)
            )
            .shadow(color: .black.opacity(pressed ? 0.06 : 0.12), radius: pressed ? 1 : 2, x: 0, y: pressed ? 0 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .hoverEffect(.lift)
            .scaleEffect(typed ? 0.9 : pressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.85), value: pressed)
            .animation(typed ? .easeOut(duration: 0.06) : .spring(response: 0.3, dampingFraction: 0.7), value: typed)
    }
}

/// A key or tile's fill, split when a letter's copies were judged differently: two parts
/// split diagonally (top left, then bottom right), three side by side, four in a 2 × 2 grid.
struct SegmentedKeyFill: View {
    let colors: [Color]

    var body: some View {
        switch colors.count {
        case 0:
            Color.clear
        case 1:
            colors[0]
        case 2:
            ZStack {
                colors[1]
                // Clipped like the single-color fill, so the yellow renders the same.
                colors[0].clipShape(TopLeftTriangle())
            }
        case 3:
            HStack(spacing: 0) {
                ForEach(colors.indices, id: \.self) { colors[$0] }
            }
        default:
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow { colors[0]; colors[1] }
                GridRow { colors[2]; colors[3] }
            }
        }
    }
}

/// The half of a rectangle above its bottom-left to top-right diagonal.
private struct TopLeftTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

/// All-time wins by number of guesses, with this round's bar highlighted.
struct WordGuessDistributionView: View {
    /// Wins on guess 1 through 6.
    let winsByGuess: [Int]
    /// The guess count this round was won on, if it was won.
    let highlightedGuess: Int?
    let tint: Color

    private var maxWins: Int { max(1, winsByGuess.max() ?? 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(winsByGuess.enumerated()), id: \.offset) { index, wins in
                let guess = index + 1
                let isHighlighted = guess == highlightedGuess
                HStack(spacing: 8) {
                    Text("\(guess)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .frame(width: 14, alignment: .trailing)

                    GeometryReader { proxy in
                        let fraction = CGFloat(wins) / CGFloat(maxWins)
                        let width = max(26, proxy.size.width * fraction)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(isHighlighted ? tint : Color.secondary.opacity(0.35))
                            .frame(width: width)
                            .overlay(alignment: .trailing) {
                                Text("\(wins)")
                                    .font(.caption2.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(isHighlighted ? Color.white : Color.primary)
                                    .padding(.trailing, 6)
                            }
                    }
                    .frame(height: 18)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(guess) guesses")
                .accessibilityValue(isHighlighted ? "\(wins) wins, this round" : "\(wins) wins")
            }
        }
    }
}

#if DEBUG
#Preview("Setup – Normal") {
        @Previewable @State var mode = WordleView.Mode.daily
        @Previewable @State var hard = false
        WordSetupControls(mode: $mode, hardModeEnabled: $hard)
                .padding()
}

#Preview("Setup – Hard") {
        @Previewable @State var mode = WordleView.Mode.practice
        @Previewable @State var hard = true
        WordSetupControls(mode: $mode, hardModeEnabled: $hard)
                .padding()
}
#endif
