import Foundation
import SwiftUI

enum BeatTheClockDifficulty: String, CaseIterable, Identifiable, GameDifficultyOption {
    case easy
    case normal
    case hard

    /// Seconds a clue costs on Normal and Hard.
    static let hintCost = 3
    /// Seconds the Testament hint costs, on every level.
    static let testamentHintCost = 1
    /// Seconds a wrong book takes off Survival's clock.
    static let survivalPenalty = 5
    /// Seconds a wrong pick takes off Higher or Lower's clock.
    static let higherOrLowerPenalty = 3

    var id: String { rawValue }

    /// Seconds for each Classic question.
    var roundTime: Int {
        switch self {
        case .easy: 30
        case .normal: 25
        case .hard: 20
        }
    }

    /// Seconds for each First Appearance question, a little longer for weighing four books.
    var firstAppearanceTime: Int { roundTime + 5 }

    /// The seconds Survival's clock starts with.
    var survivalStartTime: Int {
        switch self {
        case .easy: 45
        case .normal: 40
        case .hard: 30
        }
    }

    /// Seconds each right answer adds to Survival's clock.
    var survivalTimeBonus: Int {
        switch self {
        case .easy: 5
        case .normal: 4
        case .hard: 3
        }
    }

    /// The seconds for a whole game of Higher or Lower.
    var higherOrLowerTime: Int {
        switch self {
        case .easy: 75
        case .normal: 60
        case .hard: 45
        }
    }

    /// How many more books the right pick in Higher or Lower is in, at least.
    var higherOrLowerGap: Int {
        switch self {
        case .easy: 4
        case .normal: 2
        case .hard: 1
        }
    }

    /// Easy draws wrong books from anywhere; Hard from the same part of the Bible.
    var decoyScope: BeatTheClockChoiceBuilder.DecoyScope {
        switch self {
        case .easy: .anywhere
        case .normal: .sameTestament
        case .hard: .sameSection
        }
    }

    var firstAppearanceSpread: BeatTheClockChoiceBuilder.Spread {
        switch self {
        case .easy: .far
        case .normal: .random
        case .hard: .near
        }
    }

    /// Easy always shows each question's clue; the other levels charge time for it.
    var showsClueAutomatically: Bool { self == .easy }

}

/// The ways to play Countdown. Each one comes with the clock that suits it: Classic and First
/// Appearance time each question, while Survival and Higher or Lower race one clock for the game.
enum BeatTheClockMode: String, CaseIterable, Identifiable {
    // Raw values are stored in settings, stats and missed questions.
    case survival
    case classic
    case firstAppearance
    case higherOrLower

    /// The modes a review round can replay. Survival's misses are reviewed as Classic, which
    /// asks the same question, and Higher or Lower's pairs aren't worth replaying.
    static let reviewableCases: [BeatTheClockMode] = [.classic, .firstAppearance]

    /// The saved setting. Rapid Fire, which Survival replaced, opens as Survival.
    init(storedValue: String?) {
        self = storedValue == "rapidFire" ? .survival : Self(rawValue: storedValue ?? "") ?? .survival
    }

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .survival: "Survival"
        case .classic: "Classic"
        case .firstAppearance: "First Appearance"
        case .higherOrLower: "Higher or Lower"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .survival: "Pick a book that mentions each name. Right answers add time; wrong ones take it away."
        case .classic: "Pick a book that mentions each name, with a fresh timer for each question."
        case .firstAppearance: "Pick the book where each person or place first appears."
        case .higherOrLower: "Pick which of two names is found in more books."
        }
    }

    var systemImage: String {
        switch self {
        case .survival: "heart.fill"
        case .classic: "hourglass"
        case .firstAppearance: "flag.fill"
        case .higherOrLower: "arrow.up.arrow.down"
        }
    }

    /// One clock for the whole game, rather than a fresh one for each question.
    var usesGameClock: Bool { self == .survival || self == .higherOrLower }

    /// Only a timer that restarts each question can reward a quick answer.
    var awardsSpeedBonus: Bool { !usesGameClock }

    /// The mode misses are saved and reviewed under, or nil when they aren't saved.
    var reviewModeName: String? {
        switch self {
        case .survival, .classic: BeatTheClockMode.classic.rawValue
        case .firstAppearance: rawValue
        case .higherOrLower: nil
        }
    }

    /// Each mode scores on its own scale, so each keeps its own best.
    var bestScoreKind: GameBestScore.Kind {
        switch self {
        case .survival: .countdownSurvival
        case .classic: .countdown
        case .firstAppearance: .countdownFirstAppearance
        case .higherOrLower: .countdownHigherOrLower
        }
    }
}

enum BeatTheClockCategory: String, CaseIterable, Identifiable {
    case people = "People"
    case places = "Places"
    case both = "Both"

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .people: "People"
        case .places: "Places"
        case .both: "Mixed"
        }
    }
}

enum BeatTheClockRoundOutcome {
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

struct BeatTheClockQuestion: Identifiable {
    enum Subject {
        case person
        case place
    }

    let id: String
    let subject: Subject
    let label: String
    let clue: String
    let acceptableBooks: Set<String>
    /// The verse the entry was written from, shown when the round ends.
    let scriptureReference: String?
    /// Where the name appears in each book of the KJV text, for counts and links.
    var mentions: [String: BeatTheClockMention] = [:]
    /// Books that are, or might be, about this name, so they're never offered as wrong: the
    /// right answers, every book that has the name, and books with another spelling of it.
    var unsafeDecoyBooks: Set<String> = []

    /// The accepted book that mentions the name most, when there's a clear one.
    var bestKnownBook: String? {
        let counted = acceptableBooks.compactMap { book in mentions[book].map { (book, $0.verseCount) } }
        guard let best = counted.max(by: { $0.1 < $1.1 }), best.1 > 0 else { return nil }
        // A tie for most means no single book is the obvious answer.
        guard counted.filter({ $0.1 == best.1 }).count == 1 else { return nil }
        return best.0
    }

    /// "Old Testament", "New Testament" or both, from the accepted books.
    var testamentHint: String {
        let testaments = Set(acceptableBooks.map { BibleBookGroup.group(for: $0).testament })
        switch (testaments.contains(.old), testaments.contains(.new)) {
        case (true, false): return String(localized: "Found in the Old Testament.")
        case (false, true): return String(localized: "Found in the New Testament.")
        default: return String(localized: "Found in both Testaments.")
        }
    }
}
