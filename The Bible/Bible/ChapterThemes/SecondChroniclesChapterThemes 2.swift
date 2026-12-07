import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondChroniclesChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "crown.fill", accentSymbol: "lightbulb.fill", colors: [.yellow, .orange, .blue]), // Solomon asks for wisdom
        2: .init(primarySymbol: "tree.fill", accentSymbol: "hammer.fill", colors: [.green, .brown, .orange]), // Cedar, craftsmen, and labor prepared for the temple
        3: .init(primarySymbol: "building.columns.fill", accentSymbol: "mountain.2.fill", colors: [.brown, .yellow, .orange]), // The temple built on Mount Moriah
        4: .init(primarySymbol: "drop.fill", accentSymbol: "lightbulb.fill", colors: [.blue, .yellow, .brown]), // The bronze basin and temple furnishings
        5: .init(primarySymbol: "archivebox.fill", accentSymbol: "cloud.fill", colors: [.blue, .purple, .yellow]), // The ark brought in and glory fills the temple
        6: .init(primarySymbol: "hand.raised.fill", accentSymbol: "building.columns.fill", colors: [.blue, .teal, .yellow]), // Solomon's dedication prayer
        7: .init(primarySymbol: "flame.fill", accentSymbol: "hand.raised.fill", colors: [.orange, .red, .yellow]), // Fire consumes the offerings and God answers prayer
        8: .init(primarySymbol: "building.2.fill", accentSymbol: "calendar", colors: [.brown, .blue, .green]), // Solomon's cities and ordered festival worship
        9: .init(primarySymbol: "crown.fill", accentSymbol: "gift.fill", colors: [.purple, .yellow, .orange]), // The queen of Sheba and Solomon's wealth
        10: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.triangle.branch", colors: [.orange, .purple, .red]), // Rehoboam's harsh answer divides the kingdom
        11: .init(primarySymbol: "shield.fill", accentSymbol: "person.3.fill", colors: [.blue, .teal, .brown]), // Fortified Judah welcomes priests and Levites
        12: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .orange, .purple]), // Rehoboam humbles himself during Shishak's invasion
        13: .init(primarySymbol: "shield.fill", accentSymbol: "speaker.wave.2.fill", colors: [.blue, .orange, .yellow]), // Abijah relies on the LORD against Jeroboam
        14: .init(primarySymbol: "shield.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .orange]), // Asa cries to God and defeats the invading army
        15: .init(primarySymbol: "seal.fill", accentSymbol: "heart.fill", colors: [.green, .blue, .yellow]), // Asa and Judah covenant to seek the LORD
        16: .init(primarySymbol: "link", accentSymbol: "exclamationmark", colors: [.gray, .blue, .purple]), // Asa relies on Syria and rejects Hanani's rebuke
        17: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "person.3.fill", colors: [.blue, .teal, .yellow]), // Jehoshaphat sends teachers of the law
        18: .init(primarySymbol: "shield.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]), // Ahab ignores Micaiah's warning and dies in battle
        19: .init(primarySymbol: "scalemass.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .gray]), // Jehoshaphat appoints faithful judges
        20: .init(primarySymbol: "music.note", accentSymbol: "shield.fill", colors: [.yellow, .blue, .teal]), // Praise and prayer before Judah's deliverance
        21: .init(primarySymbol: "envelope.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .brown]), // Elijah's letter warns Jehoram of judgment
        22: .init(primarySymbol: "figure.child", accentSymbol: "house.fill", colors: [.purple, .blue, .gray]), // Joash hidden from Athaliah
        23: .init(primarySymbol: "crown.fill", accentSymbol: "figure.child", colors: [.yellow, .purple, .blue]), // Jehoiada crowns the young Joash
        24: .init(primarySymbol: "building.columns.fill", accentSymbol: "hammer.fill", colors: [.brown, .orange, .gray]), // Joash repairs the temple then abandons faithfulness
        25: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.left.arrow.right", colors: [.gray, .red, .purple]), // Amaziah's victory over Edom followed by defeat
        26: .init(primarySymbol: "smoke.fill", accentSymbol: "exclamationmark", colors: [.purple, .gray, .orange]), // Uzziah's pride and unauthorized incense offering
        27: .init(primarySymbol: "building.2.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .brown]), // Jotham builds and grows strong through faithfulness
        28: .init(primarySymbol: "link", accentSymbol: "arrow.right", colors: [.gray, .blue, .red]), // Ahaz's defeats and the return of Judah's captives
        29: .init(primarySymbol: "building.columns.fill", accentSymbol: "sparkles", colors: [.blue, .teal, .yellow]), // Hezekiah cleanses the temple and restores worship
        30: .init(primarySymbol: "calendar", accentSymbol: "person.3.fill", colors: [.orange, .yellow, .blue]), // Hezekiah invites all Israel to Passover
        31: .init(primarySymbol: "basket.fill", accentSymbol: "gift.fill", colors: [.green, .yellow, .orange]), // Abundant tithes support priests and Levites
        32: .init(primarySymbol: "hand.raised.fill", accentSymbol: "shield.fill", colors: [.blue, .indigo, .yellow]), // Prayer and deliverance from Sennacherib
        33: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.purple, .blue, .green]), // Manasseh humbles himself and is restored
        34: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "magnifyingglass", colors: [.brown, .yellow, .teal]), // Josiah hears the rediscovered book of the law
        35: .init(primarySymbol: "calendar", accentSymbol: "drop.fill", colors: [.orange, .blue, .gray]), // Josiah's Passover and Judah's mourning at his death
        36: .init(primarySymbol: "building.columns.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]) // Temple destruction, exile, and Cyrus's proclamation
    ]
}
