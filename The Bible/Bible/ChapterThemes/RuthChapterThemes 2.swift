import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum RuthChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "figure.walk", accentSymbol: "heart.fill", colors: [.pink, .orange, .brown]), // Ruth stays with Naomi and returns to Bethlehem
        2: .init(primarySymbol: "leaf.fill", accentSymbol: "basket.fill", colors: [.yellow, .green, .orange]), // Ruth gleans in Boaz's field
        3: .init(primarySymbol: "moon.stars.fill", accentSymbol: "heart.fill", colors: [.indigo, .purple, .orange]), // Ruth asks Boaz for redemption at the threshing floor
        4: .init(primarySymbol: "seal.fill", accentSymbol: "figure.child", colors: [.pink, .orange, .yellow]) // Boaz redeems and Obed is born
    ]
}
