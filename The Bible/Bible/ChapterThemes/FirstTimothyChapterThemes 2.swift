import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstTimothyChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "exclamationmark", colors: [.blue, .purple, .gray]), // Sound teaching and mercy for sinners
        2: .init(primarySymbol: "hand.raised.fill", accentSymbol: "globe.americas.fill", colors: [.blue, .teal, .yellow]), // Prayer for everyone and one mediator
        3: .init(primarySymbol: "house.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .teal]), // Qualifications for overseers and deacons in God's household
        4: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "person.fill", colors: [.blue, .green, .yellow]), // Be an example and devote yourself to Scripture
        5: .init(primarySymbol: "person.3.fill", accentSymbol: "gift.fill", colors: [.pink, .blue, .orange]), // Care for widows and families and honor faithful elders
        6: .init(primarySymbol: "shield.fill", accentSymbol: "heart.fill", colors: [.blue, .purple, .orange]) // Contentment and the good fight of faith
    ]
}
