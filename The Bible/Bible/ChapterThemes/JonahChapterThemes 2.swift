import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JonahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sailboat.fill", accentSymbol: "fish.fill", colors: [.blue, .cyan, .gray]), // Jonah flees, the storm rises, and a great fish swallows him
        2: .init(primarySymbol: "fish.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .purple]), // Jonah prays from inside the fish
        3: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.uturn.backward", colors: [.gray, .blue, .green]), // Nineveh repents and God spares the city
        4: .init(primarySymbol: "leaf.fill", accentSymbol: "heart.fill", colors: [.green, .orange, .blue]) // The plant teaches Jonah about God's compassion
    ]
}
