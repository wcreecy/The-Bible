import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum IsaiahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "drop.fill", accentSymbol: "sparkles", colors: [.blue, .red, .teal]), // Judah called to repentance and cleansing
        2: .init(primarySymbol: "mountain.2.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .brown]), // Nations learn peace on the LORD's mountain
        3: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .purple, .red]), // Corrupt leaders and the proud brought low
        4: .init(primarySymbol: "leaf.fill", accentSymbol: "cloud.fill", colors: [.green, .blue, .orange]), // The glorious branch and shelter over Zion
        5: .init(primarySymbol: "leaf.fill", accentSymbol: "exclamationmark", colors: [.green, .red, .brown]), // The vineyard yields bad grapes
        6: .init(primarySymbol: "flame.fill", accentSymbol: "bubble.left.fill", colors: [.orange, .purple, .yellow]), // Isaiah's lips cleansed by a burning coal
        7: .init(primarySymbol: "figure.child", accentSymbol: "star.fill", colors: [.blue, .purple, .yellow]), // The sign of Immanuel amid Ahaz's fear
        8: .init(primarySymbol: "figure.child", accentSymbol: "text.book.closed.fill", colors: [.brown, .blue, .purple]), // A child's name signals coming plunder
        9: .init(primarySymbol: "sun.max.fill", accentSymbol: "crown.fill", colors: [.yellow, .orange, .purple]), // Light in darkness and a child on David's throne
        10: .init(primarySymbol: "hammer.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .orange]), // Assyria as a tool judged for its arrogance
        11: .init(primarySymbol: "tree.fill", accentSymbol: "leaf.fill", colors: [.green, .brown, .yellow]), // A shoot from Jesse's stump and peaceable rule
        12: .init(primarySymbol: "drop.fill", accentSymbol: "music.note", colors: [.blue, .teal, .yellow]), // Drawing water from the wells of salvation
        13: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .orange]), // Babylon's fall on the day of the LORD
        14: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.purple, .gray, .red]), // The king of Babylon brought low
        15: .init(primarySymbol: "building.2.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .brown]), // Moab mourns devastated cities
        16: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.green, .gray, .blue]), // Moab's displaced people and ruined vineyards
        17: .init(primarySymbol: "building.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .orange]), // The downfall of Damascus and Ephraim
        18: .init(primarySymbol: "eye.fill", accentSymbol: "gift.fill", colors: [.blue, .teal, .brown]), // God watches Cush and receives tribute at Zion
        19: .init(primarySymbol: "person.3.fill", accentSymbol: "link", colors: [.green, .blue, .yellow]), // Egypt, Assyria, and Israel worship together
        20: .init(primarySymbol: "figure.walk", accentSymbol: "link", colors: [.brown, .gray, .blue]), // Isaiah's barefoot sign of captivity
        21: .init(primarySymbol: "eye.fill", accentSymbol: "building.2.fill", colors: [.indigo, .blue, .gray]), // The watchman announces Babylon's fall
        22: .init(primarySymbol: "key.fill", accentSymbol: "house.fill", colors: [.brown, .purple, .blue]), // Eliakim replaces Shebna as royal steward
        23: .init(primarySymbol: "sailboat.fill", accentSymbol: "arrow.down", colors: [.blue, .gray, .brown]), // Tyre's commerce falls and later serves the LORD
        24: .init(primarySymbol: "globe.americas.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .indigo]), // The earth laid waste for a broken covenant
        25: .init(primarySymbol: "fork.knife", accentSymbol: "heart.fill", colors: [.orange, .blue, .yellow]), // A feast for all peoples and death swallowed up
        26: .init(primarySymbol: "building.2.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .green]), // A secure city and perfect peace
        27: .init(primarySymbol: "leaf.fill", accentSymbol: "hand.raised.fill", colors: [.green, .blue, .brown]), // God tends his vineyard and gathers Israel
        28: .init(primarySymbol: "building.2.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .yellow]), // A tested cornerstone laid in Zion
        29: .init(primarySymbol: "ear.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .teal]), // Ariel besieged and lip-service exposed
        30: .init(primarySymbol: "ear.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .teal, .green]), // Return and rest instead of trust in Egypt
        31: .init(primarySymbol: "bird.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .yellow]), // The LORD protects Jerusalem like a hovering bird
        32: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.purple, .blue, .green]), // A righteous king and peace through the Spirit
        33: .init(primarySymbol: "shield.fill", accentSymbol: "crown.fill", colors: [.blue, .teal, .purple]), // Zion secure under its judge, lawgiver, and king
        34: .init(primarySymbol: "mountain.2.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]), // Judgment turns Edom to wasteland
        35: .init(primarySymbol: "leaf.fill", accentSymbol: "figure.walk", colors: [.green, .yellow, .blue]), // The desert blossoms and the redeemed return
        36: .init(primarySymbol: "bubble.left.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .red]), // Assyria mocks Hezekiah's trust
        37: .init(primarySymbol: "envelope.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .yellow]), // Hezekiah spreads the threatening letter before God
        38: .init(primarySymbol: "sun.max.fill", accentSymbol: "arrow.uturn.backward", colors: [.yellow, .orange, .blue]), // Hezekiah healed with added years
        39: .init(primarySymbol: "gift.fill", accentSymbol: "arrow.right", colors: [.purple, .gray, .blue]), // Displayed treasures will be carried to Babylon
        40: .init(primarySymbol: "bird.fill", accentSymbol: "arrow.up", colors: [.blue, .teal, .yellow]), // Those who wait on the LORD renew their strength
        41: .init(primarySymbol: "hand.raised.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .orange]), // Do not fear, for I am with you
        42: .init(primarySymbol: "scalemass.fill", accentSymbol: "leaf.fill", colors: [.blue, .teal, .green]), // The servant brings justice without breaking a bruised reed
        43: .init(primarySymbol: "water.waves", accentSymbol: "figure.walk", colors: [.blue, .orange, .teal]), // Redeemed through waters and given a new wilderness way
        44: .init(primarySymbol: "hammer.fill", accentSymbol: "tree.fill", colors: [.brown, .gray, .green]), // Idol-makers exposed and Cyrus named to rebuild
        45: .init(primarySymbol: "crown.fill", accentSymbol: "globe.americas.fill", colors: [.purple, .blue, .yellow]), // Cyrus called and all the earth invited to salvation
        46: .init(primarySymbol: "figure.child", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .orange]), // The LORD carries his people from birth
        47: .init(primarySymbol: "crown.fill", accentSymbol: "exclamationmark", colors: [.purple, .gray, .red]), // Babylon's proud queen humbled
        48: .init(primarySymbol: "figure.walk", accentSymbol: "music.note", colors: [.blue, .orange, .yellow]), // Leave Babylon with a shout of joy
        49: .init(primarySymbol: "sun.max.fill", accentSymbol: "person.3.fill", colors: [.yellow, .blue, .green]), // The servant as a light to the nations
        50: .init(primarySymbol: "ear.fill", accentSymbol: "shield.fill", colors: [.blue, .indigo, .gray]), // The servant listens and trusts through suffering
        51: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .orange]), // Comfort for Zion and the cup passed to oppressors
        52: .init(primarySymbol: "figure.walk", accentSymbol: "speaker.wave.2.fill", colors: [.blue, .orange, .yellow]), // A messenger brings good news to awakening Zion
        53: .init(primarySymbol: "bandage.fill", accentSymbol: "heart.fill", colors: [.gray, .blue, .purple]), // The servant suffers for the sins of others
        54: .init(primarySymbol: "tent.fill", accentSymbol: "arrow.up.right", colors: [.blue, .purple, .orange]), // Enlarge the tent in hope of lasting kindness
        55: .init(primarySymbol: "drop.fill", accentSymbol: "gift.fill", colors: [.blue, .teal, .yellow]), // Come to the waters without price
        56: .init(primarySymbol: "house.fill", accentSymbol: "person.3.fill", colors: [.blue, .green, .purple]), // A house of prayer welcomes faithful outsiders
        57: .init(primarySymbol: "heart.fill", accentSymbol: "bandage.fill", colors: [.blue, .purple, .teal]), // Reviving the contrite amid idolatry
        58: .init(primarySymbol: "link", accentSymbol: "basket.fill", colors: [.green, .orange, .blue]), // True fasting frees the oppressed and feeds the hungry
        59: .init(primarySymbol: "shield.fill", accentSymbol: "scalemass.fill", colors: [.blue, .gray, .orange]), // The LORD acts for justice and promises a Redeemer
        60: .init(primarySymbol: "sun.max.fill", accentSymbol: "building.2.fill", colors: [.yellow, .orange, .blue]), // Arise and shine, for Zion's light has come
        61: .init(primarySymbol: "lock.fill", accentSymbol: "arrow.right", colors: [.blue, .teal, .yellow]), // Good news and liberty for captives
        62: .init(primarySymbol: "eye.fill", accentSymbol: "star.fill", colors: [.blue, .purple, .yellow]), // Watchmen and a new name for Zion
        63: .init(primarySymbol: "tshirt.fill", accentSymbol: "drop.fill", colors: [.red, .gray, .purple]), // The warrior from Edom and remembrance of mercy
        64: .init(primarySymbol: "hands.sparkles.fill", accentSymbol: "heart.fill", colors: [.brown, .blue, .gray]), // We are the clay and you are our potter
        65: .init(primarySymbol: "globe.americas.fill", accentSymbol: "sparkles", colors: [.green, .blue, .yellow]), // The promise of new heavens and a new earth
        66: .init(primarySymbol: "crown.fill", accentSymbol: "cloud.fill", colors: [.blue, .purple, .yellow]) // Heaven is God's throne and Jerusalem receives comfort
    ]
}
