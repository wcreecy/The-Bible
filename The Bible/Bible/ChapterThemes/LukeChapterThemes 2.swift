import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum LukeChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "figure.child", accentSymbol: "bubble.left.fill", colors: [.pink, .blue, .yellow]), // Gabriel announces the births of John and Jesus
        2: .init(primarySymbol: "star.fill", accentSymbol: "figure.child", colors: [.indigo, .blue, .yellow]), // Jesus born in Bethlehem and recognized at the temple
        3: .init(primarySymbol: "drop.fill", accentSymbol: "tree.fill", colors: [.blue, .teal, .brown]), // John's preaching, Jesus' baptism, and the genealogy
        4: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "figure.walk", colors: [.brown, .blue, .purple]), // Temptation, the reading at Nazareth, and healing
        5: .init(primarySymbol: "fish.fill", accentSymbol: "arrow.up", colors: [.blue, .teal, .orange]), // The great catch and the calling of disciples
        6: .init(primarySymbol: "person.3.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .orange]), // The twelve chosen and the Sermon on the Plain
        7: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.pink, .blue, .purple]), // The widow's son raised and the woman anoints Jesus' feet
        8: .init(primarySymbol: "leaf.fill", accentSymbol: "sailboat.fill", colors: [.green, .blue, .orange]), // The sower, a calmed storm, and acts of healing
        9: .init(primarySymbol: "mountain.2.fill", accentSymbol: "basket.fill", colors: [.blue, .orange, .yellow]), // Five thousand fed, the transfiguration, and the way to Jerusalem
        10: .init(primarySymbol: "bandage.fill", accentSymbol: "heart.fill", colors: [.orange, .blue, .green]), // The Good Samaritan and Mary's attentive listening
        11: .init(primarySymbol: "hand.raised.fill", accentSymbol: "door.left.hand.open", colors: [.blue, .teal, .yellow]), // Teaching on prayer and asking, seeking, and knocking
        12: .init(primarySymbol: "basket.fill", accentSymbol: "exclamationmark", colors: [.brown, .orange, .gray]), // The rich fool and warnings against greed and worry
        13: .init(primarySymbol: "tree.fill", accentSymbol: "arrow.uturn.backward", colors: [.green, .brown, .blue]), // Repentance, the fruitless fig tree, and Sabbath healing
        14: .init(primarySymbol: "fork.knife", accentSymbol: "arrow.down", colors: [.orange, .blue, .brown]), // Humility at the feast and counting the cost
        15: .init(primarySymbol: "house.fill", accentSymbol: "heart.fill", colors: [.pink, .orange, .blue]), // The lost sheep, lost coin, and returning son
        16: .init(primarySymbol: "scalemass.fill", accentSymbol: "house.fill", colors: [.purple, .gray, .brown]), // The shrewd steward and the rich man and Lazarus
        17: .init(primarySymbol: "hand.raised.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .orange]), // Forgiveness, faith, and the grateful healed Samaritan
        18: .init(primarySymbol: "hand.raised.fill", accentSymbol: "scalemass.fill", colors: [.purple, .blue, .orange]), // The persistent widow and humble prayer
        19: .init(primarySymbol: "tree.fill", accentSymbol: "person.fill", colors: [.green, .brown, .orange]), // Zacchaeus welcomes Jesus before the entry into Jerusalem
        20: .init(primarySymbol: "bubble.left.fill", accentSymbol: "crown.fill", colors: [.purple, .blue, .gray]), // Questions about authority, taxes, and resurrection
        21: .init(primarySymbol: "gift.fill", accentSymbol: "eye.fill", colors: [.orange, .blue, .purple]), // The widow's gift and warnings to watch
        22: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "moon.stars.fill", colors: [.purple, .indigo, .orange]), // The Last Supper, prayer, arrest, and Peter's denial
        23: .init(primarySymbol: "cross.fill", accentSymbol: "heart.fill", colors: [.gray, .red, .purple]), // Jesus crucified and promises paradise to a criminal
        24: .init(primarySymbol: "figure.walk", accentSymbol: "sun.max.fill", colors: [.yellow, .blue, .orange]) // The risen Jesus on the Emmaus road and his ascension
    ]
}
