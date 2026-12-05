import SwiftUI

/// The kinds of search the search field understands, each with searches that show it off. The
/// empty search screen suggests these, and Explore's Search page offers them to try, so both
/// teach the same things. `ExploreDetailTests` checks that every example still finds something.
enum BibleSearchKind: CaseIterable, Hashable {
    case reference, words, topic, originalWord

    var title: LocalizedStringResource {
        switch self {
        case .reference: "Verses and Chapters"
        case .words: "Words"
        case .topic: "Topics and Events"
        case .originalWord: "Hebrew and Greek Words"
        }
    }

    var systemImage: String {
        switch self {
        case .reference: "book.closed"
        case .words: "textformat"
        case .topic: "list.bullet.rectangle"
        case .originalWord: "character.book.closed"
        }
    }

    /// A line under the kind's suggestions on the empty search screen.
    var hint: LocalizedStringResource {
        switch self {
        case .reference: "A book and chapter, with a verse if you like."
        case .words: "Every word, in any order. The start of a word is enough."
        case .topic: "Named stories and teachings, above the verses."
        case .originalWord: "A Strong's number, or the word in Greek, Hebrew, or English letters."
        }
    }

    var examples: [String] {
        switch self {
        case .reference: ["John 3:16", "Psalm 23", "Rom 8:28"]
        case .words: ["love", "living water", "forgiv"]
        case .topic: ["Lord's Prayer", "Sermon on the Mount", "Good Samaritan"]
        case .originalWord: ["G3056", "H430", "agape"]
        }
    }
}
