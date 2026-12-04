import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JoshuaChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "shield.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .indigo, .teal]), // Joshua commissioned to lead with courage and obedience
        2: .init(primarySymbol: "house.fill", accentSymbol: "binoculars.fill", colors: [.brown, .red, .teal]), // Rahab shelters the spies
        3: .init(primarySymbol: "water.waves", accentSymbol: "archivebox.fill", colors: [.blue, .cyan, .teal]), // Following the ark across the Jordan
        4: .init(primarySymbol: "mountain.2.fill", accentSymbol: "12.circle.fill", colors: [.brown, .blue, .gray]), // Twelve memorial stones from the Jordan
        5: .init(primarySymbol: "shield.fill", accentSymbol: "sparkles", colors: [.blue, .orange, .yellow]), // Joshua meets the commander of the LORD's army
        6: .init(primarySymbol: "building.2.fill", accentSymbol: "speaker.wave.2.fill", colors: [.orange, .brown, .yellow]), // Jericho's walls fall at the shout
        7: .init(primarySymbol: "gift.fill", accentSymbol: "exclamationmark", colors: [.red, .gray, .brown]), // Achan's forbidden plunder and defeat at Ai
        8: .init(primarySymbol: "mountain.2.fill", accentSymbol: "text.book.closed.fill", colors: [.brown, .green, .blue]), // Victory at Ai and the law read on Mount Ebal
        9: .init(primarySymbol: "seal.fill", accentSymbol: "drop.fill", colors: [.brown, .teal, .gray]), // The Gibeonite treaty and service as water carriers
        10: .init(primarySymbol: "sun.max.fill", accentSymbol: "shield.fill", colors: [.yellow, .orange, .blue]), // The sun stands still during Joshua's battle
        11: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.up", colors: [.blue, .indigo, .green]), // Victory over the northern coalition
        12: .init(primarySymbol: "list.number", accentSymbol: "crown.fill", colors: [.purple, .orange, .brown]), // The defeated kings listed
        13: .init(primarySymbol: "map.fill", accentSymbol: "water.waves", colors: [.green, .blue, .brown]), // Land remaining and the eastern inheritance
        14: .init(primarySymbol: "mountain.2.fill", accentSymbol: "person.fill", colors: [.brown, .orange, .green]), // Caleb receives Hebron
        15: .init(primarySymbol: "map.fill", accentSymbol: "flag.fill", colors: [.orange, .brown, .yellow]), // Judah's borders and towns
        16: .init(primarySymbol: "map.fill", accentSymbol: "leaf.fill", colors: [.green, .teal, .blue]), // Ephraim's inheritance
        17: .init(primarySymbol: "tree.fill", accentSymbol: "person.2.fill", colors: [.green, .brown, .teal]), // Manasseh's inheritance and clearing the forest
        18: .init(primarySymbol: "tent.fill", accentSymbol: "map.fill", colors: [.blue, .teal, .green]), // Shiloh and the survey of the remaining land
        19: .init(primarySymbol: "map.fill", accentSymbol: "house.fill", colors: [.green, .orange, .blue]), // The remaining allotments and Joshua's town
        20: .init(primarySymbol: "building.2.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .gray]), // Six cities of refuge
        21: .init(primarySymbol: "building.2.fill", accentSymbol: "leaf.fill", colors: [.green, .teal, .yellow]), // Levite cities and pasturelands
        22: .init(primarySymbol: "flame.fill", accentSymbol: "water.waves", colors: [.orange, .blue, .brown]), // The altar at the Jordan as a witness
        23: .init(primarySymbol: "heart.fill", accentSymbol: "link", colors: [.blue, .teal, .orange]), // Joshua urges Israel to hold fast to the LORD
        24: .init(primarySymbol: "house.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .orange, .green]) // Choose whom to serve and renew the covenant
    ]
}
