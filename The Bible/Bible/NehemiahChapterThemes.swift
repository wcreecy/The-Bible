import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum NehemiahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "drop.fill", colors: [.blue, .gray, .purple]), // The cupbearer mourns and prays for Jerusalem
        2: .init(primarySymbol: "moon.stars.fill", accentSymbol: "magnifyingglass", colors: [.indigo, .blue, .brown]), // Nehemiah inspects the walls by night
        3: .init(primarySymbol: "hammer.fill", accentSymbol: "person.3.fill", colors: [.brown, .orange, .blue]), // Families repair their sections of the wall
        4: .init(primarySymbol: "hammer.fill", accentSymbol: "shield.fill", colors: [.blue, .gray, .orange]), // Builders work while guards stand watch
        5: .init(primarySymbol: "scalemass.fill", accentSymbol: "heart.fill", colors: [.teal, .green, .orange]), // Nehemiah confronts exploitation of the poor
        6: .init(primarySymbol: "building.2.fill", accentSymbol: "checkmark", colors: [.green, .blue, .brown]), // The wall completed despite intimidation
        7: .init(primarySymbol: "list.bullet", accentSymbol: "door.left.hand.open", colors: [.brown, .blue, .teal]), // Gatekeepers appointed and the returnees' register found
        8: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "ear.fill", colors: [.blue, .teal, .yellow]), // Ezra reads the law and the people observe Tabernacles
        9: .init(primarySymbol: "hand.raised.fill", accentSymbol: "arrow.uturn.backward", colors: [.purple, .blue, .gray]), // Confession and remembrance of God's faithfulness
        10: .init(primarySymbol: "seal.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .purple, .yellow]), // A written covenant to obey and support worship
        11: .init(primarySymbol: "house.fill", accentSymbol: "person.3.fill", colors: [.brown, .green, .blue]), // Families settle Jerusalem and the surrounding towns
        12: .init(primarySymbol: "music.note", accentSymbol: "building.2.fill", colors: [.yellow, .orange, .blue]), // Singing processions dedicate the wall
        13: .init(primarySymbol: "building.columns.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .teal]) // Nehemiah reforms temple service and Sabbath observance
    ]
}
