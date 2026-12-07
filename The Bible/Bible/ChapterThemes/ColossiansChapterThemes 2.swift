import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ColossiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "crown.fill", accentSymbol: "globe.americas.fill", colors: [.purple, .blue, .yellow]), // Christ supreme over all creation
        2: .init(primarySymbol: "link", accentSymbol: "xmark", colors: [.blue, .teal, .purple]), // Fullness in Christ rather than human rules
        3: .init(primarySymbol: "tshirt.fill", accentSymbol: "heart.fill", colors: [.green, .blue, .pink]), // Put on compassion, forgiveness, and love
        4: .init(primarySymbol: "bubble.left.fill", accentSymbol: "envelope.fill", colors: [.blue, .teal, .orange]) // Prayer, wise speech, and greetings from fellow workers
    ]
}
