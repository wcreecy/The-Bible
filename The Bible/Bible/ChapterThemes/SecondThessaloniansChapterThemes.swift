import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondThessaloniansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "cloud.fill", accentSymbol: "scalemass.fill", colors: [.blue, .purple, .yellow]), // Justice and rest at Christ's appearing
        2: .init(primarySymbol: "eye.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .purple]), // Stand firm without alarm over claims about the day
        3: .init(primarySymbol: "hammer.fill", accentSymbol: "heart.fill", colors: [.brown, .blue, .green]) // Work faithfully and do not grow weary in doing good
    ]
}
