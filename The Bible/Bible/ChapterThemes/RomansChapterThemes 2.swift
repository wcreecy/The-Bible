import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum RomansChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "globe.americas.fill", accentSymbol: "speaker.wave.2.fill", colors: [.blue, .orange, .yellow]), // The gospel as God's power for salvation
        2: .init(primarySymbol: "scalemass.fill", accentSymbol: "heart.fill", colors: [.blue, .gray, .purple]), // Impartial judgment and an inwardly changed heart
        3: .init(primarySymbol: "gift.fill", accentSymbol: "cross.fill", colors: [.blue, .purple, .yellow]), // All have sinned and are justified freely by grace
        4: .init(primarySymbol: "person.fill", accentSymbol: "star.fill", colors: [.brown, .blue, .yellow]), // Abraham counted righteous through faith
        5: .init(primarySymbol: "heart.fill", accentSymbol: "cross.fill", colors: [.pink, .blue, .yellow]), // Peace with God through Christ's reconciling death
        6: .init(primarySymbol: "drop.fill", accentSymbol: "arrow.up", colors: [.blue, .teal, .yellow]), // Buried with Christ and raised to new life
        7: .init(primarySymbol: "link", accentSymbol: "exclamationmark", colors: [.gray, .blue, .purple]), // Freedom from the law and the struggle with sin
        8: .init(primarySymbol: "heart.fill", accentSymbol: "shield.fill", colors: [.blue, .purple, .yellow]), // No condemnation and nothing separates us from God's love
        9: .init(primarySymbol: "person.3.fill", accentSymbol: "drop.fill", colors: [.blue, .gray, .purple]), // Paul's grief for Israel and God's mercy
        10: .init(primarySymbol: "ear.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .teal, .orange]), // Faith comes by hearing and confessing Jesus as Lord
        11: .init(primarySymbol: "tree.fill", accentSymbol: "leaf.fill", colors: [.green, .brown, .blue]), // The olive tree and God's faithfulness to Israel
        12: .init(primarySymbol: "gift.fill", accentSymbol: "person.3.fill", colors: [.green, .blue, .orange]), // Living sacrifices, varied gifts, and sincere love
        13: .init(primarySymbol: "crown.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .orange]), // Authorities, neighborly love, and putting on Christ
        14: .init(primarySymbol: "fork.knife", accentSymbol: "hand.raised.fill", colors: [.brown, .blue, .teal]), // Welcome believers without judging over food and days
        15: .init(primarySymbol: "person.2.fill", accentSymbol: "map.fill", colors: [.blue, .green, .orange]), // Bearing with the weak and Paul's travel plans
        16: .init(primarySymbol: "envelope.fill", accentSymbol: "heart.fill", colors: [.blue, .pink, .orange]) // Phoebe commended and fellow workers greeted
    ]
}
