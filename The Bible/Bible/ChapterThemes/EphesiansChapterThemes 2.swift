import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum EphesiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "gift.fill", accentSymbol: "sun.max.fill", colors: [.blue, .purple, .yellow]), // Spiritual blessings and prayer to know God's power
        2: .init(primarySymbol: "gift.fill", accentSymbol: "link", colors: [.blue, .green, .orange]), // Saved by grace and made one in Christ
        3: .init(primarySymbol: "heart.fill", accentSymbol: "person.3.fill", colors: [.pink, .blue, .purple]), // Gentiles as fellow heirs and Christ's immeasurable love
        4: .init(primarySymbol: "tshirt.fill", accentSymbol: "person.3.fill", colors: [.blue, .teal, .green]), // Unity of the body and putting on the new self
        5: .init(primarySymbol: "sun.max.fill", accentSymbol: "heart.fill", colors: [.yellow, .pink, .blue]), // Walking in love and light and faithfulness in marriage
        6: .init(primarySymbol: "shield.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .indigo, .gray]) // Household responsibilities and the whole armor of God
    ]
}
