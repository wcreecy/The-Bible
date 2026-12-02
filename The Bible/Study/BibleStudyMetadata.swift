import SwiftUI

/// The Study page's book filter: every book, a testament, or one of the Bible's book groups.
enum StudyTestamentFilter: Hashable, CaseIterable, Identifiable {
    case all
    case oldTestament
    case newTestament
    case group(BibleBookGroup)

    static var allCases: [StudyTestamentFilter] {
        [.all, .oldTestament, .newTestament] + BibleBookGroup.allCases.map(Self.group)
    }

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "All Books"
        case .oldTestament: "Old Testament"
        case .newTestament: "New Testament"
        case .group(let group): group.name
        }
    }

    func includes(_ book: Book) -> Bool {
        switch self {
        case .all: true
        case .oldTestament: BibleBookGroup.group(for: book.name).isOldTestament
        case .newTestament: !BibleBookGroup.group(for: book.name).isOldTestament
        case .group(let group): BibleBookGroup.containing(book.name) == group
        }
    }
}

enum BibleStudyMetadata {
    /// The kind of writing a book is, for its overview tag and reading tip. This is a literary
    /// genre, not a book group (`BibleBookGroup`): Acts is history and Revelation apocalyptic,
    /// though they're grouped with the Gospels and on their own.
    static func genre(for bookName: String) -> String {
        switch bookName {
        case "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy": "Law"
        case "Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel", "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra", "Nehemiah", "Esther", "Acts": "History"
        case "Job", "Psalms", "Proverbs", "Ecclesiastes", "Song of Solomon": "Wisdom & Poetry"
        case "Isaiah", "Jeremiah", "Lamentations", "Ezekiel", "Daniel", "Hosea", "Joel", "Amos", "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk", "Zephaniah", "Haggai", "Zechariah", "Malachi": "Prophecy"
        case "Matthew", "Mark", "Luke", "John": "Gospel"
        case "Revelation": "Apocalyptic"
        default: "Letter"
        }
    }

    static func readingTip(for bookName: String) -> String {
        switch genre(for: bookName) {
        case "Law": "Read for God’s covenant and the way it shaped Israel’s life together."
        case "History": "Follow the people, setting, and turning points that move the larger story forward."
        case "Wisdom & Poetry": "Read slowly; imagery and parallel lines often carry the point."
        case "Prophecy": "Notice both the original setting and the call to faithfulness and hope."
        case "Gospel": "Watch what Jesus does and says, and how people respond to him."
        case "Apocalyptic": "Read its symbols as a vision of hope and God’s ultimate reign."
        default: "Follow the author’s argument from beginning to end before isolating individual verses."
        }
    }
}
