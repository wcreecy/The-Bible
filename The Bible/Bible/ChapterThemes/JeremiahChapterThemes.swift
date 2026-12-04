import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum JeremiahChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "leaf.fill", accentSymbol: "bubble.left.fill", colors: [.green, .blue, .purple]), // Jeremiah called and shown the almond branch
        2: .init(primarySymbol: "drop.fill", accentSymbol: "exclamationmark", colors: [.blue, .gray, .brown]), // Living water abandoned for broken cisterns
        3: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.uturn.backward", colors: [.blue, .green, .purple]), // Faithless Israel called to return
        4: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .blue]), // A destroyer approaches from the north
        5: .init(primarySymbol: "magnifyingglass", accentSymbol: "checkmark", colors: [.gray, .blue, .brown]), // Searching Jerusalem for an honest person
        6: .init(primarySymbol: "figure.walk", accentSymbol: "xmark", colors: [.gray, .blue, .orange]), // The ancient paths refused
        7: .init(primarySymbol: "door.left.hand.open", accentSymbol: "scalemass.fill", colors: [.brown, .gray, .blue]), // The temple gate sermon demands justice
        8: .init(primarySymbol: "bandage.fill", accentSymbol: "drop.fill", colors: [.blue, .gray, .purple]), // Is there no balm in Gilead
        9: .init(primarySymbol: "drop.fill", accentSymbol: "bubble.left.fill", colors: [.blue, .purple, .gray]), // Tears over deceit and boasting only in knowing God
        10: .init(primarySymbol: "hammer.fill", accentSymbol: "globe.americas.fill", colors: [.brown, .blue, .gray]), // Lifeless idols contrasted with the creator
        11: .init(primarySymbol: "seal.fill", accentSymbol: "exclamationmark", colors: [.purple, .gray, .red]), // The broken covenant and a plot against Jeremiah
        12: .init(primarySymbol: "scalemass.fill", accentSymbol: "questionmark", colors: [.gray, .blue, .purple]), // Why do the wicked prosper
        13: .init(primarySymbol: "tshirt.fill", accentSymbol: "exclamationmark", colors: [.brown, .gray, .orange]), // The ruined linen belt as a sign of Judah's pride
        14: .init(primarySymbol: "cloud.rain.fill", accentSymbol: "xmark", colors: [.brown, .gray, .blue]), // Drought and the false promise of peace
        15: .init(primarySymbol: "bubble.left.fill", accentSymbol: "shield.fill", colors: [.blue, .purple, .gray]), // Jeremiah laments and God promises protection
        16: .init(primarySymbol: "person.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .brown, .blue]), // Jeremiah abstains from marriage and gatherings as a sign
        17: .init(primarySymbol: "tree.fill", accentSymbol: "drop.fill", colors: [.green, .teal, .blue]), // Trusting God like a tree beside water
        18: .init(primarySymbol: "bowl.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .orange, .blue]), // The potter reshapes the clay
        19: .init(primarySymbol: "bowl.fill", accentSymbol: "exclamationmark", colors: [.brown, .red, .gray]), // The shattered jar signals Jerusalem's ruin
        20: .init(primarySymbol: "flame.fill", accentSymbol: "heart.fill", colors: [.red, .orange, .blue]), // The word burns within Jeremiah despite persecution
        21: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .red]), // Jerusalem must surrender to Babylon
        22: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.purple, .gray, .blue]), // Judah's royal house called to justice
        23: .init(primarySymbol: "leaf.fill", accentSymbol: "crown.fill", colors: [.green, .purple, .yellow]), // A righteous Branch from David amid faithless shepherds
        24: .init(primarySymbol: "basket.fill", accentSymbol: "leaf.fill", colors: [.green, .brown, .blue]), // The good and bad figs
        25: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "clock.fill", colors: [.gray, .purple, .red]), // Seventy years of servitude and the cup of wrath
        26: .init(primarySymbol: "building.columns.fill", accentSymbol: "scalemass.fill", colors: [.gray, .blue, .brown]), // Jeremiah tried and spared after preaching at the temple
        27: .init(primarySymbol: "link", accentSymbol: "tree.fill", colors: [.brown, .gray, .blue]), // The wooden yoke of submission to Babylon
        28: .init(primarySymbol: "link", accentSymbol: "exclamationmark", colors: [.gray, .red, .purple]), // Hananiah breaks the yoke and receives judgment
        29: .init(primarySymbol: "envelope.fill", accentSymbol: "house.fill", colors: [.brown, .blue, .green]), // A letter tells exiles to settle and seek the city's peace
        30: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .green]), // Restoration promises written and healing pledged
        31: .init(primarySymbol: "heart.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .purple, .yellow]), // The new covenant written on hearts
        32: .init(primarySymbol: "leaf.fill", accentSymbol: "seal.fill", colors: [.green, .brown, .blue]), // Jeremiah buys a field as a sign of restoration
        33: .init(primarySymbol: "building.2.fill", accentSymbol: "bandage.fill", colors: [.blue, .green, .yellow]), // Healing for Jerusalem and continuing covenant promises
        34: .init(primarySymbol: "link", accentSymbol: "arrow.uturn.backward", colors: [.gray, .red, .brown]), // Freed servants taken back into bondage
        35: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .blue, .gray]), // The Rechabites keep their ancestor's command
        36: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .brown]), // Jehoiakim burns the scroll and it is rewritten
        37: .init(primarySymbol: "lock.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .purple]), // Jeremiah imprisoned while warning the siege will resume
        38: .init(primarySymbol: "arrow.up", accentSymbol: "drop.fill", colors: [.brown, .blue, .teal]), // Ebed-melech rescues Jeremiah from the muddy cistern
        39: .init(primarySymbol: "building.2.fill", accentSymbol: "flame.fill", colors: [.red, .orange, .gray]), // Jerusalem falls while Jeremiah is spared
        40: .init(primarySymbol: "house.fill", accentSymbol: "leaf.fill", colors: [.green, .brown, .blue]), // Jeremiah stays with Gedaliah and the land yields harvest
        41: .init(primarySymbol: "person.3.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .brown]), // Gedaliah murdered and survivors prepare to flee
        42: .init(primarySymbol: "map.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .brown]), // The remnant told to remain in Judah
        43: .init(primarySymbol: "mountain.2.fill", accentSymbol: "crown.fill", colors: [.brown, .gray, .purple]), // Stones buried in Egypt mark Babylon's future throne
        44: .init(primarySymbol: "smoke.fill", accentSymbol: "xmark", colors: [.gray, .purple, .red]), // The Judeans in Egypt refuse to abandon idolatry
        45: .init(primarySymbol: "person.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .gray]), // Baruch told not to seek greatness and promised his life
        46: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.down", colors: [.red, .gray, .orange]), // Egypt's defeat and a promise of preservation for Israel
        47: .init(primarySymbol: "water.waves", accentSymbol: "exclamationmark", colors: [.blue, .gray, .red]), // Judgment overwhelms Philistia like a flood
        48: .init(primarySymbol: "crown.fill", accentSymbol: "arrow.down", colors: [.gray, .purple, .brown]), // Moab's pride judged with a final promise of restoration
        49: .init(primarySymbol: "map.fill", accentSymbol: "scalemass.fill", colors: [.gray, .orange, .blue]), // Judgments on Ammon, Edom, Damascus, Kedar, and Elam
        50: .init(primarySymbol: "building.2.fill", accentSymbol: "arrow.down", colors: [.gray, .red, .purple]), // Babylon will fall and the exiles are told to flee
        51: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "water.waves", colors: [.blue, .gray, .brown]), // A written prophecy sunk in the Euphrates
        52: .init(primarySymbol: "building.columns.fill", accentSymbol: "flame.fill", colors: [.gray, .red, .orange]) // Jerusalem's destruction and Jehoiachin's later release
    ]
}
