import SwiftUI

/// Chapter-specific artwork for the Genesis pilot. Each pair depicts a scene or
/// theme from that chapter; the book's existing artwork remains its overall identity.
enum GenesisChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        // Creation, the first families, and the flood.
        1: .init(primarySymbol: "sun.max.fill", accentSymbol: "globe.americas.fill", colors: [.orange, .yellow, .green]), // Creation
        2: .init(primarySymbol: "tree.fill", accentSymbol: "drop.fill", colors: [.green, .teal, .cyan]), // The garden of Eden
        3: .init(primarySymbol: "leaf.fill", accentSymbol: "exclamationmark", colors: [.green, .orange, .brown]), // The forbidden fruit
        4: .init(primarySymbol: "person.2.fill", accentSymbol: "drop.fill", colors: [.red, .orange, .brown]), // Cain and Abel
        5: .init(primarySymbol: "list.bullet", accentSymbol: "person.3.fill", colors: [.teal, .green, .brown]), // Adam's descendants
        6: .init(primarySymbol: "hammer.fill", accentSymbol: "water.waves", colors: [.brown, .orange, .blue]), // Building the ark
        7: .init(primarySymbol: "cloud.rain.fill", accentSymbol: "water.waves", colors: [.indigo, .blue, .cyan]), // The flood
        8: .init(primarySymbol: "bird.fill", accentSymbol: "leaf.fill", colors: [.blue, .teal, .green]), // The dove and the olive leaf
        9: .init(primarySymbol: "rainbow", accentSymbol: "heart.fill", colors: [.purple, .blue, .orange]), // God's covenant with Noah
        10: .init(primarySymbol: "globe.americas.fill", accentSymbol: "person.3.fill", colors: [.teal, .blue, .green]), // The nations
        11: .init(primarySymbol: "building.2.fill", accentSymbol: "bubble.left.and.bubble.right.fill", colors: [.brown, .orange, .indigo]), // Babel

        // Abraham and the covenant.
        12: .init(primarySymbol: "figure.walk", accentSymbol: "sun.max.fill", colors: [.orange, .yellow, .brown]), // Abram's call
        13: .init(primarySymbol: "arrow.triangle.branch", accentSymbol: "leaf.fill", colors: [.green, .teal, .orange]), // Abram and Lot separate
        14: .init(primarySymbol: "shield.fill", accentSymbol: "crown.fill", colors: [.red, .orange, .purple]), // Abram rescues Lot; Melchizedek
        15: .init(primarySymbol: "star.fill", accentSymbol: "sparkles", colors: [.indigo, .purple, .blue]), // Descendants as numerous as the stars
        16: .init(primarySymbol: "eye.fill", accentSymbol: "drop.fill", colors: [.teal, .cyan, .brown]), // Hagar, seen by God in the wilderness
        17: .init(primarySymbol: "seal.fill", accentSymbol: "person.2.fill", colors: [.purple, .indigo, .orange]), // The covenant and new names
        18: .init(primarySymbol: "person.3.fill", accentSymbol: "tree.fill", colors: [.green, .orange, .yellow]), // Three visitors at Mamre
        19: .init(primarySymbol: "flame.fill", accentSymbol: "building.2.fill", colors: [.red, .orange, .gray]), // Sodom and Gomorrah
        20: .init(primarySymbol: "crown.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .teal]), // Abimelech is warned
        21: .init(primarySymbol: "figure.child", accentSymbol: "drop.fill", colors: [.yellow, .orange, .cyan]), // Isaac's birth; water for Hagar and Ishmael
        22: .init(primarySymbol: "mountain.2.fill", accentSymbol: "flame.fill", colors: [.brown, .orange, .yellow]), // Abraham and Isaac on the mountain
        23: .init(primarySymbol: "mountain.2.fill", accentSymbol: "leaf.fill", colors: [.gray, .brown, .green]), // Sarah's burial at Machpelah
        24: .init(primarySymbol: "drop.fill", accentSymbol: "heart.fill", colors: [.cyan, .teal, .pink]), // Rebekah at the well
        25: .init(primarySymbol: "bowl.fill", accentSymbol: "arrow.left.arrow.right", colors: [.orange, .red, .brown]), // Esau sells his birthright

        // Isaac, Jacob, and their families.
        26: .init(primarySymbol: "drop.fill", accentSymbol: "sun.max.fill", colors: [.blue, .cyan, .yellow]), // Isaac's wells
        27: .init(primarySymbol: "hand.raised.fill", accentSymbol: "person.2.fill", colors: [.orange, .brown, .purple]), // Isaac's blessing
        28: .init(primarySymbol: "stairs", accentSymbol: "star.fill", colors: [.indigo, .purple, .yellow]), // Jacob's dream at Bethel
        29: .init(primarySymbol: "heart.fill", accentSymbol: "person.2.fill", colors: [.pink, .purple, .orange]), // Leah and Rachel
        30: .init(primarySymbol: "pawprint.fill", accentSymbol: "plus", colors: [.green, .teal, .brown]), // Jacob's growing family and flocks
        31: .init(primarySymbol: "figure.walk", accentSymbol: "house.fill", colors: [.teal, .blue, .brown]), // Jacob leaves Laban
        32: .init(primarySymbol: "person.2.fill", accentSymbol: "moon.stars.fill", colors: [.indigo, .blue, .purple]), // Jacob wrestles through the night
        33: .init(primarySymbol: "person.2.fill", accentSymbol: "heart.fill", colors: [.orange, .pink, .yellow]), // Jacob and Esau reconcile
        34: .init(primarySymbol: "building.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .brown]), // Dinah and violence at Shechem
        35: .init(primarySymbol: "house.fill", accentSymbol: "star.fill", colors: [.indigo, .teal, .yellow]), // Return to Bethel
        36: .init(primarySymbol: "list.bullet", accentSymbol: "crown.fill", colors: [.brown, .red, .orange]), // Esau's descendants and Edom's kings

        // Joseph and the preservation of the family.
        37: .init(primarySymbol: "tshirt.fill", accentSymbol: "star.fill", colors: [.purple, .pink, .orange]), // Joseph's robe and dreams
        38: .init(primarySymbol: "seal.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .orange, .red]), // Judah and Tamar; the pledge
        39: .init(primarySymbol: "lock.fill", accentSymbol: "shield.fill", colors: [.blue, .indigo, .teal]), // Joseph's integrity and imprisonment
        40: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "basket.fill", colors: [.purple, .brown, .orange]), // The cupbearer and baker
        41: .init(primarySymbol: "leaf.fill", accentSymbol: "crown.fill", colors: [.yellow, .green, .orange]), // Pharaoh's dreams and storing grain
        42: .init(primarySymbol: "person.3.fill", accentSymbol: "basket.fill", colors: [.brown, .yellow, .teal]), // The brothers come for grain
        43: .init(primarySymbol: "fork.knife", accentSymbol: "person.2.fill", colors: [.orange, .yellow, .purple]), // Benjamin and the feast
        44: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .purple]), // The silver cup; Judah's plea
        45: .init(primarySymbol: "heart.fill", accentSymbol: "drop.fill", colors: [.pink, .orange, .yellow]), // Joseph reveals himself in tears
        46: .init(primarySymbol: "figure.walk", accentSymbol: "person.3.fill", colors: [.teal, .green, .yellow]), // Israel's family moves to Egypt
        47: .init(primarySymbol: "basket.fill", accentSymbol: "building.columns.fill", colors: [.yellow, .brown, .green]), // Settling in Goshen; Joseph administers the famine
        48: .init(primarySymbol: "hand.raised.fill", accentSymbol: "figure.child", colors: [.blue, .teal, .yellow]), // Ephraim and Manasseh are blessed
        49: .init(primarySymbol: "person.3.fill", accentSymbol: "star.fill", colors: [.purple, .indigo, .yellow]), // Jacob blesses his sons
        50: .init(primarySymbol: "heart.fill", accentSymbol: "leaf.fill", colors: [.green, .teal, .orange]) // Forgiveness and hope after Jacob's burial
    ]
}
