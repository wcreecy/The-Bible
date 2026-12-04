import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstCorinthiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "cross.fill", accentSymbol: "person.3.fill", colors: [.blue, .purple, .gray]), // The wisdom of the cross against church divisions
        2: .init(primarySymbol: "cross.fill", accentSymbol: "lightbulb.fill", colors: [.yellow, .blue, .purple]), // Christ crucified and wisdom revealed by the Spirit
        3: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.green, .blue, .brown]), // Paul plants, Apollos waters, and God gives growth
        4: .init(primarySymbol: "key.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .teal, .brown]), // Faithful stewards and servants of Christ
        5: .init(primarySymbol: "basket.fill", accentSymbol: "exclamationmark", colors: [.gray, .brown, .orange]), // Church discipline and the warning about leaven
        6: .init(primarySymbol: "scalemass.fill", accentSymbol: "person.fill", colors: [.blue, .purple, .gray]), // Lawsuits among believers and the body as God's temple
        7: .init(primarySymbol: "person.2.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .purple]), // Marriage, singleness, and living faithfully in one's calling
        8: .init(primarySymbol: "fork.knife", accentSymbol: "heart.fill", colors: [.orange, .blue, .teal]), // Love limits freedom for a weaker believer's sake
        9: .init(primarySymbol: "figure.run", accentSymbol: "crown.fill", colors: [.blue, .orange, .yellow]), // Running the race with disciplined self-denial
        10: .init(primarySymbol: "door.left.hand.open", accentSymbol: "shield.fill", colors: [.blue, .gray, .teal]), // Warnings from Israel and a way out of temptation
        11: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "person.3.fill", colors: [.purple, .blue, .orange]), // Order in worship and the Lord's Supper
        12: .init(primarySymbol: "person.3.fill", accentSymbol: "gift.fill", colors: [.blue, .green, .orange]), // Many spiritual gifts within one body
        13: .init(primarySymbol: "heart.fill", accentSymbol: "sparkles", colors: [.pink, .purple, .yellow]), // The surpassing and enduring way of love
        14: .init(primarySymbol: "bubble.left.and.bubble.right.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .purple]), // Prophecy, interpretation, and orderly worship
        15: .init(primarySymbol: "leaf.fill", accentSymbol: "arrow.up", colors: [.green, .blue, .yellow]), // Christ's resurrection and the transformation of the dead
        16: .init(primarySymbol: "gift.fill", accentSymbol: "envelope.fill", colors: [.orange, .blue, .green]) // The collection, travel plans, and closing greetings
    ]
}
