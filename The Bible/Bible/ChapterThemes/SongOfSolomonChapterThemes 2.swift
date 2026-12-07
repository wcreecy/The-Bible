import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SongOfSolomonChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "heart.fill", accentSymbol: "bubble.left.and.bubble.right.fill", colors: [.pink, .purple, .orange]), // The lovers exchange desire and praise
        2: .init(primarySymbol: "leaf.fill", accentSymbol: "sun.max.fill", colors: [.green, .pink, .yellow]), // Springtime and the invitation to come away
        3: .init(primarySymbol: "moon.stars.fill", accentSymbol: "magnifyingglass", colors: [.indigo, .purple, .pink]), // The nighttime search and royal wedding procession
        4: .init(primarySymbol: "tree.fill", accentSymbol: "lock.fill", colors: [.green, .teal, .pink]), // The beloved compared to an enclosed garden
        5: .init(primarySymbol: "heart.fill", accentSymbol: "magnifyingglass", colors: [.pink, .purple, .blue]), // Seeking the absent beloved and praising his beauty
        6: .init(primarySymbol: "person.2.fill", accentSymbol: "heart.fill", colors: [.purple, .pink, .green]), // The lovers affirm their belonging to one another
        7: .init(primarySymbol: "leaf.fill", accentSymbol: "heart.fill", colors: [.green, .pink, .orange]), // An invitation to the vineyards
        8: .init(primarySymbol: "heart.fill", accentSymbol: "seal.fill", colors: [.pink, .red, .orange]) // Love as strong as death and set as a seal
    ]
}
