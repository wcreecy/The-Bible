import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ZechariahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "tree.fill", accentSymbol: "eye.fill", colors: [.green, .blue, .purple]), // The rider among the myrtles and promised mercy for Jerusalem
        2: .init(primarySymbol: "ruler.fill", accentSymbol: "flame.fill", colors: [.brown, .orange, .blue]), // Jerusalem measured and surrounded by a wall of fire
        3: .init(primarySymbol: "tshirt.fill", accentSymbol: "sparkles", colors: [.purple, .blue, .yellow]), // Joshua's filthy garments replaced with clean clothing
        4: .init(primarySymbol: "lightbulb.fill", accentSymbol: "leaf.fill", colors: [.yellow, .green, .blue]), // The golden lampstand, olive trees, and work by God's Spirit
        5: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "basket.fill", colors: [.brown, .purple, .gray]), // The flying scroll and the basket carrying wickedness
        6: .init(primarySymbol: "crown.fill", accentSymbol: "leaf.fill", colors: [.purple, .green, .yellow]), // Joshua crowned as a sign of the Branch
        7: .init(primarySymbol: "scalemass.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .orange]), // True fasting requires justice and compassion
        8: .init(primarySymbol: "building.2.fill", accentSymbol: "figure.child", colors: [.green, .blue, .yellow]), // A restored Jerusalem with old people and children
        9: .init(primarySymbol: "crown.fill", accentSymbol: "figure.walk", colors: [.purple, .blue, .teal]), // The humble king comes riding a donkey
        10: .init(primarySymbol: "pawprint.fill", accentSymbol: "arrow.uturn.backward", colors: [.green, .blue, .brown]), // The LORD gathers and strengthens his scattered flock
        11: .init(primarySymbol: "scalemass.fill", accentSymbol: "xmark", colors: [.gray, .brown, .purple]), // The rejected shepherd, broken staffs, and thirty silver pieces
        12: .init(primarySymbol: "shield.fill", accentSymbol: "drop.fill", colors: [.blue, .gray, .purple]), // Jerusalem defended and mourning for the pierced one
        13: .init(primarySymbol: "drop.fill", accentSymbol: "flame.fill", colors: [.blue, .orange, .gray]), // A cleansing fountain and the refining of the remnant
        14: .init(primarySymbol: "mountain.2.fill", accentSymbol: "globe.americas.fill", colors: [.blue, .green, .yellow]) // The LORD stands on the Mount of Olives and reigns over all
    ]
}
