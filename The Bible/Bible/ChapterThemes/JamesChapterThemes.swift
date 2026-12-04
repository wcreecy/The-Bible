import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JamesChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "ear.fill", accentSymbol: "hammer.fill", colors: [.blue, .green, .orange]), // Endure trials and be doers of the word
        2: .init(primarySymbol: "heart.fill", accentSymbol: "hand.raised.fill", colors: [.pink, .blue, .teal]), // Reject favoritism and put faith into action
        3: .init(primarySymbol: "bubble.left.fill", accentSymbol: "flame.fill", colors: [.orange, .red, .blue]), // The tongue's destructive fire and wisdom from above
        4: .init(primarySymbol: "arrow.down", accentSymbol: "heart.fill", colors: [.blue, .purple, .gray]), // Submit to God and reject prideful quarrels
        5: .init(primarySymbol: "hand.raised.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .orange]) // Patience, prayer for the sick, and confession
    ]
}
