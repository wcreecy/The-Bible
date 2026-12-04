import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum LeviticusChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "flame.fill", accentSymbol: "pawprint.fill", colors: [.red, .orange, .yellow]), // Burnt offerings
        2: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.yellow, .green, .orange]), // Grain offerings with oil
        3: .init(primarySymbol: "flame.fill", accentSymbol: "heart.fill", colors: [.orange, .pink, .brown]), // Peace offerings
        4: .init(primarySymbol: "drop.fill", accentSymbol: "person.3.fill", colors: [.red, .purple, .brown]), // Sin offerings for priest and people
        5: .init(primarySymbol: "bubble.left.fill", accentSymbol: "bird.fill", colors: [.blue, .teal, .gray]), // Confession and offerings accessible to the poor
        6: .init(primarySymbol: "flame.fill", accentSymbol: "plus", colors: [.red, .orange, .brown]), // Restitution and the continual altar fire
        7: .init(primarySymbol: "fork.knife", accentSymbol: "person.fill", colors: [.orange, .yellow, .brown]), // The priests' portions of offerings
        8: .init(primarySymbol: "tshirt.fill", accentSymbol: "drop.fill", colors: [.purple, .blue, .orange]), // Aaron and his sons ordained
        9: .init(primarySymbol: "flame.fill", accentSymbol: "sparkles", colors: [.yellow, .orange, .red]), // Fire consumes the offering
        10: .init(primarySymbol: "flame.fill", accentSymbol: "exclamationmark", colors: [.red, .gray, .purple]), // Unauthorized fire
        11: .init(primarySymbol: "fish.fill", accentSymbol: "checkmark", colors: [.teal, .blue, .green]), // Clean and unclean creatures
        12: .init(primarySymbol: "figure.child", accentSymbol: "drop.fill", colors: [.pink, .blue, .teal]), // Purification after childbirth
        13: .init(primarySymbol: "hand.raised.fill", accentSymbol: "magnifyingglass", colors: [.gray, .teal, .blue]), // Priestly examination of skin disease
        14: .init(primarySymbol: "bird.fill", accentSymbol: "house.fill", colors: [.green, .teal, .brown]), // Cleansing people and houses
        15: .init(primarySymbol: "drop.fill", accentSymbol: "sparkles", colors: [.cyan, .blue, .teal]), // Washing and ritual cleansing
        16: .init(primarySymbol: "pawprint.fill", accentSymbol: "arrow.right", colors: [.brown, .purple, .orange]), // The scapegoat on the Day of Atonement
        17: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.red, .orange, .purple]), // The life of the flesh is in the blood
        18: .init(primarySymbol: "person.2.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .teal]), // Boundaries for sexual relationships
        19: .init(primarySymbol: "heart.fill", accentSymbol: "person.2.fill", colors: [.pink, .orange, .green]), // Love your neighbor
        20: .init(primarySymbol: "scalemass.fill", accentSymbol: "exclamationmark", colors: [.indigo, .red, .gray]), // Penalties and the call to holiness
        21: .init(primarySymbol: "person.fill", accentSymbol: "seal.fill", colors: [.purple, .indigo, .yellow]), // Holiness of the priests
        22: .init(primarySymbol: "pawprint.fill", accentSymbol: "checkmark.seal.fill", colors: [.green, .teal, .yellow]), // Offerings without blemish
        23: .init(primarySymbol: "calendar", accentSymbol: "sun.max.fill", colors: [.yellow, .orange, .green]), // The appointed festivals
        24: .init(primarySymbol: "lightbulb.fill", accentSymbol: "rectangle.fill", colors: [.yellow, .orange, .purple]), // Lamp oil and the bread of the Presence
        25: .init(primarySymbol: "leaf.fill", accentSymbol: "arrow.uturn.backward", colors: [.green, .teal, .yellow]), // Sabbath years and Jubilee restoration
        26: .init(primarySymbol: "arrow.triangle.branch", accentSymbol: "cloud.sun.fill", colors: [.green, .blue, .orange]), // Blessings, judgments, and restoration
        27: .init(primarySymbol: "scalemass.fill", accentSymbol: "gift.fill", colors: [.brown, .orange, .yellow]) // Valuations of vows and tithes
    ]
}
