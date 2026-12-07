import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum NumbersChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "list.number", accentSymbol: "shield.fill", colors: [.blue, .indigo, .teal]), // The first census of fighting men
        2: .init(primarySymbol: "tent.fill", accentSymbol: "flag.fill", colors: [.orange, .blue, .teal]), // The tribes camp around the tabernacle
        3: .init(primarySymbol: "person.3.fill", accentSymbol: "tent.fill", colors: [.purple, .blue, .brown]), // Levite clans and tabernacle duties
        4: .init(primarySymbol: "shippingbox.fill", accentSymbol: "figure.walk", colors: [.brown, .orange, .teal]), // Carrying the tabernacle furnishings
        5: .init(primarySymbol: "scalemass.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .teal]), // Purity, restitution, and suspected unfaithfulness
        6: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.purple, .pink, .yellow]), // Nazirite dedication and the priestly blessing
        7: .init(primarySymbol: "gift.fill", accentSymbol: "calendar", colors: [.yellow, .orange, .purple]), // Twelve days of tribal offerings
        8: .init(primarySymbol: "lightbulb.fill", accentSymbol: "person.3.fill", colors: [.yellow, .teal, .blue]), // The lamps and the dedication of the Levites
        9: .init(primarySymbol: "calendar", accentSymbol: "cloud.fill", colors: [.blue, .cyan, .purple]), // Passover and the guiding cloud
        10: .init(primarySymbol: "speaker.wave.2.fill", accentSymbol: "figure.walk", colors: [.gray, .blue, .teal]), // Silver trumpets and departure from Sinai
        11: .init(primarySymbol: "bird.fill", accentSymbol: "exclamationmark", colors: [.brown, .orange, .red]), // Craving meat and the quail
        12: .init(primarySymbol: "person.2.fill", accentSymbol: "bubble.left.fill", colors: [.purple, .gray, .blue]), // Miriam and Aaron challenge Moses
        13: .init(primarySymbol: "binoculars.fill", accentSymbol: "leaf.fill", colors: [.green, .purple, .blue]), // Spies explore the fruitful land
        14: .init(primarySymbol: "figure.walk", accentSymbol: "arrow.uturn.backward", colors: [.brown, .orange, .gray]), // Rebellion and forty years of wandering
        15: .init(primarySymbol: "tshirt.fill", accentSymbol: "line.3.horizontal", colors: [.blue, .teal, .purple]), // Tassels as reminders of God's commands
        16: .init(primarySymbol: "flame.fill", accentSymbol: "person.3.fill", colors: [.red, .orange, .gray]), // Korah's rebellion
        17: .init(primarySymbol: "leaf.fill", accentSymbol: "sparkles", colors: [.green, .pink, .brown]), // Aaron's rod blossoms
        18: .init(primarySymbol: "person.fill", accentSymbol: "basket.fill", colors: [.purple, .yellow, .brown]), // Provision for priests and Levites
        19: .init(primarySymbol: "drop.fill", accentSymbol: "flame.fill", colors: [.red, .gray, .cyan]), // The red heifer and cleansing water
        20: .init(primarySymbol: "mountain.2.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .brown]), // Moses strikes the rock
        21: .init(primarySymbol: "eye.fill", accentSymbol: "arrow.up", colors: [.orange, .brown, .teal]), // Healing by looking at the raised bronze serpent
        22: .init(primarySymbol: "bubble.left.fill", accentSymbol: "pawprint.fill", colors: [.brown, .purple, .blue]), // Balaam's donkey speaks
        23: .init(primarySymbol: "bubble.left.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .yellow]), // Balaam blesses instead of cursing
        24: .init(primarySymbol: "star.fill", accentSymbol: "crown.fill", colors: [.indigo, .purple, .yellow]), // A star out of Jacob and a scepter out of Israel
        25: .init(primarySymbol: "shield.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .purple]), // Phinehas and the plague at Peor
        26: .init(primarySymbol: "list.number", accentSymbol: "arrow.clockwise", colors: [.teal, .green, .blue]), // The second census
        27: .init(primarySymbol: "hand.raised.fill", accentSymbol: "person.2.fill", colors: [.purple, .teal, .orange]), // The daughters' inheritance and Joshua's commission
        28: .init(primarySymbol: "calendar", accentSymbol: "flame.fill", colors: [.orange, .yellow, .blue]), // Daily and festival offerings
        29: .init(primarySymbol: "calendar", accentSymbol: "tent.fill", colors: [.orange, .purple, .yellow]), // The seventh-month festivals
        30: .init(primarySymbol: "bubble.left.fill", accentSymbol: "seal.fill", colors: [.blue, .purple, .teal]), // Laws concerning vows
        31: .init(primarySymbol: "shield.fill", accentSymbol: "gift.fill", colors: [.gray, .orange, .yellow]), // The Midian campaign and offerings from the spoils
        32: .init(primarySymbol: "house.fill", accentSymbol: "water.waves", colors: [.green, .blue, .brown]), // Tribes settle east of the Jordan
        33: .init(primarySymbol: "map.fill", accentSymbol: "figure.walk", colors: [.brown, .orange, .blue]), // Stages of the wilderness journey
        34: .init(primarySymbol: "map.fill", accentSymbol: "square.dashed", colors: [.green, .teal, .blue]), // Boundaries of the promised land
        35: .init(primarySymbol: "building.2.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .gray]), // Cities of refuge
        36: .init(primarySymbol: "house.fill", accentSymbol: "heart.fill", colors: [.green, .orange, .pink]) // Marriage and preservation of tribal inheritance
    ]
}
