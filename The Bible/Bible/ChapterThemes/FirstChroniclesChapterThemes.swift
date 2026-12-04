import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum FirstChroniclesChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "tree.fill", accentSymbol: "globe.americas.fill", colors: [.green, .brown, .blue]), // Family lines from Adam through the nations and Edom
        2: .init(primarySymbol: "tree.fill", accentSymbol: "star.fill", colors: [.green, .orange, .yellow]), // Judah's family line leads to David
        3: .init(primarySymbol: "tree.fill", accentSymbol: "crown.fill", colors: [.purple, .brown, .yellow]), // David's descendants and the royal line after exile
        4: .init(primarySymbol: "person.3.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .orange]), // Judah and Simeon's families and the prayer of Jabez
        5: .init(primarySymbol: "list.bullet", accentSymbol: "arrow.right", colors: [.gray, .blue, .brown]), // The eastern tribes and their exile
        6: .init(primarySymbol: "list.bullet", accentSymbol: "music.note", colors: [.purple, .blue, .yellow]), // Levites, priests, singers, and their towns
        7: .init(primarySymbol: "list.number", accentSymbol: "shield.fill", colors: [.blue, .teal, .green]), // Tribal genealogies and fighting men
        8: .init(primarySymbol: "tree.fill", accentSymbol: "person.fill", colors: [.brown, .purple, .blue]), // Benjamin's genealogy leading to Saul
        9: .init(primarySymbol: "door.left.hand.open", accentSymbol: "person.3.fill", colors: [.brown, .blue, .teal]), // Jerusalem's residents and gatekeepers
        10: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .purple]), // Saul's death on Mount Gilboa
        11: .init(primarySymbol: "crown.fill", accentSymbol: "building.2.fill", colors: [.yellow, .orange, .blue]), // David crowned and Jerusalem captured
        12: .init(primarySymbol: "shield.fill", accentSymbol: "person.3.fill", colors: [.blue, .teal, .orange]), // Warriors gather to support David
        13: .init(primarySymbol: "archivebox.fill", accentSymbol: "exclamationmark", colors: [.orange, .gray, .red]), // Uzza touches the ark during its transport
        14: .init(primarySymbol: "house.fill", accentSymbol: "shield.fill", colors: [.brown, .blue, .orange]), // David's palace and victories over the Philistines
        15: .init(primarySymbol: "archivebox.fill", accentSymbol: "music.note", colors: [.blue, .orange, .yellow]), // Levites carry the ark with music and rejoicing
        16: .init(primarySymbol: "tent.fill", accentSymbol: "music.note", colors: [.purple, .blue, .yellow]), // The ark placed in its tent with thanksgiving
        17: .init(primarySymbol: "house.fill", accentSymbol: "sparkles", colors: [.purple, .blue, .yellow]), // God promises David an everlasting house
        18: .init(primarySymbol: "shield.fill", accentSymbol: "scalemass.fill", colors: [.blue, .teal, .orange]), // David's victories and just rule
        19: .init(primarySymbol: "bubble.left.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .orange]), // Humiliated messengers and battles with Ammon and Syria
        20: .init(primarySymbol: "crown.fill", accentSymbol: "shield.fill", colors: [.orange, .purple, .gray]), // Rabbah captured and Philistine warriors defeated
        21: .init(primarySymbol: "list.number", accentSymbol: "flame.fill", colors: [.red, .orange, .brown]), // The census, plague, and altar at Ornan's threshing floor
        22: .init(primarySymbol: "hammer.fill", accentSymbol: "building.columns.fill", colors: [.brown, .orange, .yellow]), // David prepares materials for Solomon's temple
        23: .init(primarySymbol: "person.3.fill", accentSymbol: "building.columns.fill", colors: [.purple, .blue, .brown]), // Levites organized for temple service
        24: .init(primarySymbol: "calendar", accentSymbol: "person.fill", colors: [.blue, .purple, .yellow]), // Priests assigned to twenty-four divisions
        25: .init(primarySymbol: "music.note", accentSymbol: "person.3.fill", colors: [.purple, .pink, .yellow]), // Temple musicians assigned by family and division
        26: .init(primarySymbol: "door.left.hand.open", accentSymbol: "key.fill", colors: [.brown, .blue, .teal]), // Gatekeepers, treasurers, and officials
        27: .init(primarySymbol: "calendar", accentSymbol: "shield.fill", colors: [.blue, .gray, .orange]), // Monthly army divisions and royal administration
        28: .init(primarySymbol: "map.fill", accentSymbol: "building.columns.fill", colors: [.blue, .brown, .yellow]), // David entrusts the temple plans to Solomon
        29: .init(primarySymbol: "gift.fill", accentSymbol: "heart.fill", colors: [.pink, .orange, .yellow]) // Generous temple gifts and David's prayer of praise
    ]
}
