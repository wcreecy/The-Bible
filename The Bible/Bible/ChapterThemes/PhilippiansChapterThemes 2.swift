import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum PhilippiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "link", accentSymbol: "speaker.wave.2.fill", colors: [.blue, .purple, .orange]), // Paul's chains advance the gospel
        2: .init(primarySymbol: "cross.fill", accentSymbol: "arrow.down", colors: [.blue, .purple, .gray]), // Christ's humility and self-emptying obedience
        3: .init(primarySymbol: "figure.run", accentSymbol: "flag.fill", colors: [.blue, .orange, .yellow]), // Pressing toward the goal and heavenly citizenship
        4: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .yellow]) // Rejoice, pray, and live with contentment
    ]
}
