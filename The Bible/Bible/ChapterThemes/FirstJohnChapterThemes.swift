import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstJohnChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "drop.fill", colors: [.yellow, .blue, .teal]), // God is light and forgives confessed sin
        2: .init(primarySymbol: "heart.fill", accentSymbol: "checkmark", colors: [.pink, .blue, .green]), // Obey, love one another, and resist deception
        3: .init(primarySymbol: "figure.child", accentSymbol: "heart.fill", colors: [.pink, .blue, .yellow]), // God's children love in deed and truth
        4: .init(primarySymbol: "heart.fill", accentSymbol: "shield.fill", colors: [.pink, .purple, .blue]), // God is love and perfect love casts out fear
        5: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .teal, .yellow]) // Assurance of eternal life through faith in the Son
    ]
}
