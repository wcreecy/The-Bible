import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum MicahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "building.2.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .purple]), // Judgment and lament over Samaria and Judah
        2: .init(primarySymbol: "house.fill", accentSymbol: "scalemass.fill", colors: [.brown, .gray, .blue]), // Land seized unjustly and a remnant promised
        3: .init(primarySymbol: "crown.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]), // Corrupt leaders and prophets rebuked
        4: .init(primarySymbol: "mountain.2.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .brown]), // Nations learn peace on the LORD's mountain
        5: .init(primarySymbol: "house.fill", accentSymbol: "crown.fill", colors: [.brown, .purple, .yellow]), // A ruler from Bethlehem will shepherd Israel
        6: .init(primarySymbol: "scalemass.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .orange]), // Do justice, love mercy, and walk humbly
        7: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .teal, .yellow]) // Waiting for the God who delights in mercy
    ]
}
