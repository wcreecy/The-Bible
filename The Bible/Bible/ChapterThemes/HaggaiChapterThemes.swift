import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum HaggaiChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "hammer.fill", accentSymbol: "building.columns.fill", colors: [.brown, .orange, .blue]), // The people begin rebuilding the LORD's house
        2: .init(primarySymbol: "building.columns.fill", accentSymbol: "seal.fill", colors: [.blue, .purple, .yellow]) // Greater temple glory promised and Zerubbabel chosen as a signet
    ]
}
