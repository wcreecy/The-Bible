import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JoelChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "ant.fill", accentSymbol: "leaf.fill", colors: [.brown, .orange, .gray]), // The locust devastation and a call to mourn
        2: .init(primarySymbol: "heart.fill", accentSymbol: "drop.fill", colors: [.blue, .green, .orange]), // Wholehearted repentance and the promised outpouring of the Spirit
        3: .init(primarySymbol: "mountain.2.fill", accentSymbol: "scalemass.fill", colors: [.brown, .blue, .purple]) // The nations judged and the LORD dwells in Zion
    ]
}
