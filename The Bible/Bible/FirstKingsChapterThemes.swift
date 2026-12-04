import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstKingsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "crown.fill", accentSymbol: "drop.fill", colors: [.yellow, .orange, .purple]), // Solomon anointed as David's successor
        2: .init(primarySymbol: "crown.fill", accentSymbol: "text.book.closed.fill", colors: [.purple, .brown, .yellow]), // David's final charge and Solomon's throne secured
        3: .init(primarySymbol: "scalemass.fill", accentSymbol: "figure.child", colors: [.blue, .teal, .yellow]), // Solomon's wisdom in judging between two mothers
        4: .init(primarySymbol: "leaf.fill", accentSymbol: "crown.fill", colors: [.green, .yellow, .orange]), // Peace and prosperity under Solomon
        5: .init(primarySymbol: "tree.fill", accentSymbol: "hammer.fill", colors: [.green, .brown, .orange]), // Cedar and workers prepared for the temple
        6: .init(primarySymbol: "building.columns.fill", accentSymbol: "hammer.fill", colors: [.brown, .yellow, .orange]), // Building the temple
        7: .init(primarySymbol: "building.columns.fill", accentSymbol: "drop.fill", colors: [.brown, .orange, .blue]), // Bronze pillars and the great basin
        8: .init(primarySymbol: "building.columns.fill", accentSymbol: "cloud.fill", colors: [.blue, .yellow, .purple]), // God's glory fills the temple at its dedication
        9: .init(primarySymbol: "crown.fill", accentSymbol: "exclamationmark", colors: [.purple, .orange, .gray]), // God's promise and warning to Solomon
        10: .init(primarySymbol: "crown.fill", accentSymbol: "gift.fill", colors: [.purple, .yellow, .orange]), // The queen of Sheba visits Solomon
        11: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.triangle.branch", colors: [.purple, .red, .gray]), // Solomon turns away and the kingdom will be divided
        12: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.left.arrow.right", colors: [.orange, .purple, .red]), // Rehoboam and Jeroboam divide the kingdom
        13: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.red, .gray, .brown]), // The man of God's warning and disobedience
        14: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .orange, .red]), // Judgment on Jeroboam and invasion under Rehoboam
        15: .init(primarySymbol: "crown.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .yellow]), // Asa's reforms among the reigns of Judah and Israel
        16: .init(primarySymbol: "crown.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]), // Violent successions and Ahab's worship of Baal
        17: .init(primarySymbol: "bird.fill", accentSymbol: "basket.fill", colors: [.blue, .brown, .orange]), // Elijah fed by ravens and the widow at Zarephath
        18: .init(primarySymbol: "flame.fill", accentSymbol: "cloud.rain.fill", colors: [.orange, .blue, .yellow]), // Fire on Mount Carmel and the return of rain
        19: .init(primarySymbol: "ear.fill", accentSymbol: "mountain.2.fill", colors: [.blue, .teal, .brown]), // God speaks to Elijah in a still small voice
        20: .init(primarySymbol: "shield.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .gray, .orange]), // Victories over Syria and Ahab's forbidden treaty
        21: .init(primarySymbol: "leaf.fill", accentSymbol: "scalemass.fill", colors: [.green, .red, .gray]), // Naboth's vineyard stolen and judgment announced
        22: .init(primarySymbol: "shield.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]) // Micaiah warns Ahab before his fatal battle
    ]
}
