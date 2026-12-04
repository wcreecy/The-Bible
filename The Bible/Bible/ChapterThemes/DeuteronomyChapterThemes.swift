import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum DeuteronomyChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "bubble.left.fill", accentSymbol: "arrow.uturn.backward", colors: [.brown, .orange, .blue]), // Moses recalls leadership and the refusal to enter
        2: .init(primarySymbol: "figure.walk", accentSymbol: "shield.fill", colors: [.brown, .blue, .teal]), // Wilderness travels and victory over Sihon
        3: .init(primarySymbol: "mountain.2.fill", accentSymbol: "water.waves", colors: [.blue, .teal, .brown]), // Victory over Og and the land beyond the Jordan
        4: .init(primarySymbol: "ear.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .indigo, .orange]), // Hear the statutes and reject idols
        5: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "10.circle.fill", colors: [.brown, .orange, .yellow]), // The Ten Commandments repeated
        6: .init(primarySymbol: "heart.fill", accentSymbol: "figure.child", colors: [.red, .orange, .yellow]), // Love God and teach his words to your children
        7: .init(primarySymbol: "seal.fill", accentSymbol: "heart.fill", colors: [.purple, .orange, .green]), // Chosen in love and set apart
        8: .init(primarySymbol: "basket.fill", accentSymbol: "arrow.uturn.backward", colors: [.yellow, .brown, .green]), // Remember God's wilderness provision
        9: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "exclamationmark", colors: [.orange, .red, .gray]), // Remembering the broken covenant and golden calf
        10: .init(primarySymbol: "archivebox.fill", accentSymbol: "text.book.closed.fill", colors: [.brown, .blue, .yellow]), // The ark and replacement tablets
        11: .init(primarySymbol: "arrow.triangle.branch", accentSymbol: "heart.fill", colors: [.green, .orange, .blue]), // Love and obey: blessing and curse
        12: .init(primarySymbol: "house.fill", accentSymbol: "flame.fill", colors: [.purple, .orange, .yellow]), // Worship at the place God chooses
        13: .init(primarySymbol: "ear.fill", accentSymbol: "exclamationmark", colors: [.indigo, .purple, .red]), // Warnings against those who entice to idolatry
        14: .init(primarySymbol: "fish.fill", accentSymbol: "basket.fill", colors: [.teal, .green, .yellow]), // Clean food and tithes for those in need
        15: .init(primarySymbol: "hand.raised.fill", accentSymbol: "gift.fill", colors: [.green, .teal, .orange]), // Debt release and openhanded generosity
        16: .init(primarySymbol: "calendar", accentSymbol: "scalemass.fill", colors: [.yellow, .blue, .orange]), // Three festivals and just judges
        17: .init(primarySymbol: "crown.fill", accentSymbol: "text.book.closed.fill", colors: [.purple, .indigo, .yellow]), // A king subject to God's law
        18: .init(primarySymbol: "person.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .teal, .purple]), // The promised prophet like Moses
        19: .init(primarySymbol: "building.2.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .gray]), // Cities of refuge and honest testimony
        20: .init(primarySymbol: "shield.fill", accentSymbol: "leaf.fill", colors: [.gray, .green, .blue]), // Laws for warfare and preserving fruit trees
        21: .init(primarySymbol: "scalemass.fill", accentSymbol: "person.2.fill", colors: [.brown, .gray, .purple]), // Laws protecting life and family rights
        22: .init(primarySymbol: "house.fill", accentSymbol: "hand.raised.fill", colors: [.green, .blue, .orange]), // Care for neighbors and household safety
        23: .init(primarySymbol: "tent.fill", accentSymbol: "sparkles", colors: [.teal, .blue, .yellow]), // A clean camp and faithful vows
        24: .init(primarySymbol: "heart.fill", accentSymbol: "basket.fill", colors: [.pink, .green, .brown]), // Protection for vulnerable people and gleaning
        25: .init(primarySymbol: "scalemass.fill", accentSymbol: "checkmark", colors: [.brown, .blue, .teal]), // Honest weights and just treatment
        26: .init(primarySymbol: "basket.fill", accentSymbol: "leaf.fill", colors: [.yellow, .green, .orange]), // Firstfruits and remembrance of deliverance
        27: .init(primarySymbol: "mountain.2.fill", accentSymbol: "text.book.closed.fill", colors: [.brown, .green, .gray]), // The law written on stones at Mount Ebal
        28: .init(primarySymbol: "cloud.sun.fill", accentSymbol: "cloud.bolt.rain.fill", colors: [.green, .orange, .indigo]), // Blessings for obedience and curses for disobedience
        29: .init(primarySymbol: "seal.fill", accentSymbol: "person.3.fill", colors: [.purple, .blue, .orange]), // Covenant renewal on the plains of Moab
        30: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.triangle.branch", colors: [.green, .teal, .yellow]), // Return to God and choose life
        31: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "person.2.fill", colors: [.blue, .indigo, .orange]), // Joshua commissioned and the law entrusted
        32: .init(primarySymbol: "music.note", accentSymbol: "mountain.2.fill", colors: [.indigo, .blue, .brown]), // The Song of Moses
        33: .init(primarySymbol: "person.3.fill", accentSymbol: "hand.raised.fill", colors: [.yellow, .teal, .blue]), // Moses blesses the tribes
        34: .init(primarySymbol: "mountain.2.fill", accentSymbol: "sun.max.fill", colors: [.brown, .orange, .yellow]) // Moses views the land and dies on Mount Nebo
    ]
}
