import SwiftUI

/// A finished crossword: how it went, every answer with its clue and verse, and what to do next.
struct CrosswordResultView: View {
    @Environment(\.gameColorBlindMode) private var colorBlind
    let vm: CrosswordGameViewModel
    let puzzle: CrosswordPuzzle
    /// On iPad the Next Puzzle button is pinned below, so it isn't repeated here.
    let pinsNewPuzzle: Bool
    let onNextPuzzle: () -> Void
    let onOpenPassage: (PassageReference) -> Void

    var body: some View {
        let unassistedAnswers = puzzle.entries.filter(vm.wasSolvedWithoutHints).count
        let title: String = switch vm.outcome {
        case .solved: String(localized: "Puzzle solved!")
        case .solvedWithHelp: String(localized: "Solved with help")
        case .revealed, nil: String(localized: "Puzzle revealed")
        }
        let subtitle: String? = switch vm.outcome {
        case .solved where vm.wordHintsUsed > 0:
            String(localized: "Solved without hints: \(unassistedAnswers) of \(puzzle.entries.count) answers. Best times need no word hints.")
        case .solved:
            String(localized: "Solved without hints: \(unassistedAnswers) of \(puzzle.entries.count) answers")
        case .solvedWithHelp:
            String(localized: "Hints filled more than half the letters. Your streak continues, but it doesn't count toward a best time.")
        case .revealed, nil:
            nil
        }
        let isWin = vm.outcome == .solved || vm.outcome == .solvedWithHelp
        return VStack(spacing: 12) {
            GamePuzzleResultCard(
                title: title,
                subtitle: subtitle,
                systemImage: vm.outcome == .solved ? "checkmark.seal.fill" : (isWin ? "lightbulb.fill" : "eye.fill"),
                tint: vm.outcome == .solved ? GameFeedbackColor.correct(colorBlind: colorBlind) : CrosswordGameView.tint,
                facts: [
                    ("timer", GameTimeFormat.short(seconds: vm.elapsedSeconds), String(localized: "Time")),
                    ("character.cursor.ibeam", "\(vm.letterHintsUsed)", String(localized: "Letter hints")),
                    ("text.cursor", "\(vm.wordHintsUsed)", String(localized: "Word hints")),
                    ("checkmark.circle", "\(vm.checksUsed)", String(localized: "Checks")),
                ],
                bestTime: vm.bestTimeComparison,
                streak: GamePuzzleStreak(current: vm.currentStreak, best: vm.bestStreak, isNewBest: vm.isNewBestStreak)
            ) {
                GamePuzzleResultSection(title: "Answers", systemImage: "book.closed", tint: CrosswordGameView.tint) {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(puzzle.entries) { entry in
                            answerRow(entry)
                        }
                    }
                }
            }

            // The main action leads and takes the extra width; Settings sits beside it.
            HStack(spacing: 10) {
                if !pinsNewPuzzle {
                    Button("Next Puzzle", systemImage: "arrow.right", action: onNextPuzzle)
                        .buttonStyle(GameProminentButtonStyle(tint: CrosswordGameView.tint))
                }
                Button("Settings", systemImage: "slider.horizontal.3") { vm.changeSettings() }
                    .buttonStyle(GameSecondaryButtonStyle(tint: CrosswordGameView.tint))
                    .fixedSize(horizontal: !pinsNewPuzzle, vertical: false)
            }
        }
    }

    private func answerRow(_ entry: CrosswordPuzzle.Entry) -> some View {
        let solvedByPlayer = vm.wasSolvedWithoutHints(entry)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(entry.label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Text(entry.answer)
                    .font(.subheadline.weight(.bold).monospaced())
                if !solvedByPlayer {
                    Image(systemName: "lightbulb.fill")
                        .font(.caption)
                        .foregroundStyle(CrosswordBoardView.hintColor)
                        .accessibilityLabel("Revealed")
                }
            }
            Text(entry.clue)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
            if let reference = PassageReferenceParser.firstPassage(in: entry.reference) {
                Button(entry.reference, systemImage: "book") { onOpenPassage(reference) }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
                    .tint(CrosswordGameView.tint)
                    .accessibilityHint("Shows the verse")
            } else {
                Text(entry.reference)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension CrosswordPuzzle.Entry {
    /// "3 Across" or "5 Down".
    var label: String {
        switch direction {
        case .across: String(localized: "\(number) Across")
        case .down: String(localized: "\(number) Down")
        }
    }
}
