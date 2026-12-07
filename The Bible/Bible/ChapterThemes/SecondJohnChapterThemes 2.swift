import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondJohnChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "envelope.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .teal]) // Walk in truth and love while refusing deceivers
    ]
}
