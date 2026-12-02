import Foundation

/// The parts of the Bible books are grouped into, in canonical order. This is the one place
/// that decides which group a book is in and what the group is called: the Books list, the
/// reader's book picker, Study, Stats, and every game's filters all read it, so they agree.
///
/// Raw values are stored in settings (Quiz's sections); see `init(storedValue:)` for the names
/// earlier versions saved.
nonisolated enum BibleBookGroup: String, CaseIterable, Identifiable, Sendable {
    case law
    case history
    case wisdomAndPoetry
    case majorProphets
    case minorProphets
    /// Acts is grouped with the Gospels, since it continues Luke.
    case gospelsAndActs
    case letters
    case revelation

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .law: "Law"
        case .history: "History"
        case .wisdomAndPoetry: "Wisdom & Poetry"
        case .majorProphets: "Major Prophets"
        case .minorProphets: "Minor Prophets"
        case .gospelsAndActs: "Gospels & Acts"
        case .letters: "Letters"
        case .revelation: "Revelation"
        }
    }

    /// `title` as a string, for places that compare or join names.
    var name: String { String(localized: title) }

    var testament: Testament {
        switch self {
        case .law, .history, .wisdomAndPoetry, .majorProphets, .minorProphets: .old
        case .gospelsAndActs, .letters, .revelation: .new
        }
    }

    var isOldTestament: Bool { testament == .old }

    /// The group's books, in canonical order.
    var bookNames: [String] {
        switch self {
        case .law:
            ["Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy"]
        case .history:
            ["Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel", "1 Kings", "2 Kings",
             "1 Chronicles", "2 Chronicles", "Ezra", "Nehemiah", "Esther"]
        case .wisdomAndPoetry:
            ["Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon"]
        case .majorProphets:
            ["Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel"]
        case .minorProphets:
            ["Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk",
             "Zephaniah", "Haggai", "Zechariah", "Malachi"]
        case .gospelsAndActs:
            ["Matthew", "Mark", "Luke", "John", "Acts"]
        case .letters:
            ["Romans", "1 Corinthians", "2 Corinthians", "Galatians", "Ephesians", "Philippians",
             "Colossians", "1 Thessalonians", "2 Thessalonians", "1 Timothy", "2 Timothy", "Titus",
             "Philemon", "Hebrews", "James", "1 Peter", "2 Peter", "1 John", "2 John", "3 John", "Jude"]
        case .revelation:
            ["Revelation"]
        }
    }

    private static let groupsByBook: [String: BibleBookGroup] = Dictionary(
        allCases.flatMap { group in group.bookNames.map { ($0, group) } },
        uniquingKeysWith: { first, _ in first }
    )

    /// The group a book is in, or nil for a name that isn't a book of the Bible.
    static func containing(_ bookName: String) -> BibleBookGroup? {
        groupsByBook[bookName]
    }

    /// The group a book is in. A name that isn't a book counts as a letter, so callers that
    /// need some group always get one.
    static func group(for bookName: String) -> BibleBookGroup {
        containing(bookName) ?? .letters
    }

    /// The books in each group that has any, in the order given.
    static func grouping(_ books: [Book]) -> [(group: BibleBookGroup, books: [Book])] {
        allCases.compactMap { group in
            let members = books.filter { Self.group(for: $0.name) == group }
            return members.isEmpty ? nil : (group, members)
        }
    }

    /// Reads a saved group, including the names Quiz saved before the groups were unified:
    /// it had Poetry, Gospels, Acts, Epistles, and Revelation (stored as "apocalypse").
    init?(storedValue: String) {
        switch storedValue {
        case "poetry": self = .wisdomAndPoetry
        case "gospels", "acts": self = .gospelsAndActs
        case "epistles": self = .letters
        case "apocalypse": self = .revelation
        default: self.init(rawValue: storedValue)
        }
    }
}
