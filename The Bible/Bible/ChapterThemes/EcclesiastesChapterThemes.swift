import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum EcclesiastesChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "arrow.clockwise", colors: [.yellow, .orange, .gray]), // Generations and nature's recurring cycles
        2: .init(primarySymbol: "gift.fill", accentSymbol: "hourglass", colors: [.orange, .brown, .gray]), // Pleasure, wealth, and work prove fleeting
        3: .init(primarySymbol: "clock.fill", accentSymbol: "leaf.fill", colors: [.green, .orange, .blue]), // A time for everything
        4: .init(primarySymbol: "person.2.fill", accentSymbol: "link", colors: [.blue, .teal, .orange]), // Two are better than one and a threefold cord endures
        5: .init(primarySymbol: "ear.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .gray]), // Reverence in worship and keeping vows
        6: .init(primarySymbol: "basket.fill", accentSymbol: "questionmark", colors: [.brown, .gray, .orange]), // Wealth without enjoyment leaves life unsatisfied
        7: .init(primarySymbol: "lightbulb.fill", accentSymbol: "hourglass", colors: [.yellow, .gray, .blue]), // Wisdom, mourning, and the limits of understanding
        8: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.purple, .gray, .blue]), // Authority and delayed justice
        9: .init(primarySymbol: "hammer.fill", accentSymbol: "clock.fill", colors: [.brown, .blue, .orange]), // Work wholeheartedly amid mortality and uncertainty
        10: .init(primarySymbol: "lightbulb.fill", accentSymbol: "exclamationmark", colors: [.yellow, .orange, .gray]), // A little folly can spoil much wisdom
        11: .init(primarySymbol: "gift.fill", accentSymbol: "cloud.fill", colors: [.blue, .green, .orange]), // Generosity and action despite uncertainty
        12: .init(primarySymbol: "sun.max.fill", accentSymbol: "text.book.closed.fill", colors: [.yellow, .blue, .brown]) // Remember your Creator and keep his commandments
    ]
}
