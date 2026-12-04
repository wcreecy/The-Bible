import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ExodusChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "person.3.fill", accentSymbol: "lock.fill", colors: [.brown, .gray, .orange]), // Israel enslaved in Egypt
        2: .init(primarySymbol: "basket.fill", accentSymbol: "water.waves", colors: [.blue, .cyan, .green]), // Moses rescued from the Nile
        3: .init(primarySymbol: "tree.fill", accentSymbol: "flame.fill", colors: [.orange, .red, .yellow]), // The burning bush
        4: .init(primarySymbol: "hand.raised.fill", accentSymbol: "sparkles", colors: [.purple, .blue, .teal]), // Signs given to Moses
        5: .init(primarySymbol: "hammer.fill", accentSymbol: "building.2.fill", colors: [.brown, .red, .gray]), // Bricks without straw
        6: .init(primarySymbol: "link", accentSymbol: "heart.fill", colors: [.blue, .teal, .orange]), // God promises deliverance
        7: .init(primarySymbol: "water.waves", accentSymbol: "drop.fill", colors: [.red, .orange, .brown]), // The Nile turned to blood
        8: .init(primarySymbol: "ant.fill", accentSymbol: "house.fill", colors: [.green, .teal, .brown]), // Plagues of creeping and swarming creatures
        9: .init(primarySymbol: "cloud.bolt.rain.fill", accentSymbol: "leaf.fill", colors: [.indigo, .blue, .gray]), // Hail strikes Egypt
        10: .init(primarySymbol: "moon.fill", accentSymbol: "leaf.fill", colors: [.indigo, .purple, .gray]), // Locusts and darkness
        11: .init(primarySymbol: "moon.stars.fill", accentSymbol: "exclamationmark", colors: [.indigo, .gray, .purple]), // The final plague announced
        12: .init(primarySymbol: "door.left.hand.open", accentSymbol: "drop.fill", colors: [.red, .orange, .brown]), // Passover blood on the doorposts
        13: .init(primarySymbol: "cloud.fill", accentSymbol: "flame.fill", colors: [.blue, .cyan, .orange]), // The pillars of cloud and fire
        14: .init(primarySymbol: "water.waves", accentSymbol: "figure.walk", colors: [.blue, .cyan, .teal]), // Crossing the sea
        15: .init(primarySymbol: "music.note", accentSymbol: "water.waves", colors: [.teal, .blue, .yellow]), // Songs of deliverance
        16: .init(primarySymbol: "basket.fill", accentSymbol: "sun.max.fill", colors: [.yellow, .orange, .blue]), // Manna in the morning
        17: .init(primarySymbol: "mountain.2.fill", accentSymbol: "drop.fill", colors: [.brown, .blue, .cyan]), // Water from the rock
        18: .init(primarySymbol: "person.3.fill", accentSymbol: "scalemass.fill", colors: [.teal, .blue, .orange]), // Jethro advises shared judgment
        19: .init(primarySymbol: "mountain.2.fill", accentSymbol: "flame.fill", colors: [.indigo, .orange, .yellow]), // God descends on Sinai
        20: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "10.circle.fill", colors: [.blue, .indigo, .purple]), // The Ten Commandments
        21: .init(primarySymbol: "scalemass.fill", accentSymbol: "bandage.fill", colors: [.blue, .gray, .teal]), // Laws concerning injury and restitution
        22: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.teal, .green, .orange]), // Protecting property and vulnerable neighbors
        23: .init(primarySymbol: "calendar", accentSymbol: "scalemass.fill", colors: [.green, .blue, .yellow]), // Justice, rest, and festivals
        24: .init(primarySymbol: "mountain.2.fill", accentSymbol: "seal.fill", colors: [.purple, .indigo, .red]), // The covenant sealed at Sinai
        25: .init(primarySymbol: "archivebox.fill", accentSymbol: "lightbulb.fill", colors: [.yellow, .orange, .brown]), // Designs for the ark and lampstand
        26: .init(primarySymbol: "tent.fill", accentSymbol: "square.split.2x1.fill", colors: [.purple, .blue, .brown]), // Curtains and the dividing veil
        27: .init(primarySymbol: "flame.fill", accentSymbol: "square.dashed", colors: [.orange, .red, .brown]), // The altar and courtyard
        28: .init(primarySymbol: "tshirt.fill", accentSymbol: "diamond.fill", colors: [.purple, .blue, .yellow]), // Priestly garments and jeweled breastplate
        29: .init(primarySymbol: "person.fill", accentSymbol: "drop.fill", colors: [.red, .orange, .purple]), // Consecrating the priests
        30: .init(primarySymbol: "smoke.fill", accentSymbol: "drop.fill", colors: [.purple, .teal, .orange]), // Incense and anointing oil
        31: .init(primarySymbol: "hammer.fill", accentSymbol: "sparkles", colors: [.blue, .teal, .purple]), // Spirit-gifted craftsmanship
        32: .init(primarySymbol: "pawprint.fill", accentSymbol: "exclamationmark", colors: [.yellow, .orange, .red]), // The golden calf
        33: .init(primarySymbol: "cloud.fill", accentSymbol: "figure.walk", colors: [.blue, .teal, .yellow]), // God promises his presence
        34: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "sun.max.fill", colors: [.yellow, .orange, .blue]), // New tablets and Moses' shining face
        35: .init(primarySymbol: "gift.fill", accentSymbol: "heart.fill", colors: [.pink, .orange, .yellow]), // Willing gifts for the tabernacle
        36: .init(primarySymbol: "hammer.fill", accentSymbol: "tent.fill", colors: [.brown, .teal, .orange]), // Building the tabernacle
        37: .init(primarySymbol: "archivebox.fill", accentSymbol: "hammer.fill", colors: [.yellow, .brown, .orange]), // Making the sacred furnishings
        38: .init(primarySymbol: "flame.fill", accentSymbol: "scalemass.fill", colors: [.brown, .orange, .gray]), // The altar, basin, and accounting of metals
        39: .init(primarySymbol: "tshirt.fill", accentSymbol: "checkmark.seal.fill", colors: [.purple, .blue, .green]), // Priestly garments completed and inspected
        40: .init(primarySymbol: "tent.fill", accentSymbol: "cloud.fill", colors: [.blue, .cyan, .yellow]) // God's glory fills the tabernacle
    ]
}
