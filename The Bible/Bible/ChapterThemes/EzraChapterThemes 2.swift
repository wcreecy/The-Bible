import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum EzraChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.uturn.backward", colors: [.purple, .blue, .yellow]), // Cyrus proclaims the return and restores the temple vessels
        2: .init(primarySymbol: "list.number", accentSymbol: "person.3.fill", colors: [.blue, .teal, .brown]), // The families returning from exile
        3: .init(primarySymbol: "building.columns.fill", accentSymbol: "music.note", colors: [.brown, .yellow, .blue]), // The temple foundation laid with praise and tears
        4: .init(primarySymbol: "envelope.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .red, .brown]), // Opposition and royal letters halt rebuilding
        5: .init(primarySymbol: "hammer.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .teal, .orange]), // Prophets encourage renewed building amid official questions
        6: .init(primarySymbol: "building.columns.fill", accentSymbol: "checkmark.seal.fill", colors: [.green, .blue, .yellow]), // Darius confirms the decree and the temple is completed
        7: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .yellow]), // Ezra prepares to seek, obey, and teach the law
        8: .init(primarySymbol: "figure.walk", accentSymbol: "gift.fill", colors: [.brown, .orange, .blue]), // Prayer for safe travel with the temple treasures
        9: .init(primarySymbol: "hand.raised.fill", accentSymbol: "drop.fill", colors: [.blue, .gray, .purple]), // Ezra confesses the people's unfaithfulness
        10: .init(primarySymbol: "person.3.fill", accentSymbol: "scalemass.fill", colors: [.gray, .blue, .brown]) // The assembly investigates and responds to intermarriage
    ]
}
