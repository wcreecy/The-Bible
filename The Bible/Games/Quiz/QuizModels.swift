import Foundation
import SwiftUI

enum QuizMode: String, CaseIterable, Identifiable {
    case standard
    case reverse
    /// A board of books that empties one at a time; the sooner the right tap, the more points.
    case lastBookStanding

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .standard: "Standard"
        case .reverse: "Reverse"
        case .lastBookStanding: "Last Book Standing"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .standard: "Verse text → book"
        case .reverse: "Reference → verse text"
        case .lastBookStanding: "Books disappear until one is left"
        }
    }

    var systemImage: String {
        switch self {
        case .standard: "book.closed"
        case .reverse: "text.quote"
        case .lastBookStanding: "square.grid.3x3.topleft.filled"
        }
    }

    /// Standard and Last Book Standing show a verse and ask for its book.
    var asksForBook: Bool { self != .reverse }
}

enum QuizDifficulty: String, CaseIterable, Identifiable, GameDifficultyOption {
    case easy
    case normal
    case hard

    /// Seconds the previous verse costs on a timed difficulty.
    static let contextCost = 3

    var id: String { rawValue }

    /// Seconds per verse, or nil for no time limit.
    var timeLimit: Int? {
        switch self {
        case .easy: nil
        case .normal: 18
        case .hard: 15
        }
    }

    /// Seconds the previous verse costs; free when there's no timer.
    var contextCost: Int { timeLimit == nil ? 0 : Self.contextCost }

    /// Books on a Last Book Standing board, the right one included.
    var boardSize: Int {
        switch self {
        case .easy: 8
        case .normal: 10
        case .hard: 12
        }
    }

    /// Seconds to read the verse before Last Book Standing's books start to go.
    var boardReadingSeconds: Double {
        switch self {
        case .easy: 4
        case .normal: 3
        case .hard: 2
        }
    }

    /// Seconds between books leaving the board.
    var boardRemovalInterval: Double {
        switch self {
        case .easy: 2
        case .normal: 1.5
        case .hard: 1.2
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .easy:
            "No time limit. Wrong choices come from other parts of the Bible."
        case .normal:
            "18 seconds per verse. Wrong choices come from anywhere in your categories."
        case .hard:
            "15 seconds per verse. Wrong choices come from the same part of the Bible, such as all four Gospels."
        }
    }

}

/// Quiz's own rules for the Bible's book groups.
extension BibleBookGroup {
    /// Hard draws wrong choices from these groups. Revelation is a single book, so it shares
    /// with the Letters.
    var hardFamily: [BibleBookGroup] {
        switch self {
        case .revelation: [.letters, .revelation]
        default: [self]
        }
    }

    /// How the Section Hint names this part of the Bible: "It's from \(hintPhrase)."
    /// Revelation is one book, so naming it would give the answer away; its hint names the
    /// Letters too, the same grouping Hard uses for wrong choices.
    var hintPhrase: String {
        switch self {
        case .law: String(localized: "the Law")
        case .history: String(localized: "the History books")
        case .wisdomAndPoetry: String(localized: "the Wisdom & Poetry books")
        case .majorProphets: String(localized: "the Major Prophets")
        case .minorProphets: String(localized: "the Minor Prophets")
        case .gospelsAndActs: String(localized: "the Gospels & Acts")
        case .letters: String(localized: "the Letters")
        case .revelation: String(localized: "the Letters or Revelation")
        }
    }
}

enum QuizOutcome {
    case correct
    case incorrect
    case timedOut

    var title: LocalizedStringKey {
        switch self {
        case .correct: "Correct"
        case .incorrect: "Incorrect"
        case .timedOut: "Time’s Up"
        }
    }

    var systemImage: String {
        switch self {
        case .correct: "checkmark.circle.fill"
        case .incorrect: "xmark.circle.fill"
        case .timedOut: "hourglass.bottomhalf.filled"
        }
    }

    func tint(colorBlind: Bool) -> Color {
        GameFeedbackColor.result(isCorrect: self == .correct, colorBlind: colorBlind)
    }
}

struct QuizQuestion: Identifiable {
    let id = UUID()
    let verseText: String
    let correctBook: String
    let chapter: Int
    let verse: Int
    /// The verse before this one, offered as a hint.
    let contextText: String?
    let options: [String]
    var mode: QuizMode = .standard
    /// Full verse metadata in the same order as the Reverse answer texts.
    var optionVerses: [QuizVerse] = []
    var correctAnswer: String { mode == .reverse ? verseText : correctBook }
    var reference: String { "\(correctBook) \(chapter):\(verse)" }
    var prompt: String { mode == .reverse ? reference : "“\(verseText)”" }
    var selected: String?
    var outcome: QuizOutcome?
    var contextRevealed = false
    /// Wrong answers taken away by 50/50, or gone from a Last Book Standing board.
    var removedOptions: Set<String> = []
    /// The order Last Book Standing takes wrong books away: other Testament first, then other
    /// parts of the Bible, so the board narrows toward the answer. Empty in the other modes.
    var removalOrder: [String] = []
    /// Seconds to read the verse, then seconds between books leaving, for Last Book Standing.
    var boardReadingSeconds: Double = 0
    var boardRemovalInterval: Double = 0
    /// Points a right Last Book Standing tap scored: the wrong books still standing.
    var boardPoints = 0
    var lifelinesUsed: Set<QuizLifeline> = []
    /// Seconds the extra-time lifeline added to this question.
    var bonusSeconds = 0
    /// The timer was off at some point, so the answer can't earn a speed bonus.
    var wasTimerOff = false
    var earnedSpeedBonus = false
    /// The chapter's one-line summary from the Study notes, shown after answering.
    /// Chapters offered for the bonus after a correct book; empty when there's no bonus.
    var chapterOptions: [Int] = []
    var chapterGuess: Int?

    /// Identifies the verse for missed-question review.
    var reviewID: String { mode == .reverse ? reference : "\(correctBook)|\(chapter)|\(verse)" }

    var earnedChapterBonus: Bool { chapterGuess == chapter }

    /// Books still on the board, the right one included.
    var booksLeft: Int { options.count - removedOptions.count }

    /// Help used on this question, for the round summary: lifelines and the previous verse.
    var hintCount: Int { lifelinesUsed.count + (contextRevealed ? 1 : 0) }
}

/// Help a player can use once per round.
enum QuizLifeline: CaseIterable, Hashable {
    /// Removes two wrong answers.
    case fiftyFifty
    /// Names the part of the Bible the verse is from. Standard mode only.
    case sectionHint
    /// Adds ten seconds to the clock. Not on Easy, which has no timer.
    case extraTime

    static let extraSeconds = 10
}
