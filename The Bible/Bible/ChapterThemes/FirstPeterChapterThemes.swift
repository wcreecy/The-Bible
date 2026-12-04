import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstPeterChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "gift.fill", colors: [.blue, .yellow, .green]), // Living hope and an imperishable inheritance
        2: .init(primarySymbol: "building.2.fill", accentSymbol: "person.3.fill", colors: [.brown, .blue, .purple]), // Living stones built into a spiritual house
        3: .init(primarySymbol: "bubble.left.fill", accentSymbol: "heart.fill", colors: [.blue, .pink, .teal]), // Unity, blessing, and an answer for the hope within
        4: .init(primarySymbol: "flame.fill", accentSymbol: "gift.fill", colors: [.orange, .blue, .purple]), // Serve with spiritual gifts and endure fiery trials
        5: .init(primarySymbol: "pawprint.fill", accentSymbol: "shield.fill", colors: [.brown, .blue, .teal]) // Shepherd the flock humbly and resist the prowling adversary
    ]
}
