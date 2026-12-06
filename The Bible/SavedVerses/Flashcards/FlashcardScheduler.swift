import Foundation

/// What flashcard practice remembers about one verse.
nonisolated struct FlashcardMemory: Equatable, Sendable {
    var level: Int = 0
    var dueAt: Date?
    var practicedAt: Date?

    static let new = FlashcardMemory()

    var isNew: Bool { practicedAt == nil }
}

/// How a card went the first time it came up in a session.
nonisolated enum FlashcardGrade: Equatable, Sendable {
    /// Known without help.
    case gotIt
    /// Known, but only after a hint or a typed answer that wasn't quite right.
    case gotItWithHelp
    /// Not known yet.
    case again
}

/// A simple Leitner schedule: each clean recall moves a verse up a level and spaces its next
/// review further out; a miss starts it over. Reviews fall due at the start of a day, so a
/// verse practiced in the evening is ready the next morning.
nonisolated enum FlashcardScheduler {
    /// Days until the next review, by level.
    static let intervals = [1, 3, 7, 14, 30, 60]
    static var maxLevel: Int { intervals.count - 1 }
    /// From this level a verse counts as memorized: its reviews are a month or more apart.
    static let memorizedLevel = 4

    enum Stage: Equatable {
        case new
        case learning
        case familiar
        case memorized

        var title: LocalizedStringResource {
            switch self {
            case .new: "New"
            case .learning: "Learning"
            case .familiar: "Familiar"
            case .memorized: "Memorized"
            }
        }
    }

    static func stage(of memory: FlashcardMemory) -> Stage {
        if memory.isNew { return .new }
        if memory.level >= memorizedLevel { return .memorized }
        return memory.level >= 2 ? .familiar : .learning
    }

    static func isDue(_ memory: FlashcardMemory, now: Date = Date()) -> Bool {
        guard !memory.isNew else { return false }
        return (memory.dueAt ?? .distantPast) <= now
    }

    static func next(
        after memory: FlashcardMemory,
        grade: FlashcardGrade,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FlashcardMemory {
        let level: Int
        let days: Int
        switch grade {
        case .gotIt:
            level = min(memory.isNew ? 1 : memory.level + 1, maxLevel)
            days = intervals[level]
        case .gotItWithHelp:
            level = memory.isNew ? 0 : memory.level
            days = 1
        case .again:
            level = 0
            days = 1
        }
        let today = calendar.startOfDay(for: now)
        let due = calendar.date(byAdding: .day, value: days, to: today) ?? now.addingTimeInterval(TimeInterval(days) * 86_400)
        return FlashcardMemory(level: level, dueAt: due, practicedAt: now)
    }

    /// Of two copies of one verse's progress, the one practiced most recently.
    static func newer(_ lhs: FlashcardMemory, _ rhs: FlashcardMemory) -> FlashcardMemory {
        (rhs.practicedAt ?? .distantPast) > (lhs.practicedAt ?? .distantPast) ? rhs : lhs
    }
}

extension Favorite {
    var memory: FlashcardMemory {
        get { FlashcardMemory(level: memoryLevel, dueAt: memoryDueAt, practicedAt: memoryPracticedAt) }
        set {
            memoryLevel = newValue.level
            memoryDueAt = newValue.dueAt
            memoryPracticedAt = newValue.practicedAt
        }
    }
}
