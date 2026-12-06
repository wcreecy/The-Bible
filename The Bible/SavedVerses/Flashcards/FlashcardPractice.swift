import Foundation
import SwiftData

/// How a card asks for a verse. Raw values are saved in settings.
enum FlashcardMode: String, CaseIterable, Identifiable {
    case verse
    case reference
    case blanks
    case firstLetters
    case mixed

    var id: String { rawValue }

    /// The modes a Mixed session takes turns between.
    static let mixable: [FlashcardMode] = [.verse, .firstLetters, .blanks, .reference]

    var title: LocalizedStringResource {
        switch self {
        case .verse: "Verse"
        case .reference: "Reference"
        case .blanks: "Blanks"
        case .firstLetters: "First Letters"
        case .mixed: "Mixed"
        }
    }

    var detail: LocalizedStringResource {
        switch self {
        case .verse: "See the reference and recite the verse."
        case .reference: "Read the verse and name its reference."
        case .blanks: "Fill in the missing words of the verse."
        case .firstLetters: "Recite the verse from the first letter of each word."
        case .mixed: "A different way to practice on each card."
        }
    }

    /// What the front of the card asks for.
    var instruction: LocalizedStringResource {
        switch self {
        case .verse: "Recite the verse"
        case .reference: "Name the reference"
        case .blanks: "Fill in the blanks"
        case .firstLetters: "Recite from the first letters"
        case .mixed: "Practice"
        }
    }

    var systemImage: String {
        switch self {
        case .verse: "text.quote"
        case .reference: "book.closed"
        case .blanks: "rectangle.dashed"
        case .firstLetters: "textformat.characters"
        case .mixed: "shuffle"
        }
    }

    /// Whether the answer can be typed and checked. Blanks are revealed by tapping instead.
    var canTypeAnswer: Bool {
        switch self {
        case .verse, .reference, .firstLetters: true
        case .blanks, .mixed: false
        }
    }

    /// Whether the answer is the verse, rather than its reference.
    var answerIsVerse: Bool { self != .reference }
}

/// How many words Blanks hides. Raw values are saved in settings.
enum FlashcardWordsHidden: String, CaseIterable, Identifiable {
    case fewer
    case some
    case most

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .fewer: "Fewer"
        case .some: "Some"
        case .most: "Most"
        }
    }
}

/// Which favorites a session draws from.
enum FlashcardDeckFilter: Hashable {
    /// Verses due for review, then new ones.
    case due
    case all
    case recentlySaved
    /// Verses already memorized, for keeping them fresh.
    case memorized
    case book(String)

    /// How many of the newest favorites Recently Saved takes.
    static let recentCount = 10
}

/// How many cards a session holds. Raw values are saved in settings.
enum FlashcardSessionSize: Int, CaseIterable, Identifiable {
    case ten = 10
    case twenty = 20
    case all = 0

    var id: Int { rawValue }

    var limit: Int? { self == .all ? nil : rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .ten: "10"
        case .twenty: "20"
        case .all: "All"
        }
    }
}

/// How many new verses Due & New starts each day. Raw values are saved in settings; 0 is no
/// limit.
enum FlashcardNewPerDay: Int, CaseIterable, Identifiable {
    case three = 3
    case five = 5
    case ten = 10
    case twenty = 20
    case unlimited = 0

    var id: Int { rawValue }

    var limit: Int? { self == .unlimited ? nil : rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .three: "3"
        case .five: "5"
        case .ten: "10"
        case .twenty: "20"
        case .unlimited: "No Limit"
        }
    }
}

/// The text work behind each card: hiding words, first letters, hints, and checking a typed answer.
enum FlashcardText {
    /// The verse split where it has spaces, so punctuation stays with its word.
    static func words(_ text: String) -> [String] {
        text.split(separator: " ").map(String.init)
    }

    private static func letterCount(_ word: String) -> Int {
        word.filter(\.isLetter).count
    }

    // MARK: Blanks

    /// The words Blanks hides. Which words go depends on the text, the amount, and `seed`: each
    /// session has its own seed, so a verse hides different words each time it's practiced,
    /// and the same words whenever it comes back within one session.
    static func hiddenWordIndices(in words: [String], amount: FlashcardWordsHidden, seed: Int = 0) -> [Int] {
        let minimumLetters = amount == .most ? 3 : 4
        var hidden: [Int] = []
        var wordIndex = 0
        for (index, word) in words.enumerated() {
            let letters = word.filter(\.isLetter)
            guard letters.count >= minimumLetters else { continue }
            // A simple, stable mix of the word and its place decides whether it goes.
            let start = (wordIndex &+ seed &* 7919) & 0xFFFF
            let mix = letters.unicodeScalars.reduce(start) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
            let hides = switch amount {
            case .fewer: mix % 5 == 0
            case .some: mix % 3 == 0
            case .most: mix % 3 != 0
            }
            if hides { hidden.append(index) }
            wordIndex += 1
        }
        // Always hide at least one word: the longest.
        if hidden.isEmpty,
           let longest = words.indices.max(by: { letterCount(words[$0]) < letterCount(words[$1]) }),
           letterCount(words[longest]) > 0 {
            hidden = [longest]
        }
        return hidden
    }

    /// A word's punctuation around a gap, such as ("", ";") for "want;", so a blank still reads
    /// as part of the sentence.
    static func punctuation(around word: String) -> (leading: String, trailing: String) {
        let leading = word.prefix { !$0.isLetter && !$0.isNumber }
        let trailing = word.reversed().prefix { !$0.isLetter && !$0.isNumber }
        guard leading.count < word.count else { return (String(word), "") }
        return (String(leading), String(trailing.reversed()))
    }

    // MARK: First letters

    /// "shepherd;" becomes "s;". Leading punctuation, such as a quotation mark, stays.
    static func firstLetter(of word: String) -> String {
        guard let first = word.firstIndex(where: { $0.isLetter || $0.isNumber }) else { return word }
        let (leading, trailing) = punctuation(around: word)
        return leading + String(word[first]) + trailing
    }

    // MARK: Hints

    /// How many hints a card can give before the answer is all there.
    static func hintLimit(mode: FlashcardMode, verseWords: [String], hiddenCount: Int) -> Int {
        switch mode {
        case .verse, .firstLetters: verseWords.count
        case .blanks: hiddenCount
        // The book, then the chapter.
        case .reference: 2
        case .mixed: 0
        }
    }

    /// The reference as far as `hints` have revealed it: "John", then "John 3".
    static func partialReference(bookName: String, chapterNumber: Int, hints: Int) -> String? {
        switch hints {
        case ..<1: nil
        case 1: bookName
        default: "\(bookName) \(chapterNumber)"
        }
    }

    // MARK: Checking a typed answer

    /// How close a typed verse came, and which of the verse's words it missed.
    struct VerseCheck: Equatable {
        /// From 0 to 1. Extra words count against it, as missing ones do.
        let score: Double
        /// Indices into `words(verse)`.
        let missedWordIndices: Set<Int>

        /// Close enough to count as known, allowing for a typo or two.
        var isCorrect: Bool { score >= 0.9 }

        var percent: Int { Int((score * 100).rounded()) }
    }

    /// Compares words in order, ignoring case, punctuation, and accents.
    static func check(typed: String, against verse: String) -> VerseCheck {
        let verseWords = words(verse).map { normalized($0) }
        let typedWords = words(typed).map { normalized($0) }.filter { !$0.isEmpty }
        // Words that are only punctuation, such as a dash, aren't asked for.
        let asked = verseWords.indices.filter { !verseWords[$0].isEmpty }
        guard !asked.isEmpty else { return VerseCheck(score: 1, missedWordIndices: []) }

        let matched = longestCommonSubsequence(asked.map { verseWords[$0] }, typedWords).map { asked[$0] }
        let score = 2 * Double(matched.count) / Double(asked.count + typedWords.count)
        return VerseCheck(score: score, missedWordIndices: Set(asked).subtracting(matched))
    }

    /// Whether a typed reference names the verse. "John 3:16", "john 3.16", "1 Cor 13:4", and
    /// "Psalm 23:1" all count; "Jn 3:16" is too short to tell.
    static func referenceMatches(_ typed: String, bookName: String, chapterNumber: Int, verseNumber: Int) -> Bool {
        let pattern = /^\s*(.*?)\s*(\d+)\s*[:.\s]\s*(\d+)\s*$/
        guard let match = typed.wholeMatch(of: pattern),
              Int(match.2) == chapterNumber,
              Int(match.3) == verseNumber else { return false }
        let book = String(match.1)
        if BibleBookNameMatcher.canonicalName(for: book, in: [bookName]) != nil { return true }
        // A short form such as "Gen" or "1 Cor", if it's at least three letters.
        let key = BibleBookNameMatcher.normalized(book)
        return key.filter(\.isLetter).count >= 3 && BibleBookNameMatcher.normalized(bookName).hasPrefix(key)
    }

    private static func normalized(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }

    /// The indices in `a` of a longest run of words `a` and `b` share in order.
    private static func longestCommonSubsequence(_ a: [String], _ b: [String]) -> [Int] {
        guard !a.isEmpty, !b.isEmpty else { return [] }
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var result: [Int] = []
        var i = 0
        var j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                result.append(i)
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return result
    }
}

/// Picks a session's verses.
enum FlashcardDeck {
    struct Entry<ID: Hashable> {
        let id: ID
        let memory: FlashcardMemory
        let savedAt: Date
        let bookName: String
        var isSkipped = false
    }

    /// The verses for a session, shuffled. Due and New takes reviews that are due first,
    /// longest overdue first, then new verses, newest saved first, so a fresh favorite gets
    /// learned soon. `newPerDay` caps how many new verses start each day, counting ones
    /// already started today. Verses skipped in Saved Verses never come up.
    static func select<ID>(
        from entries: [Entry<ID>],
        filter: FlashcardDeckFilter,
        limit: Int?,
        newPerDay: Int? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ID] {
        let entries = entries.filter { !$0.isSkipped }
        var chosen: [Entry<ID>]
        switch filter {
        case .due:
            let due = entries
                .filter { FlashcardScheduler.isDue($0.memory, now: now) }
                .sorted { ($0.memory.dueAt ?? .distantPast) < ($1.memory.dueAt ?? .distantPast) }
            let new = entries
                .filter(\.memory.isNew)
                .sorted { $0.savedAt > $1.savedAt }
                .prefix(newAvailable(in: entries, newPerDay: newPerDay, now: now, calendar: calendar))
            chosen = due + new
        case .all:
            chosen = entries.shuffled()
        case .recentlySaved:
            chosen = Array(entries.sorted { $0.savedAt > $1.savedAt }.prefix(FlashcardDeckFilter.recentCount))
        case .memorized:
            chosen = entries.filter { FlashcardScheduler.stage(of: $0.memory) == .memorized }.shuffled()
        case .book(let name):
            chosen = entries.filter { $0.bookName == name }.shuffled()
        }
        if let limit {
            chosen = Array(chosen.prefix(limit))
        }
        return chosen.map(\.id).shuffled()
    }

    /// How many new verses can still start today.
    private static func newAvailable<ID>(in entries: [Entry<ID>], newPerDay: Int?, now: Date, calendar: Calendar) -> Int {
        let new = entries.filter(\.memory.isNew).count
        guard let newPerDay else { return new }
        let startedToday = entries.filter { $0.memory.startedAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false }.count
        return min(new, max(0, newPerDay - startedToday))
    }

    struct Counts: Equatable {
        /// Verses in flashcards: every favorite but the skipped ones.
        var total = 0
        var due = 0
        /// Never practiced.
        var new = 0
        /// New verses that can start today, within the daily limit.
        var newToday = 0
        var memorized = 0
        var skipped = 0
        /// When the next review falls due, if none is due now.
        var nextDue: Date?

        /// Something to practice in Due & New today.
        var hasWorkToday: Bool { due + newToday > 0 }
    }

    static func counts<ID>(
        for entries: [Entry<ID>],
        newPerDay: Int? = nil,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Counts {
        var counts = Counts()
        counts.skipped = entries.filter(\.isSkipped).count
        let entries = entries.filter { !$0.isSkipped }
        counts.total = entries.count
        for entry in entries {
            if entry.memory.isNew {
                counts.new += 1
            } else if FlashcardScheduler.isDue(entry.memory, now: now) {
                counts.due += 1
            } else if let dueAt = entry.memory.dueAt {
                counts.nextDue = min(counts.nextDue ?? dueAt, dueAt)
            }
            if FlashcardScheduler.stage(of: entry.memory) == .memorized {
                counts.memorized += 1
            }
        }
        counts.newToday = newAvailable(in: entries, newPerDay: newPerDay, now: now, calendar: calendar)
        if counts.due > 0 { counts.nextDue = nil }
        return counts
    }
}

extension FlashcardDeck.Entry where ID == PersistentIdentifier {
    init(_ favorite: Favorite) {
        self.init(
            id: favorite.persistentModelID,
            memory: favorite.memory,
            savedAt: favorite.createdAt,
            bookName: favorite.bookName,
            isSkipped: favorite.memorySkipped
        )
    }
}
