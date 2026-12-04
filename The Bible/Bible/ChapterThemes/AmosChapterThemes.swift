import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum AmosChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "map.fill", accentSymbol: "flame.fill", colors: [.gray, .orange, .red]), // Judgment announced against Israel's neighboring nations
        2: .init(primarySymbol: "scalemass.fill", accentSymbol: "person.3.fill", colors: [.gray, .blue, .red]), // Judgment for exploiting the righteous and needy
        3: .init(primarySymbol: "pawprint.fill", accentSymbol: "bubble.left.fill", colors: [.brown, .gray, .blue]), // The lion roars and the prophet must speak
        4: .init(primarySymbol: "ear.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .orange]), // Repeated hardships fail to bring Israel back
        5: .init(primarySymbol: "water.waves", accentSymbol: "scalemass.fill", colors: [.blue, .teal, .gray]), // Let justice roll down like waters
        6: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "arrow.right", colors: [.purple, .gray, .brown]), // Complacent luxury ends in captivity
        7: .init(primarySymbol: "ruler.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .blue, .gray]), // Visions of judgment and the plumb line
        8: .init(primarySymbol: "basket.fill", accentSymbol: "ear.fill", colors: [.orange, .brown, .gray]), // Summer fruit signals the end and a famine of hearing the word
        9: .init(primarySymbol: "tent.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .brown]) // David's fallen tent restored after judgment
    ]
}
