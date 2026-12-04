import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JudeChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "shield.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .purple, .yellow]) // Contend for the faith and trust God who keeps his people
    ]
}
