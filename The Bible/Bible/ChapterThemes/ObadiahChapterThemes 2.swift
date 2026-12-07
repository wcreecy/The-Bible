import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ObadiahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "mountain.2.fill", accentSymbol: "arrow.down", colors: [.brown, .gray, .red]) // Edom's pride judged and Zion's deliverance promised
    ]
}
