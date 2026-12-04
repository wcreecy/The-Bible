import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum GalatiansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "envelope.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .blue]), // A warning against a different gospel
        2: .init(primarySymbol: "person.2.fill", accentSymbol: "scalemass.fill", colors: [.blue, .teal, .gray]), // Paul confronts Peter and teaches justification by faith
        3: .init(primarySymbol: "person.3.fill", accentSymbol: "star.fill", colors: [.blue, .purple, .yellow]), // Abraham's faith and unity in Christ
        4: .init(primarySymbol: "figure.child", accentSymbol: "key.fill", colors: [.blue, .orange, .yellow]), // No longer slaves but children and heirs
        5: .init(primarySymbol: "leaf.fill", accentSymbol: "heart.fill", colors: [.green, .pink, .yellow]), // Freedom in Christ and the fruit of the Spirit
        6: .init(primarySymbol: "person.2.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .green, .orange]) // Bear one another's burdens and sow to the Spirit
    ]
}
