import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum RevelationChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "lightbulb.fill", accentSymbol: "star.fill", colors: [.yellow, .blue, .purple]), // The living Christ among seven lampstands
        2: .init(primarySymbol: "envelope.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .orange]), // Messages to Ephesus, Smyrna, Pergamos, and Thyatira
        3: .init(primarySymbol: "door.left.hand.open", accentSymbol: "hand.raised.fill", colors: [.brown, .blue, .yellow]), // Messages to Sardis, Philadelphia, and Laodicea
        4: .init(primarySymbol: "crown.fill", accentSymbol: "person.3.fill", colors: [.purple, .blue, .yellow]), // The heavenly throne surrounded by worshipers
        5: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "seal.fill", colors: [.purple, .yellow, .blue]), // The slain Lamb alone is worthy to open the scroll
        6: .init(primarySymbol: "seal.fill", accentSymbol: "arrow.right", colors: [.gray, .red, .purple]), // Six seals opened and the horsemen ride out
        7: .init(primarySymbol: "person.3.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .yellow]), // The sealed servants and the multitude before the throne
        8: .init(primarySymbol: "speaker.wave.2.fill", accentSymbol: "leaf.fill", colors: [.orange, .gray, .blue]), // The seventh seal and the first four trumpets
        9: .init(primarySymbol: "speaker.wave.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .orange]), // The fifth and sixth trumpets and persistent refusal to repent
        10: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .purple, .orange]), // John eats the little scroll
        11: .init(primarySymbol: "person.2.fill", accentSymbol: "arrow.up", colors: [.gray, .blue, .yellow]), // Two witnesses raised and the seventh trumpet sounded
        12: .init(primarySymbol: "sun.max.fill", accentSymbol: "figure.child", colors: [.yellow, .purple, .red]), // The woman, her child, and the dragon's defeat
        13: .init(primarySymbol: "pawprint.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]), // The sea beast and the beast that enforces its worship
        14: .init(primarySymbol: "mountain.2.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .orange]), // The Lamb on Zion and the earth's harvest
        15: .init(primarySymbol: "music.note", accentSymbol: "water.waves", colors: [.blue, .teal, .yellow]), // Victors sing the song of Moses and the Lamb
        16: .init(primarySymbol: "bowl.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]), // The seven bowls of wrath poured out
        17: .init(primarySymbol: "crown.fill", accentSymbol: "pawprint.fill", colors: [.purple, .red, .gray]), // Babylon the Great portrayed on a scarlet beast
        18: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .brown]), // Babylon falls and merchants mourn
        19: .init(primarySymbol: "crown.fill", accentSymbol: "fork.knife", colors: [.purple, .yellow, .blue]), // The Lamb's wedding feast and Christ's victory
        20: .init(primarySymbol: "scalemass.fill", accentSymbol: "text.book.closed.fill", colors: [.gray, .blue, .purple]), // Satan defeated and the dead judged before the throne
        21: .init(primarySymbol: "building.2.fill", accentSymbol: "sparkles", colors: [.blue, .green, .yellow]), // New creation and the New Jerusalem
        22: .init(primarySymbol: "water.waves", accentSymbol: "tree.fill", colors: [.blue, .teal, .green]) // The river and tree of life and the invitation to come
    ]
}
