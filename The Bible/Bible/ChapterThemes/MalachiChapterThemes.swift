import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum MalachiChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "gift.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .orange]), // Priests rebuked for offering blemished sacrifices
        2: .init(primarySymbol: "person.2.fill", accentSymbol: "seal.fill", colors: [.gray, .blue, .purple]), // Priestly and marital covenant faithlessness rebuked
        3: .init(primarySymbol: "flame.fill", accentSymbol: "basket.fill", colors: [.orange, .yellow, .blue]), // The refiner's fire and the call to bring the full tithe
        4: .init(primarySymbol: "sun.max.fill", accentSymbol: "bandage.fill", colors: [.yellow, .orange, .blue]) // The Sun of righteousness rises with healing
    ]
}
