import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ProverbsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "lightbulb.fill", accentSymbol: "speaker.wave.2.fill", colors: [.yellow, .orange, .blue]), // Wisdom calls publicly and warns against sinners
        2: .init(primarySymbol: "diamond.fill", accentSymbol: "magnifyingglass", colors: [.blue, .teal, .yellow]), // Seek wisdom as hidden treasure
        3: .init(primarySymbol: "heart.fill", accentSymbol: "figure.walk", colors: [.orange, .blue, .green]), // Trust the LORD to direct your paths
        4: .init(primarySymbol: "heart.fill", accentSymbol: "shield.fill", colors: [.red, .orange, .blue]), // Guard your heart and keep the wise path
        5: .init(primarySymbol: "person.2.fill", accentSymbol: "heart.fill", colors: [.pink, .purple, .blue]), // Faithfulness in marriage
        6: .init(primarySymbol: "ant.fill", accentSymbol: "clock.fill", colors: [.green, .orange, .brown]), // Learn diligence from the ant
        7: .init(primarySymbol: "figure.walk", accentSymbol: "exclamationmark", colors: [.purple, .red, .gray]), // The young man led into danger by seduction
        8: .init(primarySymbol: "globe.americas.fill", accentSymbol: "lightbulb.fill", colors: [.blue, .green, .yellow]), // Wisdom present at creation
        9: .init(primarySymbol: "house.fill", accentSymbol: "arrow.triangle.branch", colors: [.green, .purple, .orange]), // The competing invitations of Wisdom and Folly
        10: .init(primarySymbol: "bubble.left.fill", accentSymbol: "scalemass.fill", colors: [.blue, .teal, .orange]), // Wise and foolish words, work, and conduct
        11: .init(primarySymbol: "scalemass.fill", accentSymbol: "gift.fill", colors: [.green, .blue, .yellow]), // Honesty, humility, and generosity
        12: .init(primarySymbol: "bubble.left.fill", accentSymbol: "checkmark", colors: [.blue, .green, .teal]), // Honest speech and accepting correction
        13: .init(primarySymbol: "ear.fill", accentSymbol: "person.2.fill", colors: [.blue, .purple, .orange]), // Listen to correction and keep wise company
        14: .init(primarySymbol: "figure.walk", accentSymbol: "arrow.triangle.branch", colors: [.green, .blue, .brown]), // The road that seems right and the fear of the LORD
        15: .init(primarySymbol: "bubble.left.fill", accentSymbol: "heart.fill", colors: [.pink, .orange, .blue]), // A gentle answer turns away wrath
        16: .init(primarySymbol: "figure.walk", accentSymbol: "map.fill", colors: [.blue, .teal, .brown]), // People plan but the LORD directs their steps
        17: .init(primarySymbol: "house.fill", accentSymbol: "heart.fill", colors: [.orange, .pink, .brown]), // Peace at home and faithful friendship
        18: .init(primarySymbol: "ear.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .purple, .teal]), // Listen before speaking and use words wisely
        19: .init(primarySymbol: "heart.fill", accentSymbol: "checkmark.seal.fill", colors: [.green, .blue, .orange]), // Integrity, compassion, and the LORD's purpose
        20: .init(primarySymbol: "lightbulb.fill", accentSymbol: "eye.fill", colors: [.yellow, .blue, .purple]), // The human spirit as the LORD's lamp
        21: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.purple, .blue, .yellow]), // The king's heart and the priority of justice
        22: .init(primarySymbol: "figure.child", accentSymbol: "star.fill", colors: [.orange, .green, .blue]), // A good name, training children, and care for the poor
        23: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .orange, .gray]), // Warnings against greed and drunkenness
        24: .init(primarySymbol: "leaf.fill", accentSymbol: "hammer.fill", colors: [.green, .brown, .orange]), // The neglected field teaches diligence
        25: .init(primarySymbol: "crown.fill", accentSymbol: "heart.fill", colors: [.purple, .orange, .blue]), // Humility, wise speech, and kindness to enemies
        26: .init(primarySymbol: "bubble.left.and.bubble.right.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .orange]), // Folly, laziness, gossip, and meddling
        27: .init(primarySymbol: "person.2.fill", accentSymbol: "hammer.fill", colors: [.blue, .teal, .gray]), // Friends sharpen one another like iron
        28: .init(primarySymbol: "pawprint.fill", accentSymbol: "shield.fill", colors: [.orange, .brown, .blue]), // The righteous are bold as a lion
        29: .init(primarySymbol: "crown.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .yellow]), // Just rulers, correction, and trust in the LORD
        30: .init(primarySymbol: "ant.fill", accentSymbol: "lightbulb.fill", colors: [.green, .blue, .yellow]), // Agur's prayer and lessons from small creatures
        31: .init(primarySymbol: "person.fill", accentSymbol: "leaf.fill", colors: [.purple, .green, .yellow]) // Lemuel's mother's counsel and the capable woman
    ]
}
