import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstSamuelChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "hand.raised.fill", accentSymbol: "figure.child", colors: [.pink, .purple, .yellow]), // Hannah prays and dedicates Samuel
        2: .init(primarySymbol: "music.note", accentSymbol: "tent.fill", colors: [.purple, .blue, .yellow]), // Hannah's praise and Samuel's service at Shiloh
        3: .init(primarySymbol: "ear.fill", accentSymbol: "moon.stars.fill", colors: [.indigo, .blue, .yellow]), // God calls Samuel in the night
        4: .init(primarySymbol: "archivebox.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .red]), // The ark captured by the Philistines
        5: .init(primarySymbol: "building.columns.fill", accentSymbol: "arrow.down", colors: [.gray, .purple, .blue]), // Dagon falls before the ark
        6: .init(primarySymbol: "archivebox.fill", accentSymbol: "gift.fill", colors: [.yellow, .brown, .blue]), // The ark returned with gold offerings
        7: .init(primarySymbol: "mountain.2.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .teal]), // Samuel sets up the Ebenezer memorial stone
        8: .init(primarySymbol: "crown.fill", accentSymbol: "person.3.fill", colors: [.purple, .orange, .gray]), // Israel demands a king
        9: .init(primarySymbol: "pawprint.fill", accentSymbol: "magnifyingglass", colors: [.brown, .orange, .teal]), // Saul searches for donkeys and meets Samuel
        10: .init(primarySymbol: "crown.fill", accentSymbol: "drop.fill", colors: [.yellow, .orange, .purple]), // Samuel anoints Saul
        11: .init(primarySymbol: "shield.fill", accentSymbol: "building.2.fill", colors: [.blue, .teal, .orange]), // Saul rescues Jabesh Gilead
        12: .init(primarySymbol: "bubble.left.fill", accentSymbol: "cloud.bolt.rain.fill", colors: [.indigo, .blue, .gray]), // Samuel's farewell warning and the sign of thunder
        13: .init(primarySymbol: "flame.fill", accentSymbol: "exclamationmark", colors: [.red, .orange, .gray]), // Saul's unlawful sacrifice
        14: .init(primarySymbol: "shield.fill", accentSymbol: "person.2.fill", colors: [.blue, .orange, .teal]), // Jonathan and his armor-bearer attack the outpost
        15: .init(primarySymbol: "crown.fill", accentSymbol: "xmark", colors: [.purple, .red, .gray]), // Saul rejected for disobedience over Amalek
        16: .init(primarySymbol: "music.note", accentSymbol: "drop.fill", colors: [.purple, .blue, .yellow]), // David anointed and brought to play for Saul
        17: .init(primarySymbol: "circle.fill", accentSymbol: "shield.fill", colors: [.brown, .blue, .orange]), // David defeats Goliath with a stone
        18: .init(primarySymbol: "heart.fill", accentSymbol: "person.2.fill", colors: [.pink, .blue, .purple]), // Jonathan's friendship and Saul's jealousy
        19: .init(primarySymbol: "house.fill", accentSymbol: "arrow.right", colors: [.blue, .gray, .teal]), // Michal helps David escape
        20: .init(primarySymbol: "arrow.up.right", accentSymbol: "heart.fill", colors: [.blue, .purple, .orange]), // Jonathan's arrow signal and covenant with David
        21: .init(primarySymbol: "basket.fill", accentSymbol: "figure.walk", colors: [.brown, .orange, .blue]), // David receives sacred bread and flees
        22: .init(primarySymbol: "mountain.2.fill", accentSymbol: "person.3.fill", colors: [.gray, .brown, .red]), // David's band at Adullam and the massacre at Nob
        23: .init(primarySymbol: "building.2.fill", accentSymbol: "figure.walk", colors: [.green, .blue, .brown]), // David rescues Keilah and evades Saul
        24: .init(primarySymbol: "tshirt.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .teal, .blue]), // David cuts Saul's robe and spares him in the cave
        25: .init(primarySymbol: "gift.fill", accentSymbol: "hand.raised.fill", colors: [.orange, .green, .pink]), // Abigail brings provisions and prevents revenge
        26: .init(primarySymbol: "drop.fill", accentSymbol: "moon.stars.fill", colors: [.indigo, .blue, .brown]), // David takes Saul's water jug and spares him at night
        27: .init(primarySymbol: "house.fill", accentSymbol: "shield.fill", colors: [.brown, .gray, .orange]), // David lives at Ziklag among the Philistines
        28: .init(primarySymbol: "moon.stars.fill", accentSymbol: "exclamationmark", colors: [.indigo, .purple, .gray]), // Saul consults the medium at Endor
        29: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.uturn.backward", colors: [.gray, .blue, .brown]), // The Philistine commanders send David back
        30: .init(primarySymbol: "flame.fill", accentSymbol: "arrow.uturn.backward", colors: [.red, .orange, .teal]), // David returns to burned Ziklag and recovers the captives
        31: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .purple]) // Saul and his sons die on Mount Gilboa
    ]
}
