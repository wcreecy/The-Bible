import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JobChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "house.fill", accentSymbol: "exclamationmark", colors: [.brown, .gray, .red]), // Job loses his possessions and children
        2: .init(primarySymbol: "hand.raised.fill", accentSymbol: "person.3.fill", colors: [.gray, .blue, .purple]), // Job afflicted with sores and comforted in silence
        3: .init(primarySymbol: "sun.max.fill", accentSymbol: "xmark", colors: [.gray, .indigo, .blue]), // Job laments the day of his birth
        4: .init(primarySymbol: "bubble.left.fill", accentSymbol: "moon.stars.fill", colors: [.indigo, .purple, .gray]), // Eliphaz's first speech and night vision
        5: .init(primarySymbol: "bubble.left.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .gray]), // Eliphaz urges Job to seek God
        6: .init(primarySymbol: "scalemass.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .brown]), // Job describes anguish heavier than the sand
        7: .init(primarySymbol: "hourglass", accentSymbol: "cloud.fill", colors: [.gray, .blue, .indigo]), // Job laments life's brevity and misery
        8: .init(primarySymbol: "scalemass.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .purple, .gray]), // Bildad argues for God's justice
        9: .init(primarySymbol: "person.2.fill", accentSymbol: "scalemass.fill", colors: [.indigo, .blue, .teal]), // Job longs for someone to stand between him and God
        10: .init(primarySymbol: "hand.raised.fill", accentSymbol: "questionmark", colors: [.purple, .gray, .blue]), // Job asks God why he contends with him
        11: .init(primarySymbol: "bubble.left.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .purple, .blue]), // Zophar calls Job to put away sin
        12: .init(primarySymbol: "globe.americas.fill", accentSymbol: "lightbulb.fill", colors: [.blue, .teal, .yellow]), // Job affirms God's wisdom and power
        13: .init(primarySymbol: "scalemass.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .gray]), // Job asks to present his case to God
        14: .init(primarySymbol: "tree.fill", accentSymbol: "hourglass", colors: [.brown, .green, .gray]), // Job contrasts a tree's renewal with human mortality
        15: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.gray, .orange, .purple]), // Eliphaz accuses Job in his second speech
        16: .init(primarySymbol: "eye.fill", accentSymbol: "cloud.fill", colors: [.blue, .indigo, .gray]), // Job appeals to his witness in heaven
        17: .init(primarySymbol: "hourglass", accentSymbol: "drop.fill", colors: [.gray, .blue, .purple]), // Job grieves his failing hope
        18: .init(primarySymbol: "lightbulb.fill", accentSymbol: "xmark", colors: [.gray, .orange, .brown]), // Bildad describes the wicked person's extinguished light
        19: .init(primarySymbol: "heart.fill", accentSymbol: "sun.max.fill", colors: [.blue, .orange, .yellow]), // Job declares that his redeemer lives
        20: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .orange]), // Zophar describes the brief triumph of the wicked
        21: .init(primarySymbol: "scalemass.fill", accentSymbol: "crown.fill", colors: [.gray, .purple, .yellow]), // Job challenges easy claims about the wicked
        22: .init(primarySymbol: "bubble.left.fill", accentSymbol: "arrow.uturn.backward", colors: [.purple, .gray, .blue]), // Eliphaz accuses Job and urges reconciliation
        23: .init(primarySymbol: "flame.fill", accentSymbol: "diamond.fill", colors: [.orange, .yellow, .brown]), // Job believes he will emerge from testing like gold
        24: .init(primarySymbol: "person.3.fill", accentSymbol: "scalemass.fill", colors: [.gray, .brown, .blue]), // Job questions why the oppressed wait for justice
        25: .init(primarySymbol: "star.fill", accentSymbol: "person.fill", colors: [.indigo, .gray, .blue]), // Bildad contrasts God's majesty with human frailty
        26: .init(primarySymbol: "water.waves", accentSymbol: "globe.americas.fill", colors: [.blue, .teal, .indigo]), // Job describes the fringes of God's power
        27: .init(primarySymbol: "hand.raised.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .teal, .gray]), // Job refuses to abandon his integrity
        28: .init(primarySymbol: "diamond.fill", accentSymbol: "lightbulb.fill", colors: [.brown, .yellow, .blue]), // Mining for treasure and the search for wisdom
        29: .init(primarySymbol: "sun.max.fill", accentSymbol: "arrow.uturn.backward", colors: [.yellow, .brown, .gray]), // Job recalls former honor and care for the poor
        30: .init(primarySymbol: "person.fill", accentSymbol: "drop.fill", colors: [.gray, .indigo, .blue]), // Job describes present humiliation
        31: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .gray]), // Job's final defense of his conduct
        32: .init(primarySymbol: "bubble.left.fill", accentSymbol: "person.fill", colors: [.orange, .purple, .blue]), // Elihu begins to speak
        33: .init(primarySymbol: "moon.stars.fill", accentSymbol: "ear.fill", colors: [.indigo, .blue, .teal]), // Elihu speaks of dreams and divine warnings
        34: .init(primarySymbol: "scalemass.fill", accentSymbol: "checkmark", colors: [.blue, .gray, .purple]), // Elihu defends God's justice
        35: .init(primarySymbol: "cloud.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .indigo, .purple]), // Elihu questions Job's claims about righteousness
        36: .init(primarySymbol: "flame.fill", accentSymbol: "bubble.left.fill", colors: [.orange, .blue, .gray]), // Elihu speaks of correction and God's greatness
        37: .init(primarySymbol: "cloud.bolt.rain.fill", accentSymbol: "snowflake", colors: [.blue, .cyan, .gray]), // Elihu describes thunder, snow, and storms
        38: .init(primarySymbol: "wind", accentSymbol: "globe.americas.fill", colors: [.indigo, .blue, .teal]), // The LORD answers from the whirlwind about creation
        39: .init(primarySymbol: "pawprint.fill", accentSymbol: "bird.fill", colors: [.brown, .orange, .blue]), // The LORD asks Job about wild creatures
        40: .init(primarySymbol: "pawprint.fill", accentSymbol: "leaf.fill", colors: [.green, .brown, .gray]), // The LORD describes Behemoth
        41: .init(primarySymbol: "water.waves", accentSymbol: "flame.fill", colors: [.blue, .orange, .gray]), // The LORD describes Leviathan
        42: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.green, .blue, .yellow]) // Job repents, prays for his friends, and is restored
    ]
}
