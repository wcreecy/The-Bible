import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum MatthewChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "tree.fill", accentSymbol: "figure.child", colors: [.brown, .blue, .yellow]), // Jesus' genealogy and the promise to Joseph
        2: .init(primarySymbol: "star.fill", accentSymbol: "gift.fill", colors: [.indigo, .purple, .yellow]), // Wise men worship the child and the family flees Herod
        3: .init(primarySymbol: "drop.fill", accentSymbol: "bird.fill", colors: [.blue, .cyan, .yellow]), // Jesus baptized and the Spirit descends like a dove
        4: .init(primarySymbol: "fish.fill", accentSymbol: "figure.walk", colors: [.brown, .blue, .teal]), // Temptation resisted and fishermen called to follow
        5: .init(primarySymbol: "mountain.2.fill", accentSymbol: "sun.max.fill", colors: [.yellow, .blue, .green]), // Beatitudes, salt and light, and love of enemies
        6: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .yellow]), // Secret devotion, the Lord's Prayer, and trust over worry
        7: .init(primarySymbol: "house.fill", accentSymbol: "mountain.2.fill", colors: [.brown, .blue, .teal]), // The wise builder's house stands on the rock
        8: .init(primarySymbol: "sailboat.fill", accentSymbol: "water.waves", colors: [.blue, .cyan, .gray]), // Healing and the storm calmed
        9: .init(primarySymbol: "bandage.fill", accentSymbol: "leaf.fill", colors: [.blue, .green, .orange]), // Healing and the plentiful harvest
        10: .init(primarySymbol: "person.3.fill", accentSymbol: "arrow.right", colors: [.blue, .teal, .orange]), // The twelve sent to preach and heal
        11: .init(primarySymbol: "heart.fill", accentSymbol: "moon.fill", colors: [.blue, .purple, .teal]), // Come to me and find rest
        12: .init(primarySymbol: "hand.raised.fill", accentSymbol: "calendar", colors: [.blue, .teal, .purple]), // The withered hand healed and the meaning of Sabbath
        13: .init(primarySymbol: "leaf.fill", accentSymbol: "diamond.fill", colors: [.green, .brown, .yellow]), // Parables of seed, the kingdom, and hidden treasure
        14: .init(primarySymbol: "basket.fill", accentSymbol: "fish.fill", colors: [.blue, .orange, .yellow]), // Five thousand fed and Jesus walks on the sea
        15: .init(primarySymbol: "heart.fill", accentSymbol: "basket.fill", colors: [.pink, .green, .orange]), // Inner purity, the Canaanite woman's faith, and four thousand fed
        16: .init(primarySymbol: "key.fill", accentSymbol: "cross.fill", colors: [.purple, .blue, .gray]), // Peter confesses the Christ and Jesus foretells the cross
        17: .init(primarySymbol: "mountain.2.fill", accentSymbol: "sparkles", colors: [.blue, .purple, .yellow]), // The transfiguration and mustard-seed faith
        18: .init(primarySymbol: "figure.child", accentSymbol: "heart.fill", colors: [.pink, .blue, .yellow]), // Humility, the lost sheep, and repeated forgiveness
        19: .init(primarySymbol: "figure.child", accentSymbol: "hand.raised.fill", colors: [.blue, .pink, .orange]), // Children welcomed and the rich young man challenged
        20: .init(primarySymbol: "leaf.fill", accentSymbol: "clock.fill", colors: [.green, .orange, .brown]), // Workers in the vineyard and greatness through service
        21: .init(primarySymbol: "crown.fill", accentSymbol: "leaf.fill", colors: [.green, .purple, .yellow]), // Jesus enters Jerusalem and clears the temple
        22: .init(primarySymbol: "heart.fill", accentSymbol: "person.2.fill", colors: [.pink, .blue, .orange]), // The wedding feast and love of God and neighbor
        23: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // Woes against hypocrisy and lament over Jerusalem
        24: .init(primarySymbol: "eye.fill", accentSymbol: "clock.fill", colors: [.indigo, .blue, .orange]), // The temple's fall and the call to watch
        25: .init(primarySymbol: "lightbulb.fill", accentSymbol: "scalemass.fill", colors: [.yellow, .blue, .purple]), // Prepared lamps, entrusted talents, and final judgment
        26: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "moon.stars.fill", colors: [.purple, .indigo, .orange]), // The Last Supper, Gethsemane, betrayal, and arrest
        27: .init(primarySymbol: "cross.fill", accentSymbol: "drop.fill", colors: [.gray, .red, .purple]), // Jesus condemned, crucified, and buried
        28: .init(primarySymbol: "sun.max.fill", accentSymbol: "globe.americas.fill", colors: [.yellow, .blue, .green]) // The resurrection and the Great Commission
    ]
}
