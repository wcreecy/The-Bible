import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum SecondSamuelChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "music.note", accentSymbol: "drop.fill", colors: [.blue, .indigo, .gray]), // David's lament for Saul and Jonathan
        2: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.triangle.branch", colors: [.purple, .blue, .orange]), // David and Ishbosheth rule divided kingdoms
        3: .init(primarySymbol: "person.2.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .red]), // Abner's negotiations and murder by Joab
        4: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.gray, .red, .purple]), // Ishbosheth murdered and his killers judged
        5: .init(primarySymbol: "crown.fill", accentSymbol: "building.2.fill", colors: [.yellow, .orange, .blue]), // David becomes king of all Israel and takes Jerusalem
        6: .init(primarySymbol: "archivebox.fill", accentSymbol: "music.note", colors: [.blue, .orange, .yellow]), // David brings the ark to Jerusalem
        7: .init(primarySymbol: "house.fill", accentSymbol: "sparkles", colors: [.purple, .blue, .yellow]), // God promises David an enduring house
        8: .init(primarySymbol: "shield.fill", accentSymbol: "scalemass.fill", colors: [.blue, .teal, .orange]), // David's victories and just rule
        9: .init(primarySymbol: "fork.knife", accentSymbol: "heart.fill", colors: [.pink, .orange, .yellow]), // Mephibosheth welcomed at David's table
        10: .init(primarySymbol: "bubble.left.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .orange]), // Humiliated messengers and war with Ammon
        11: .init(primarySymbol: "crown.fill", accentSymbol: "exclamationmark", colors: [.red, .purple, .gray]), // David's sin against Bathsheba and Uriah
        12: .init(primarySymbol: "bubble.left.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .red]), // Nathan confronts David and David confesses
        13: .init(primarySymbol: "house.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .indigo]), // Amnon's violence against Tamar and Absalom's revenge
        14: .init(primarySymbol: "person.2.fill", accentSymbol: "arrow.uturn.backward", colors: [.purple, .blue, .orange]), // Absalom recalled from exile
        15: .init(primarySymbol: "crown.fill", accentSymbol: "figure.walk", colors: [.purple, .red, .gray]), // Absalom's conspiracy and David's flight
        16: .init(primarySymbol: "bubble.left.fill", accentSymbol: "figure.walk", colors: [.gray, .brown, .blue]), // Accusations and curses during David's flight
        17: .init(primarySymbol: "bubble.left.and.bubble.right.fill", accentSymbol: "water.waves", colors: [.blue, .teal, .gray]), // Hushai's counsel and David's crossing of the Jordan
        18: .init(primarySymbol: "tree.fill", accentSymbol: "drop.fill", colors: [.green, .gray, .blue]), // Absalom's death and David's grief
        19: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .orange, .purple]), // David returns as king
        20: .init(primarySymbol: "building.2.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .brown]), // A wise woman ends Sheba's revolt
        21: .init(primarySymbol: "shield.fill", accentSymbol: "person.3.fill", colors: [.gray, .red, .brown]), // Reckoning with Saul's bloodguilt and battles with Philistines
        22: .init(primarySymbol: "music.note", accentSymbol: "mountain.2.fill", colors: [.blue, .teal, .yellow]), // David praises the LORD his rock and deliverer
        23: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "shield.fill", colors: [.brown, .blue, .yellow]), // David's last words and his mighty men
        24: .init(primarySymbol: "list.number", accentSymbol: "flame.fill", colors: [.red, .orange, .brown]) // The census, plague, and altar at Araunah's threshing floor
    ]
}
