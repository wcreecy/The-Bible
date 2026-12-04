import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum DanielChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "leaf.fill", accentSymbol: "basket.fill", colors: [.green, .orange, .blue]), // Daniel and his companions decline the royal food
        2: .init(primarySymbol: "mountain.2.fill", accentSymbol: "crown.fill", colors: [.brown, .purple, .yellow]), // A stone shatters the statue and becomes a mountain
        3: .init(primarySymbol: "flame.fill", accentSymbol: "person.3.fill", colors: [.orange, .red, .yellow]), // Three companions delivered from the fiery furnace
        4: .init(primarySymbol: "tree.fill", accentSymbol: "arrow.down", colors: [.green, .brown, .gray]), // Nebuchadnezzar humbled like a felled tree
        5: .init(primarySymbol: "hand.raised.fill", accentSymbol: "text.book.closed.fill", colors: [.purple, .orange, .gray]), // The writing on the wall at Belshazzar's feast
        6: .init(primarySymbol: "pawprint.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .blue, .yellow]), // Daniel delivered from the lions' den
        7: .init(primarySymbol: "pawprint.fill", accentSymbol: "crown.fill", colors: [.purple, .blue, .gray]), // Four beasts and the everlasting kingdom of the Son of man
        8: .init(primarySymbol: "pawprint.fill", accentSymbol: "arrow.triangle.branch", colors: [.brown, .purple, .gray]), // The ram, goat, and little horn
        9: .init(primarySymbol: "calendar", accentSymbol: "hand.raised.fill", colors: [.blue, .purple, .yellow]), // Daniel's confession and the seventy weeks
        10: .init(primarySymbol: "person.fill", accentSymbol: "sparkles", colors: [.blue, .indigo, .yellow]), // A radiant vision and a messenger who strengthens Daniel
        11: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.up.arrow.down", colors: [.purple, .red, .gray]), // Conflicts of the kings of north and south
        12: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "seal.fill", colors: [.blue, .purple, .yellow]) // Deliverance, awakening, and the sealed words
    ]
}
