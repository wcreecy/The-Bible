import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum EzekielChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "circle.fill", accentSymbol: "eye.fill", colors: [.blue, .purple, .yellow]), // Wheels and living creatures in the vision of God's glory
        2: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .purple]), // The prophetic commission and scroll of lamentation
        3: .init(primarySymbol: "eye.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .orange, .purple]), // Ezekiel eats the scroll and becomes a watchman
        4: .init(primarySymbol: "building.2.fill", accentSymbol: "basket.fill", colors: [.brown, .gray, .blue]), // The siege portrayed and food rationed
        5: .init(primarySymbol: "scissors", accentSymbol: "arrow.triangle.branch", colors: [.gray, .red, .brown]), // Hair divided as a sign of judgment
        6: .init(primarySymbol: "mountain.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .brown]), // Judgment against idolatry on Israel's mountains
        7: .init(primarySymbol: "clock.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // The end has come upon the land
        8: .init(primarySymbol: "building.columns.fill", accentSymbol: "exclamationmark", colors: [.gray, .orange, .purple]), // Idolatry seen in the temple
        9: .init(primarySymbol: "checkmark", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .teal]), // A protective mark for those mourning Jerusalem's sins
        10: .init(primarySymbol: "flame.fill", accentSymbol: "circle.fill", colors: [.orange, .purple, .gray]), // Coals among the cherubim and departing glory
        11: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.right", colors: [.blue, .green, .purple]), // A new heart promised as glory leaves the city
        12: .init(primarySymbol: "shippingbox.fill", accentSymbol: "figure.walk", colors: [.brown, .gray, .blue]), // Packed belongings and a departure into exile
        13: .init(primarySymbol: "building.2.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .brown]), // False prophets compared to a poorly plastered wall
        14: .init(primarySymbol: "heart.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // Idols cherished in the heart and a call to repent
        15: .init(primarySymbol: "leaf.fill", accentSymbol: "flame.fill", colors: [.brown, .orange, .gray]), // Jerusalem likened to vine wood fit only for fire
        16: .init(primarySymbol: "figure.child", accentSymbol: "seal.fill", colors: [.pink, .gray, .purple]), // Jerusalem rescued yet unfaithful and the covenant remembered
        17: .init(primarySymbol: "bird.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .brown]), // Two eagles, a vine, and the promised tender shoot
        18: .init(primarySymbol: "scalemass.fill", accentSymbol: "person.fill", colors: [.blue, .teal, .gray]), // Each person accountable and invited to repent and live
        19: .init(primarySymbol: "pawprint.fill", accentSymbol: "link", colors: [.brown, .gray, .purple]), // A lament for princes as captured young lions
        20: .init(primarySymbol: "person.3.fill", accentSymbol: "arrow.uturn.backward", colors: [.gray, .blue, .green]), // Israel's rebellion recalled and a future gathering promised
        21: .init(primarySymbol: "arrow.triangle.branch", accentSymbol: "shield.fill", colors: [.gray, .red, .blue]), // Babylon's king at the crossroads and the sword of judgment
        22: .init(primarySymbol: "building.2.fill", accentSymbol: "scalemass.fill", colors: [.gray, .red, .brown]), // Jerusalem's bloodshed and the search for one to stand in the gap
        23: .init(primarySymbol: "person.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // Samaria and Jerusalem portrayed as unfaithful sisters
        24: .init(primarySymbol: "bowl.fill", accentSymbol: "flame.fill", colors: [.brown, .red, .gray]), // The rusty cooking pot and the sign of Ezekiel's bereavement
        25: .init(primarySymbol: "map.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .red]), // Judgment on neighbors who scorned Judah
        26: .init(primarySymbol: "building.2.fill", accentSymbol: "water.waves", colors: [.blue, .gray, .brown]), // The fall of Tyre foretold
        27: .init(primarySymbol: "sailboat.fill", accentSymbol: "arrow.down", colors: [.blue, .gray, .indigo]), // Tyre lamented as a splendid ship that sinks
        28: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.purple, .gray, .red]), // Tyre's proud ruler brought low
        29: .init(primarySymbol: "water.waves", accentSymbol: "pawprint.fill", colors: [.blue, .teal, .gray]), // Pharaoh portrayed as a river monster
        30: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .orange]), // Egypt's allies fall and Pharaoh's arm is broken
        31: .init(primarySymbol: "tree.fill", accentSymbol: "arrow.down", colors: [.green, .brown, .gray]), // A towering cedar falls as a warning to Pharaoh
        32: .init(primarySymbol: "music.note", accentSymbol: "drop.fill", colors: [.gray, .blue, .purple]), // Laments over Pharaoh and fallen Egypt
        33: .init(primarySymbol: "eye.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .gray, .orange]), // The watchman's warning and news of Jerusalem's fall
        34: .init(primarySymbol: "pawprint.fill", accentSymbol: "heart.fill", colors: [.green, .blue, .teal]), // God seeks his sheep and promises a faithful shepherd
        35: .init(primarySymbol: "mountain.2.fill", accentSymbol: "scalemass.fill", colors: [.brown, .gray, .red]), // Mount Seir judged for hostility toward Israel
        36: .init(primarySymbol: "heart.fill", accentSymbol: "drop.fill", colors: [.blue, .green, .teal]), // Clean water, a new heart, and a new spirit
        37: .init(primarySymbol: "wind", accentSymbol: "person.3.fill", colors: [.gray, .blue, .green]), // Dry bones restored to life and two sticks joined
        38: .init(primarySymbol: "shield.fill", accentSymbol: "person.3.fill", colors: [.gray, .red, .blue]), // Gog's coalition attacks restored Israel
        39: .init(primarySymbol: "shield.fill", accentSymbol: "xmark", colors: [.gray, .blue, .green]), // Gog defeated and Israel gathered in mercy
        40: .init(primarySymbol: "ruler.fill", accentSymbol: "door.left.hand.open", colors: [.brown, .blue, .yellow]), // Measuring the vision's temple gates and courts
        41: .init(primarySymbol: "ruler.fill", accentSymbol: "tree.fill", colors: [.green, .brown, .blue]), // The sanctuary measured with palm-tree carvings
        42: .init(primarySymbol: "ruler.fill", accentSymbol: "person.fill", colors: [.brown, .blue, .purple]), // Priests' chambers and the boundary of the holy area
        43: .init(primarySymbol: "building.columns.fill", accentSymbol: "sun.max.fill", colors: [.yellow, .blue, .purple]), // God's glory returns from the east
        44: .init(primarySymbol: "door.left.hand.closed", accentSymbol: "person.fill", colors: [.brown, .blue, .purple]), // The closed east gate and rules for sanctuary service
        45: .init(primarySymbol: "map.fill", accentSymbol: "scalemass.fill", colors: [.green, .blue, .brown]), // Sacred land portions and honest measures
        46: .init(primarySymbol: "calendar", accentSymbol: "flame.fill", colors: [.orange, .blue, .brown]), // Worship, offerings, inheritance, and temple kitchens
        47: .init(primarySymbol: "water.waves", accentSymbol: "leaf.fill", colors: [.blue, .teal, .green]), // The temple's life-giving river and healing trees
        48: .init(primarySymbol: "building.2.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .yellow]) // Tribal portions and the city named The LORD is there
    ]
}
