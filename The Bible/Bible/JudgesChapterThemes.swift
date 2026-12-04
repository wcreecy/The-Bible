import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JudgesChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "shield.fill", accentSymbol: "flag.fill", colors: [.orange, .red, .brown]), // Campaigns and incomplete conquest
        2: .init(primarySymbol: "arrow.trianglehead.2.clockwise.rotate.90", accentSymbol: "person.3.fill", colors: [.indigo, .purple, .gray]), // The recurring cycle of rebellion and deliverance
        3: .init(primarySymbol: "shield.fill", accentSymbol: "person.fill", colors: [.blue, .teal, .orange]), // Othniel, Ehud, and Shamgar deliver Israel
        4: .init(primarySymbol: "tent.fill", accentSymbol: "hammer.fill", colors: [.purple, .blue, .brown]), // Deborah, Barak, and Jael defeat Sisera
        5: .init(primarySymbol: "music.note", accentSymbol: "shield.fill", colors: [.yellow, .orange, .blue]), // Deborah and Barak's victory song
        6: .init(primarySymbol: "cloud.rain.fill", accentSymbol: "drop.fill", colors: [.blue, .teal, .gray]), // Gideon's fleece and the signs of dew
        7: .init(primarySymbol: "flame.fill", accentSymbol: "speaker.wave.2.fill", colors: [.orange, .yellow, .indigo]), // Gideon's three hundred with torches and trumpets
        8: .init(primarySymbol: "tshirt.fill", accentSymbol: "exclamationmark", colors: [.purple, .yellow, .gray]), // Gideon's ephod becomes a snare
        9: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.red, .purple, .gray]), // Abimelech's violent rise and downfall
        10: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .purple, .teal]), // Israel cries out and puts away its idols
        11: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.purple, .gray, .red]), // Jephthah's tragic vow
        12: .init(primarySymbol: "water.waves", accentSymbol: "bubble.left.fill", colors: [.blue, .gray, .teal]), // The Jordan crossings and the Shibboleth dispute
        13: .init(primarySymbol: "figure.child", accentSymbol: "sparkles", colors: [.yellow, .blue, .teal]), // Samson's birth announced
        14: .init(primarySymbol: "pawprint.fill", accentSymbol: "questionmark", colors: [.orange, .yellow, .brown]), // Samson's lion and wedding riddle
        15: .init(primarySymbol: "link", accentSymbol: "figure.strengthtraining.traditional", colors: [.brown, .orange, .blue]), // Samson breaks his bonds
        16: .init(primarySymbol: "building.columns.fill", accentSymbol: "arrow.down", colors: [.gray, .indigo, .red]), // Samson brings down Dagon's temple
        17: .init(primarySymbol: "house.fill", accentSymbol: "person.fill", colors: [.brown, .purple, .gray]), // Micah's household shrine and hired priest
        18: .init(primarySymbol: "map.fill", accentSymbol: "house.fill", colors: [.gray, .blue, .brown]), // Dan takes Laish and establishes its shrine
        19: .init(primarySymbol: "house.fill", accentSymbol: "exclamationmark", colors: [.gray, .indigo, .red]), // The atrocity at Gibeah
        20: .init(primarySymbol: "shield.fill", accentSymbol: "person.3.fill", colors: [.red, .gray, .indigo]), // Civil war against Benjamin
        21: .init(primarySymbol: "person.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .brown]) // Wives taken for Benjamin in a time without a king
    ]
}
