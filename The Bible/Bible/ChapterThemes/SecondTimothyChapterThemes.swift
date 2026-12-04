import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondTimothyChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "flame.fill", accentSymbol: "gift.fill", colors: [.orange, .red, .yellow]), // Fan into flame the gift of God
        2: .init(primarySymbol: "shield.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .gray, .brown]), // Endure faithfully and handle the word rightly
        3: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "sparkles", colors: [.blue, .purple, .yellow]), // All Scripture is inspired and equips for good works
        4: .init(primarySymbol: "figure.run", accentSymbol: "checkmark.seal.fill", colors: [.blue, .orange, .yellow]) // Preach the word and finish the race faithfully
    ]
}
