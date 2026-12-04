import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstThessaloniansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "heart.fill", accentSymbol: "hourglass", colors: [.blue, .green, .orange]), // Faith, love, endurance, and waiting for God's Son
        2: .init(primarySymbol: "person.3.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .teal]), // Gentle ministry like a nurse and a father
        3: .init(primarySymbol: "envelope.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .yellow]), // Timothy's good report and prayer for increasing love
        4: .init(primarySymbol: "cloud.fill", accentSymbol: "arrow.up", colors: [.blue, .purple, .yellow]), // Holy living and comfort at the Lord's return
        5: .init(primarySymbol: "eye.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .orange]) // Stay alert, rejoice, pray, and give thanks
    ]
}
