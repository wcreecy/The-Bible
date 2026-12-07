import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondPeterChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "leaf.fill", accentSymbol: "star.fill", colors: [.green, .blue, .yellow]), // Grow in virtue and heed the prophetic light
        2: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // False teachers and lessons from past judgment
        3: .init(primarySymbol: "clock.fill", accentSymbol: "globe.americas.fill", colors: [.blue, .green, .yellow]) // Patient hope for the coming day and new creation
    ]
}
