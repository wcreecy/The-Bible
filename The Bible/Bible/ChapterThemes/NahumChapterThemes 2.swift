import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum NahumChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "shield.fill", accentSymbol: "link", colors: [.blue, .gray, .orange]), // The LORD is a refuge who breaks Assyria's yoke
        2: .init(primarySymbol: "building.2.fill", accentSymbol: "shield.fill", colors: [.gray, .red, .orange]), // Nineveh's defenses breached and treasures seized
        3: .init(primarySymbol: "building.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .brown]) // Nineveh condemned as a city of bloodshed
    ]
}
