import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum MarkChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "drop.fill", accentSymbol: "fish.fill", colors: [.blue, .teal, .orange]), // Baptism, the first disciples, and Jesus' early ministry
        2: .init(primarySymbol: "house.fill", accentSymbol: "arrow.down", colors: [.brown, .blue, .teal]), // The paralyzed man lowered through the roof
        3: .init(primarySymbol: "hand.raised.fill", accentSymbol: "person.3.fill", colors: [.blue, .purple, .teal]), // A hand healed and the twelve chosen
        4: .init(primarySymbol: "sailboat.fill", accentSymbol: "leaf.fill", colors: [.blue, .green, .orange]), // Seed parables and the storm calmed
        5: .init(primarySymbol: "tshirt.fill", accentSymbol: "figure.child", colors: [.pink, .blue, .purple]), // The woman's healing and Jairus's daughter raised
        6: .init(primarySymbol: "basket.fill", accentSymbol: "water.waves", colors: [.blue, .orange, .yellow]), // The twelve sent, John killed, and five thousand fed
        7: .init(primarySymbol: "ear.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .pink]), // Inner purity and the deaf man's healing
        8: .init(primarySymbol: "basket.fill", accentSymbol: "cross.fill", colors: [.orange, .blue, .purple]), // Four thousand fed and Peter's confession
        9: .init(primarySymbol: "mountain.2.fill", accentSymbol: "sparkles", colors: [.blue, .purple, .yellow]), // The transfiguration and teaching on humble service
        10: .init(primarySymbol: "eye.fill", accentSymbol: "figure.child", colors: [.blue, .orange, .pink]), // Children blessed and Bartimaeus given sight
        11: .init(primarySymbol: "leaf.fill", accentSymbol: "building.columns.fill", colors: [.green, .brown, .purple]), // The entry into Jerusalem and the temple cleared
        12: .init(primarySymbol: "gift.fill", accentSymbol: "heart.fill", colors: [.orange, .blue, .yellow]), // Questions answered and the widow's offering praised
        13: .init(primarySymbol: "eye.fill", accentSymbol: "clock.fill", colors: [.indigo, .blue, .orange]), // Coming troubles and the call to watch
        14: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "moon.stars.fill", colors: [.purple, .indigo, .orange]), // The Last Supper, Gethsemane, arrest, and denial
        15: .init(primarySymbol: "cross.fill", accentSymbol: "drop.fill", colors: [.gray, .red, .purple]), // Jesus crucified, dies, and is buried
        16: .init(primarySymbol: "sun.max.fill", accentSymbol: "arrow.right", colors: [.yellow, .blue, .green]) // The empty tomb and the commission to preach
    ]
}
