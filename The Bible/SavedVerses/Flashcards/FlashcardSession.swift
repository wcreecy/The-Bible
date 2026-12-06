import Foundation
import Observation

/// One practice session: the cards still to go, how each one went, and an undo history.
///
/// A card's first grade in the session is the one that counts toward its schedule. Again puts
/// the card back a few places later; Got It sets it aside. Generic over the card ID so tests
/// don't need SwiftData.
@Observable
final class FlashcardSession<CardID: Hashable> {
    struct Card: Identifiable, Equatable {
        let id: CardID
        /// Never `.mixed`: a Mixed session gives each card one of the other modes.
        let mode: FlashcardMode
    }

    enum Outcome: Equatable {
        case firstTry
        case neededPractice
    }

    /// What a grade changed, so it can be undone.
    private struct Step {
        let card: Card
        let gotIt: Bool
        let queueBefore: [Card]
        let outcomesBefore: [CardID: Outcome]
        /// The card's schedule before this grade, when this grade changed it.
        let previousMemory: FlashcardMemory?
    }

    /// How many cards later a card graded Again comes back.
    static var againSpacing: Int { 3 }

    private(set) var queue: [Card]
    /// Every card the session started with, in order, so it can be played again.
    let cards: [Card]
    let total: Int
    /// Each card's first result, once it has one.
    private(set) var outcomes: [CardID: Outcome] = [:]
    /// Cards set aside, in the order they were finished.
    private(set) var finished: [CardID] = []
    private var history: [Step] = []

    /// Picks which words Blanks hides this session (`FlashcardText.hiddenWordIndices`).
    let blanksSeed: Int

    var isShowingAnswer = false
    /// Hints used on the current card.
    private(set) var hintsUsed = 0
    /// Blanks filled in on the current card, by a tap or a hint, by word index.
    private(set) var revealedBlanks: Set<Int> = []
    /// A typed answer that was checked, which counts as help when it wasn't right.
    var typedAnswerWasWrong = false

    init(cards: [Card], blanksSeed: Int = .random(in: 1...0xFFFF)) {
        self.blanksSeed = blanksSeed
        queue = cards
        self.cards = cards
        total = cards.count
    }

    /// Makes a session's cards, giving each a mode. Mixed takes turns from a random start.
    static func cards(for ids: [CardID], mode: FlashcardMode) -> [Card] {
        guard mode == .mixed else { return ids.map { Card(id: $0, mode: mode) } }
        let modes = FlashcardMode.mixable
        let start = Int.random(in: 0..<modes.count)
        return ids.enumerated().map { Card(id: $1, mode: modes[(start + $0) % modes.count]) }
    }

    var current: Card? { queue.first }
    /// The cards after this one, for the stack drawn behind it.
    var upcoming: ArraySlice<Card> { queue.dropFirst().prefix(2) }
    var isFinished: Bool { queue.isEmpty }
    var canUndo: Bool { !history.isEmpty }
    /// Whether the grade Undo would take back was Got It; nil when there's nothing to undo.
    var lastGradeWasGotIt: Bool? { history.last?.gotIt }

    /// Cards set aside, from 0 to 1.
    var progress: Double {
        total == 0 ? 1 : Double(finished.count) / Double(total)
    }

    var firstTryCount: Int { outcomes.values.filter { $0 == .firstTry }.count }
    var neededPractice: [CardID] {
        finished.filter { outcomes[$0] == .neededPractice }
    }

    func useHint() {
        hintsUsed += 1
    }

    /// Fills in one blank, in any order. It counts as a hint.
    func revealBlank(_ index: Int) {
        guard revealedBlanks.insert(index).inserted else { return }
        hintsUsed += 1
    }

    /// Grades the current card. Returns its new schedule when this is its first grade in the
    /// session, for the caller to save; later grades don't change the schedule.
    @discardableResult
    func grade(gotIt: Bool, memory: FlashcardMemory, now: Date = Date()) -> FlashcardMemory? {
        guard let card = queue.first else { return nil }
        let isFirstGrade = outcomes[card.id] == nil
        let grade: FlashcardGrade = !gotIt ? .again : (hintsUsed > 0 || typedAnswerWasWrong) ? .gotItWithHelp : .gotIt

        history.append(Step(
            card: card,
            gotIt: gotIt,
            queueBefore: queue,
            outcomesBefore: outcomes,
            previousMemory: isFirstGrade ? memory : nil
        ))

        if isFirstGrade {
            outcomes[card.id] = grade == .gotIt ? .firstTry : .neededPractice
        }
        queue.removeFirst()
        if gotIt {
            finished.append(card.id)
        } else {
            queue.insert(card, at: min(Self.againSpacing, queue.count))
        }
        resetCard()
        return isFirstGrade ? FlashcardScheduler.next(after: memory, grade: grade, now: now) : nil
    }

    /// Takes back the last grade. Returns the card, and the schedule to put back when that
    /// grade had changed it.
    func undo() -> (id: CardID, memory: FlashcardMemory?)? {
        guard let step = history.popLast() else { return nil }
        queue = step.queueBefore
        outcomes = step.outcomesBefore
        if finished.last == step.card.id {
            finished.removeLast()
        }
        resetCard()
        return (step.card.id, step.previousMemory)
    }

    /// Drops cards whose verse is no longer a favorite.
    func removeCards(notIn ids: Set<CardID>) {
        queue.removeAll { !ids.contains($0.id) }
    }

    private func resetCard() {
        isShowingAnswer = false
        hintsUsed = 0
        revealedBlanks = []
        typedAnswerWasWrong = false
    }
}
