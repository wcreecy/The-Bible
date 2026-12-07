import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum EstherChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "crown.fill", colors: [.purple, .orange, .yellow]), // The royal feast and Vashti's removal
        2: .init(primarySymbol: "crown.fill", accentSymbol: "star.fill", colors: [.purple, .pink, .yellow]), // Esther becomes queen and Mordecai uncovers a plot
        3: .init(primarySymbol: "envelope.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]), // Haman's decree against the Jews
        4: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .pink]), // Esther resolves to act and asks the people to fast
        5: .init(primarySymbol: "fork.knife", accentSymbol: "crown.fill", colors: [.purple, .orange, .yellow]), // Esther's first banquet with the king and Haman
        6: .init(primarySymbol: "moon.stars.fill", accentSymbol: "text.book.closed.fill", colors: [.indigo, .blue, .yellow]), // The sleepless king reads of Mordecai's service
        7: .init(primarySymbol: "bubble.left.fill", accentSymbol: "scalemass.fill", colors: [.purple, .red, .orange]), // Esther exposes Haman's plot at the second banquet
        8: .init(primarySymbol: "seal.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .purple]), // The new royal decree permits the Jews to defend themselves
        9: .init(primarySymbol: "gift.fill", accentSymbol: "calendar", colors: [.pink, .orange, .yellow]), // Deliverance celebrated through Purim
        10: .init(primarySymbol: "person.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .teal]) // Mordecai seeks the welfare of his people
    ]
}
