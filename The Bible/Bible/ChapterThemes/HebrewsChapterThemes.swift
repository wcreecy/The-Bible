import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum HebrewsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "crown.fill", colors: [.yellow, .blue, .purple]), // God speaks through the Son, the radiance of his glory
        2: .init(primarySymbol: "person.fill", accentSymbol: "heart.fill", colors: [.blue, .pink, .orange]), // Jesus shares humanity and helps those who are tempted
        3: .init(primarySymbol: "house.fill", accentSymbol: "ear.fill", colors: [.brown, .blue, .purple]), // Jesus greater than Moses and the warning not to harden hearts
        4: .init(primarySymbol: "crown.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .yellow]), // Promised rest and bold approach to the throne of grace
        5: .init(primarySymbol: "person.fill", accentSymbol: "seal.fill", colors: [.blue, .purple, .yellow]), // Christ appointed high priest in the order of Melchizedek
        6: .init(primarySymbol: "sailboat.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .brown]), // Hope as a sure anchor through God's promise
        7: .init(primarySymbol: "crown.fill", accentSymbol: "hourglass", colors: [.purple, .blue, .yellow]), // Jesus' everlasting priesthood and intercession
        8: .init(primarySymbol: "heart.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .purple, .yellow]), // A better covenant written on hearts
        9: .init(primarySymbol: "tent.fill", accentSymbol: "drop.fill", colors: [.brown, .blue, .purple]), // Christ's once-for-all offering surpasses tabernacle sacrifices
        10: .init(primarySymbol: "cross.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .purple, .gray]), // The one sufficient offering and the call to hold fast
        11: .init(primarySymbol: "person.3.fill", accentSymbol: "star.fill", colors: [.brown, .blue, .yellow]), // Witnesses who lived by faith
        12: .init(primarySymbol: "figure.run", accentSymbol: "cloud.fill", colors: [.blue, .teal, .orange]), // Run with endurance while looking to Jesus
        13: .init(primarySymbol: "house.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .brown]) // Love, hospitality, contentment, and faithful conduct
    ]
}
