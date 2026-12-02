import GameController
import SwiftUI

// MARK: - iPad workspace

struct CrosswordInspectorView: View {
    let puzzle: CrosswordPuzzle
    let guesses: [CrosswordPuzzle.Cell: Character]
    let wrongCells: Set<CrosswordPuzzle.Cell>
    let currentEntry: CrosswordPuzzle.Entry?
    /// The solve time so far, read by the status bar once a second.
    let elapsedSeconds: () -> Int
    let letterHintsUsed: Int
    let wordHintsUsed: Int
    let checksUsed: Int
    let canUseLetterHint: Bool
    let canUseWordHint: Bool
    let canToggleDirection: Bool
    let isFilledWithMistakes: Bool
    let checkMessage: String?
    let tint: Color
    @Binding var showsKeyboard: Bool
    @Binding var isPencilMode: Bool
    let selectEntry: (CrosswordPuzzle.Entry) -> Void
    let moveToEntry: (Int) -> Void
    let toggleDirection: () -> Void
    let revealLetter: () -> Void
    let revealWord: () -> Void
    let checkPuzzle: () -> Void
    let removeWrongLetters: () -> Void
    let typeLetter: (Character) -> Void
    let deleteBackward: () -> Void
    let showReference: (CrosswordPuzzle.Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CrosswordStatusBar(
                puzzle: puzzle,
                guesses: guesses,
                elapsedSeconds: elapsedSeconds,
                hintsUsed: letterHintsUsed + wordHintsUsed,
                checksUsed: checksUsed,
                tint: tint
            )

            if let currentEntry {
                CrosswordActiveClueCard(
                    entry: currentEntry,
                    tint: tint,
                    canToggleDirection: canToggleDirection,
                    previous: { moveToEntry(-1) },
                    next: { moveToEntry(1) },
                    toggleDirection: toggleDirection,
                    showReference: { showReference(currentEntry) }
                )
            }

            CrosswordInspectorTools(
                isPencilMode: $isPencilMode,
                canUseLetterHint: canUseLetterHint,
                canUseWordHint: canUseWordHint,
                isFilledWithMistakes: isFilledWithMistakes,
                checkMessage: checkMessage,
                wrongLetterCount: wrongCells.count,
                tint: tint,
                revealLetter: revealLetter,
                revealWord: revealWord,
                checkPuzzle: checkPuzzle,
                removeWrongLetters: removeWrongLetters
            )

            DisclosureGroup(isExpanded: $showsKeyboard) {
                CrosswordKeyboardView(onLetter: typeLetter, onDelete: deleteBackward)
                    .padding(.top, 10)
            } label: {
                Label("Touch Keyboard", systemImage: "keyboard")
                    .font(.subheadline.weight(.semibold))
            }
            .padding(12)
            .heroCardSurface()

            CrosswordClueListCard(
                puzzle: puzzle,
                guesses: guesses,
                wrongCells: wrongCells,
                currentEntry: currentEntry,
                tint: tint,
                selectEntry: selectEntry
            )
            .frame(maxHeight: .infinity)
            .layoutPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct CrosswordStatusBar: View {
    let puzzle: CrosswordPuzzle
    let guesses: [CrosswordPuzzle.Cell: Character]
    let elapsedSeconds: () -> Int
    let hintsUsed: Int
    let checksUsed: Int
    let tint: Color

    private var completedEntries: Int {
        puzzle.entries.filter { entry in
            entry.cells.allSatisfy { guesses[$0] != nil }
        }.count
    }

    var body: some View {
        HStack(spacing: 0) {
            // The only part of the panel that changes every second.
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                item(GameTimeFormat.short(seconds: elapsedSeconds()), label: "Time", systemImage: "timer")
            }
            Divider()
            item("\(completedEntries)/\(puzzle.entries.count)", label: "Answers", systemImage: "list.number")
            Divider()
            item("\(hintsUsed)", label: "Hints", systemImage: "lightbulb")
            Divider()
            item("\(checksUsed)", label: "Checks", systemImage: "checkmark.circle")
        }
        .padding(.vertical, 10)
        .heroCardSurface()
        .accessibilityElement(children: .contain)
    }

    private func item(_ value: String, label: LocalizedStringKey, systemImage: String) -> some View {
        VStack(spacing: 3) {
            Label(value, systemImage: systemImage)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .labelStyle(.titleAndIcon)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct CrosswordActiveClueCard: View {
    let entry: CrosswordPuzzle.Entry
    let tint: Color
    let canToggleDirection: Bool
    let previous: () -> Void
    let next: () -> Void
    let toggleDirection: () -> Void
    let showReference: () -> Void

    private var directionLabel: String {
        switch entry.direction {
        case .across: String(localized: "Across")
        case .down: String(localized: "Down")
        }
    }

    private var directionButtonAccessibilityLabel: String {
        switch (entry.direction, canToggleDirection) {
        case (.across, true):
            String(localized: "Across. Switch to Down")
        case (.down, true):
            String(localized: "Down. Switch to Across")
        case (.across, false):
            String(localized: "Across. No Down answer at this square")
        case (.down, false):
            String(localized: "Down. No Across answer at this square")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button("Previous clue", systemImage: "chevron.left", action: previous)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(entry.number) \(directionLabel)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(tint)
                    Text(entry.clue)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(
                    directionLabel,
                    systemImage: entry.direction == .across ? "arrow.left.and.right" : "arrow.up.and.down",
                    action: toggleDirection
                )
                    .disabled(!canToggleDirection)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .accessibilityLabel(directionButtonAccessibilityLabel)

                Button("Next clue", systemImage: "chevron.right", action: next)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
            }

            HStack {
                Label("\(entry.answer.count) letters", systemImage: "textformat.size")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                if !entry.reference.isEmpty {
                    Button("Scripture Hint", systemImage: "book", action: showReference)
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }
        }
        .padding(14)
        .heroCardSurface()
    }
}

struct CrosswordInspectorTools: View {
    @Environment(\.gameColorBlindMode) private var colorBlind
    @Binding var isPencilMode: Bool
    let canUseLetterHint: Bool
    let canUseWordHint: Bool
    let isFilledWithMistakes: Bool
    let checkMessage: String?
    let wrongLetterCount: Int
    let tint: Color
    let revealLetter: () -> Void
    let revealWord: () -> Void
    let checkPuzzle: () -> Void
    let removeWrongLetters: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text("Reveal")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Button("Letter", systemImage: "character.cursor.ibeam", action: revealLetter)
                    .disabled(!canUseLetterHint)
                    .buttonStyle(.gameHint(tint: tint))
                    .accessibilityLabel("Reveal a letter")
                Button("Word", systemImage: "text.cursor", action: revealWord)
                    .disabled(!canUseWordHint)
                    .buttonStyle(.gameHint(tint: tint))
                    .accessibilityLabel("Reveal the current word")

                Divider()
                    .frame(height: 24)

                Button("Check", systemImage: "checkmark.circle.fill", action: checkPuzzle)
                    .buttonStyle(.glassProminent)
                    .tint(isFilledWithMistakes ? .orange : tint)

                Toggle(isOn: $isPencilMode) {
                    Label("Pencil", systemImage: "pencil")
                }
                .toggleStyle(.button)
                .tint(tint)
                .accessibilityHint("Letters you type now are drawn in gray as guesses")
            }
            .buttonStyle(.glass)
            .frame(maxWidth: .infinity)

            if isFilledWithMistakes {
                Text("The board is full, but some letters are wrong. Check the puzzle to find them.")
                    .foregroundStyle(.orange)
            } else if let checkMessage {
                Text(checkMessage)
                    .foregroundStyle(.secondary)
            }

            if wrongLetterCount > 0 {
                Button("Remove All Wrong Letters", systemImage: "eraser.fill", action: removeWrongLetters)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.glass)
                    .tint(GameFeedbackColor.wrong(colorBlind: colorBlind))
                    .accessibilityLabel("Remove \(wrongLetterCount) wrong letters")
            }
        }
        .font(.footnote)
    }
}

struct CrosswordClueListCard: View {
    let puzzle: CrosswordPuzzle
    let guesses: [CrosswordPuzzle.Cell: Character]
    let wrongCells: Set<CrosswordPuzzle.Cell>
    let currentEntry: CrosswordPuzzle.Entry?
    let tint: Color
    let selectEntry: (CrosswordPuzzle.Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Clues", systemImage: "list.bullet.rectangle")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            Divider()

            ScrollView {
                CrosswordClueBrowser(
                    puzzle: puzzle,
                    guesses: guesses,
                    wrongCells: wrongCells,
                    currentEntry: currentEntry,
                    tint: tint,
                    selectEntry: selectEntry
                )
                .padding(.vertical, 2)
                .padding(.trailing, 4)
            }
            .scrollIndicators(.visible)
        }
        .padding(12)
        .heroCardSurface()
    }
}

struct CrosswordClueBrowser: View {
    let puzzle: CrosswordPuzzle
    let guesses: [CrosswordPuzzle.Cell: Character]
    let wrongCells: Set<CrosswordPuzzle.Cell>
    let currentEntry: CrosswordPuzzle.Entry?
    let tint: Color
    let selectEntry: (CrosswordPuzzle.Entry) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) {
                section("Across", entries: puzzle.acrossEntries)
                section("Down", entries: puzzle.downEntries)
            }
            VStack(alignment: .leading, spacing: 16) {
                section("Across", entries: puzzle.acrossEntries)
                section("Down", entries: puzzle.downEntries)
            }
        }
    }

    private func section(_ title: LocalizedStringKey, entries: [CrosswordPuzzle.Entry]) -> some View {
        CrosswordClueSection(
            title: title,
            entries: entries,
            guesses: guesses,
            wrongCells: wrongCells,
            currentEntry: currentEntry,
            tint: tint,
            selectEntry: selectEntry
        )
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct CrosswordClueSection: View {
    let title: LocalizedStringKey
    let entries: [CrosswordPuzzle.Entry]
    let guesses: [CrosswordPuzzle.Cell: Character]
    let wrongCells: Set<CrosswordPuzzle.Cell>
    let currentEntry: CrosswordPuzzle.Entry?
    let tint: Color
    let selectEntry: (CrosswordPuzzle.Entry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)

            ForEach(entries) { entry in
                CrosswordClueRow(
                    entry: entry,
                    guesses: guesses,
                    wrongCells: wrongCells,
                    isCurrent: entry == currentEntry,
                    tint: tint,
                    action: { selectEntry(entry) }
                )
            }
        }
    }
}

struct CrosswordClueRow: View {
    @Environment(\.gameColorBlindMode) private var colorBlind
    let entry: CrosswordPuzzle.Entry
    let guesses: [CrosswordPuzzle.Cell: Character]
    let wrongCells: Set<CrosswordPuzzle.Cell>
    let isCurrent: Bool
    let tint: Color
    let action: () -> Void

    private var filledCount: Int {
        entry.cells.filter { guesses[$0] != nil }.count
    }

    private var isFilled: Bool {
        filledCount == entry.cells.count
    }

    private var hasCheckedError: Bool {
        !wrongCells.isDisjoint(with: entry.cells)
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text("\(entry.number)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .frame(minWidth: 22, alignment: .trailing)

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.clue)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                    Text("\(filledCount)/\(entry.cells.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if hasCheckedError {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(GameFeedbackColor.wrong(colorBlind: colorBlind))
                        .accessibilityLabel("Has an incorrect letter")
                } else if isFilled {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(tint)
                        .accessibilityLabel("Filled")
                } else if filledCount > 0 {
                    Image(systemName: "circle.lefthalf.filled")
                        .foregroundStyle(tint)
                        .accessibilityLabel("Partially filled")
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .background(isCurrent ? tint.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// Hint button text that fills the button, so all four glass buttons share the width evenly.
struct CrosswordHintLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.title
            .frame(maxWidth: .infinity)
    }
}

// MARK: - Keyboard

/// An on-screen QWERTY keyboard for typing into the crossword.
struct CrosswordKeyboardView: View {
    var keyHeight: CGFloat = 40
    let onLetter: (Character) -> Void
    let onDelete: () -> Void

    var body: some View {
        GameLetterKeyboard(keyHeight: keyHeight, onLetter: onLetter, onDelete: onDelete)
    }
}
