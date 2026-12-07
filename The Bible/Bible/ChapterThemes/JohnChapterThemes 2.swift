import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JohnChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "sun.max.fill", colors: [.blue, .yellow, .purple]), // The Word becomes flesh and the first disciples follow
        2: .init(primarySymbol: "drop.fill", accentSymbol: "cup.and.saucer.fill", colors: [.blue, .purple, .orange]), // Water turned to wine at Cana
        3: .init(primarySymbol: "heart.fill", accentSymbol: "globe.americas.fill", colors: [.pink, .blue, .green]), // New birth and God's love for the world
        4: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .pink]), // Living water offered at the Samaritan well
        5: .init(primarySymbol: "water.waves", accentSymbol: "bandage.fill", colors: [.blue, .teal, .gray]), // The man at Bethesda healed on the Sabbath
        6: .init(primarySymbol: "basket.fill", accentSymbol: "sun.max.fill", colors: [.orange, .blue, .yellow]), // Jesus feeds the crowd and teaches that he is the bread of life
        7: .init(primarySymbol: "drop.fill", accentSymbol: "tent.fill", colors: [.blue, .teal, .purple]), // Living water offered at the Feast of Tabernacles
        8: .init(primarySymbol: "sun.max.fill", accentSymbol: "link", colors: [.yellow, .blue, .orange]), // The light of the world and truth that sets free
        9: .init(primarySymbol: "eye.fill", accentSymbol: "sparkles", colors: [.blue, .teal, .yellow]), // The man born blind receives sight
        10: .init(primarySymbol: "door.left.hand.open", accentSymbol: "heart.fill", colors: [.green, .blue, .brown]), // The door of the sheep and the good shepherd
        11: .init(primarySymbol: "mountain.2.fill", accentSymbol: "arrow.up", colors: [.gray, .blue, .yellow]), // Lazarus called out of the tomb
        12: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.green, .orange, .purple]), // Anointing, the triumphal entry, and the grain that dies
        13: .init(primarySymbol: "drop.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .purple]), // Jesus washes his disciples' feet and teaches love
        14: .init(primarySymbol: "figure.walk", accentSymbol: "house.fill", colors: [.blue, .purple, .yellow]), // The way, the Father's house, and the promised Comforter
        15: .init(primarySymbol: "leaf.fill", accentSymbol: "link", colors: [.green, .teal, .blue]), // Remain in the true vine
        16: .init(primarySymbol: "bird.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .yellow]), // The Spirit's guidance and sorrow turned to joy
        17: .init(primarySymbol: "hand.raised.fill", accentSymbol: "person.3.fill", colors: [.blue, .purple, .teal]), // Jesus prays that his followers may be one
        18: .init(primarySymbol: "lock.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .purple]), // Jesus arrested and questioned as Peter denies him
        19: .init(primarySymbol: "cross.fill", accentSymbol: "checkmark", colors: [.gray, .red, .purple]), // The crucifixion and the words It is finished
        20: .init(primarySymbol: "sun.max.fill", accentSymbol: "hand.raised.fill", colors: [.yellow, .blue, .purple]), // The risen Jesus appears to Mary, the disciples, and Thomas
        21: .init(primarySymbol: "fish.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .orange]) // The risen Jesus provides a catch and restores Peter
    ]
}
