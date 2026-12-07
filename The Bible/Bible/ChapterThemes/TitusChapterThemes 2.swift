import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum TitusChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "person.3.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .teal, .purple]), // Appoint faithful elders and resist deceivers
        2: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "person.3.fill", colors: [.blue, .green, .orange]), // Sound teaching and grace that trains for godly living
        3: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .pink]) // Salvation through mercy and readiness for good works
    ]
}
