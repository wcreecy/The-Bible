import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum LamentationsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "building.2.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .purple]), // Jerusalem mourns alone like a widow
        2: .init(primarySymbol: "building.columns.fill", accentSymbol: "flame.fill", colors: [.gray, .red, .orange]), // The sanctuary devastated and the city urged to cry out
        3: .init(primarySymbol: "sun.max.fill", accentSymbol: "heart.fill", colors: [.blue, .orange, .yellow]), // Mercies new every morning amid affliction
        4: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .purple, .brown]), // Former splendor contrasted with present ruin
        5: .init(primarySymbol: "hand.raised.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .gray, .teal]) // The community asks God to remember and restore
    ]
}
