import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum HoseaChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "person.2.fill", accentSymbol: "figure.child", colors: [.purple, .blue, .orange]), // Hosea's marriage and the children's symbolic names
        2: .init(primarySymbol: "heart.fill", accentSymbol: "seal.fill", colors: [.pink, .blue, .yellow]), // God promises renewed betrothal despite Israel's unfaithfulness
        3: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.pink, .purple, .blue]), // Redeeming love and Israel's eventual return
        4: .init(primarySymbol: "scalemass.fill", accentSymbol: "text.book.closed.fill", colors: [.gray, .blue, .purple]), // A case against Israel for lacking knowledge and faithfulness
        5: .init(primarySymbol: "crown.fill", accentSymbol: "bandage.fill", colors: [.gray, .purple, .blue]), // Priests and rulers judged and foreign help cannot heal
        6: .init(primarySymbol: "cloud.fill", accentSymbol: "heart.fill", colors: [.blue, .gray, .pink]), // Fleeting love like morning mist and mercy over sacrifice
        7: .init(primarySymbol: "bird.fill", accentSymbol: "arrow.left.arrow.right", colors: [.blue, .gray, .brown]), // Israel flits between Egypt and Assyria like a senseless dove
        8: .init(primarySymbol: "wind", accentSymbol: "arrow.clockwise", colors: [.gray, .blue, .orange]), // Sowing the wind and reaping the whirlwind
        9: .init(primarySymbol: "calendar", accentSymbol: "arrow.right", colors: [.gray, .brown, .blue]), // Festivals cease as exile approaches
        10: .init(primarySymbol: "leaf.fill", accentSymbol: "scalemass.fill", colors: [.green, .brown, .blue]), // The fruitful vine called to sow righteousness
        11: .init(primarySymbol: "figure.child", accentSymbol: "hand.raised.fill", colors: [.blue, .orange, .pink]), // God recalls teaching Israel to walk and promises return
        12: .init(primarySymbol: "person.fill", accentSymbol: "arrow.uturn.backward", colors: [.brown, .blue, .teal]), // Jacob's story calls Ephraim to return and act justly
        13: .init(primarySymbol: "pawprint.fill", accentSymbol: "exclamationmark", colors: [.brown, .red, .gray]), // Ephraim's idolatry and the warning of judgment
        14: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.green, .teal, .blue]) // Repentance, forgiveness, and renewal like dew-fed growth
    ]
}
