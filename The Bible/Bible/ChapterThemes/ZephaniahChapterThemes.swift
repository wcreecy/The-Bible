import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ZephaniahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "exclamationmark", colors: [.gray, .orange, .red]), // The approaching day of the LORD
        2: .init(primarySymbol: "map.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .brown]), // Seek the LORD in humility before judgment on the nations
        3: .init(primarySymbol: "music.note", accentSymbol: "heart.fill", colors: [.pink, .blue, .yellow]) // God rejoices over the restored remnant with singing
    ]
}
