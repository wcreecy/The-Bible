import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondCorinthiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "heart.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .pink]), // Comforted by God to comfort others
        2: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.blue, .purple, .pink]), // Tearful correction, forgiveness, and the aroma of Christ
        3: .init(primarySymbol: "envelope.fill", accentSymbol: "heart.fill", colors: [.blue, .purple, .yellow]), // A letter written on hearts by the Spirit
        4: .init(primarySymbol: "bowl.fill", accentSymbol: "diamond.fill", colors: [.brown, .blue, .yellow]), // Treasure in clay jars and perseverance in affliction
        5: .init(primarySymbol: "tent.fill", accentSymbol: "house.fill", colors: [.brown, .blue, .green]), // The heavenly dwelling and new creation in Christ
        6: .init(primarySymbol: "link", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .teal]), // Hardships of ministry and the warning against unequal yoking
        7: .init(primarySymbol: "drop.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .teal, .green]), // Godly sorrow leads to repentance
        8: .init(primarySymbol: "gift.fill", accentSymbol: "person.3.fill", colors: [.orange, .green, .blue]), // Macedonian generosity and completing the promised gift
        9: .init(primarySymbol: "gift.fill", accentSymbol: "heart.fill", colors: [.pink, .orange, .yellow]), // God loves a cheerful giver
        10: .init(primarySymbol: "shield.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .gray, .purple]), // Spiritual warfare and Paul's defense of his authority
        11: .init(primarySymbol: "sailboat.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .orange]), // False apostles contrasted with Paul's sufferings
        12: .init(primarySymbol: "leaf.fill", accentSymbol: "bandage.fill", colors: [.blue, .purple, .gray]), // The thorn in the flesh and sufficient grace
        13: .init(primarySymbol: "magnifyingglass", accentSymbol: "heart.fill", colors: [.blue, .teal, .purple]) // Examine yourselves and pursue restoration
    ]
}
