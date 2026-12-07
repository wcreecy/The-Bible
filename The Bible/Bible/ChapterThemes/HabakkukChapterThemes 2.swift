import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum HabakkukChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "scalemass.fill", accentSymbol: "questionmark", colors: [.gray, .blue, .purple]), // Questions about injustice and God's use of Babylon
        2: .init(primarySymbol: "eye.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .purple, .yellow]), // Waiting for the answer and living by faith
        3: .init(primarySymbol: "leaf.fill", accentSymbol: "music.note", colors: [.green, .blue, .yellow]) // Rejoicing in the LORD even when crops and flocks fail
    ]
}
