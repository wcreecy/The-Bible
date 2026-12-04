import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondKingsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "flame.fill", accentSymbol: "bubble.left.fill", colors: [.red, .orange, .gray]), // Elijah announces Ahaziah's death and fire falls
        2: .init(primarySymbol: "wind", accentSymbol: "flame.fill", colors: [.orange, .yellow, .blue]), // Elijah taken up in a whirlwind with a chariot of fire
        3: .init(primarySymbol: "water.waves", accentSymbol: "shield.fill", colors: [.blue, .teal, .brown]), // Water in the wilderness and the campaign against Moab
        4: .init(primarySymbol: "drop.fill", accentSymbol: "basket.fill", colors: [.yellow, .teal, .orange]), // Elisha multiplies oil and food and restores a child
        5: .init(primarySymbol: "water.waves", accentSymbol: "sparkles", colors: [.blue, .cyan, .teal]), // Naaman healed by washing in the Jordan
        6: .init(primarySymbol: "hammer.fill", accentSymbol: "water.waves", colors: [.brown, .blue, .teal]), // The floating ax head
        7: .init(primarySymbol: "tent.fill", accentSymbol: "basket.fill", colors: [.green, .yellow, .blue]), // The abandoned Syrian camp brings relief from famine
        8: .init(primarySymbol: "house.fill", accentSymbol: "arrow.uturn.backward", colors: [.brown, .teal, .purple]), // The Shunammite's land restored amid changing reigns
        9: .init(primarySymbol: "crown.fill", accentSymbol: "drop.fill", colors: [.red, .orange, .purple]), // Jehu anointed and judgment falls on Ahab's house
        10: .init(primarySymbol: "flame.fill", accentSymbol: "building.columns.fill", colors: [.red, .gray, .orange]), // Jehu destroys Baal worship but retains the golden calves
        11: .init(primarySymbol: "crown.fill", accentSymbol: "figure.child", colors: [.yellow, .purple, .blue]), // Joash preserved as a child and crowned king
        12: .init(primarySymbol: "building.columns.fill", accentSymbol: "hammer.fill", colors: [.brown, .yellow, .orange]), // Joash repairs the temple
        13: .init(primarySymbol: "arrow.up.right", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .brown]), // Elisha's final sign of victory with the arrows
        14: .init(primarySymbol: "shield.fill", accentSymbol: "crown.fill", colors: [.purple, .gray, .blue]), // Amaziah's defeat and Jeroboam's restored borders
        15: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.clockwise", colors: [.gray, .purple, .red]), // Successive kings and increasing Assyrian pressure
        16: .init(primarySymbol: "flame.fill", accentSymbol: "exclamationmark", colors: [.orange, .red, .gray]), // Ahaz copies the altar in Damascus
        17: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .brown]), // Samaria falls and Israel is exiled
        18: .init(primarySymbol: "shield.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .indigo, .gray]), // Hezekiah trusts God as Assyria threatens
        19: .init(primarySymbol: "hand.raised.fill", accentSymbol: "building.2.fill", colors: [.blue, .teal, .yellow]), // Hezekiah's prayer and Jerusalem's deliverance
        20: .init(primarySymbol: "sun.max.fill", accentSymbol: "arrow.uturn.backward", colors: [.yellow, .orange, .blue]), // Hezekiah healed and the shadow turned back
        21: .init(primarySymbol: "crown.fill", accentSymbol: "exclamationmark", colors: [.red, .purple, .gray]), // Manasseh's idolatry and judgment on Judah
        22: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "magnifyingglass", colors: [.brown, .yellow, .teal]), // The book of the law found during Josiah's repairs
        23: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "checkmark.seal.fill", colors: [.green, .blue, .yellow]), // Josiah renews the covenant and removes idols
        24: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .purple]), // Jehoiachin and Judah's leaders taken to Babylon
        25: .init(primarySymbol: "building.columns.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]) // Jerusalem and the temple destroyed
    ]
}
