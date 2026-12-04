import SwiftUI

/// Psalm-specific artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects an image or theme in the corresponding psalm.
enum PsalmsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "tree.fill", accentSymbol: "drop.fill", colors: [.green, .teal, .blue]), // A tree planted beside streams of water
        2: .init(primarySymbol: "crown.fill", accentSymbol: "globe.americas.fill", colors: [.purple, .blue, .yellow]), // The nations and the LORD's anointed king
        3: .init(primarySymbol: "shield.fill", accentSymbol: "moon.stars.fill", colors: [.indigo, .blue, .teal]), // Resting safely while fleeing Absalom
        4: .init(primarySymbol: "moon.fill", accentSymbol: "heart.fill", colors: [.indigo, .purple, .blue]), // Lying down in peace
        5: .init(primarySymbol: "sun.max.fill", accentSymbol: "ear.fill", colors: [.yellow, .blue, .teal]), // Morning prayer for guidance
        6: .init(primarySymbol: "drop.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .gray, .purple]), // Tears and a plea for mercy
        7: .init(primarySymbol: "scalemass.fill", accentSymbol: "shield.fill", colors: [.blue, .purple, .gray]), // An appeal to the righteous judge
        8: .init(primarySymbol: "moon.stars.fill", accentSymbol: "globe.americas.fill", colors: [.indigo, .blue, .yellow]), // Wonder at the heavens and humanity's place
        9: .init(primarySymbol: "scalemass.fill", accentSymbol: "person.3.fill", colors: [.blue, .teal, .orange]), // God judges justly and remembers the oppressed
        10: .init(primarySymbol: "person.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .purple]), // A cry against oppression of the poor
        11: .init(primarySymbol: "eye.fill", accentSymbol: "shield.fill", colors: [.blue, .indigo, .gray]), // Trust in the LORD who sees and judges
        12: .init(primarySymbol: "bubble.left.fill", accentSymbol: "sparkles", colors: [.blue, .teal, .yellow]), // God's pure words amid human lies
        13: .init(primarySymbol: "clock.fill", accentSymbol: "music.note", colors: [.blue, .purple, .orange]), // How long, followed by trust and song
        14: .init(primarySymbol: "lightbulb.fill", accentSymbol: "xmark", colors: [.gray, .purple, .blue]), // The fool denies God and humanity is corrupt
        15: .init(primarySymbol: "mountain.2.fill", accentSymbol: "checkmark", colors: [.green, .blue, .brown]), // Who may dwell on God's holy hill
        16: .init(primarySymbol: "heart.fill", accentSymbol: "sun.max.fill", colors: [.orange, .yellow, .blue]), // Fullness of joy in God's presence
        17: .init(primarySymbol: "eye.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .gray]), // A plea for examination and protection
        18: .init(primarySymbol: "mountain.2.fill", accentSymbol: "shield.fill", colors: [.brown, .blue, .teal]), // The LORD is my rock and deliverer
        19: .init(primarySymbol: "sun.max.fill", accentSymbol: "text.book.closed.fill", colors: [.yellow, .blue, .orange]), // The heavens declare glory and the law gives light
        20: .init(primarySymbol: "crown.fill", accentSymbol: "hand.raised.fill", colors: [.purple, .blue, .yellow]), // Prayer for the king's help in trouble
        21: .init(primarySymbol: "crown.fill", accentSymbol: "heart.fill", colors: [.purple, .orange, .yellow]), // The king rejoices in God's strength
        22: .init(primarySymbol: "drop.fill", accentSymbol: "music.note", colors: [.blue, .gray, .orange]), // A cry of abandonment turns to praise
        23: .init(primarySymbol: "leaf.fill", accentSymbol: "water.waves", colors: [.green, .teal, .blue]), // The shepherd leads to green pastures and still waters
        24: .init(primarySymbol: "door.left.hand.open", accentSymbol: "crown.fill", colors: [.purple, .blue, .yellow]), // Lift up your heads, O gates, for the King of glory
        25: .init(primarySymbol: "map.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .brown]), // Prayer for guidance, teaching, and forgiveness
        26: .init(primarySymbol: "house.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .teal]), // Integrity and love for God's house
        27: .init(primarySymbol: "sun.max.fill", accentSymbol: "shield.fill", colors: [.yellow, .blue, .teal]), // The LORD is my light and salvation
        28: .init(primarySymbol: "mountain.2.fill", accentSymbol: "ear.fill", colors: [.blue, .gray, .teal]), // A cry to the rock who hears
        29: .init(primarySymbol: "cloud.bolt.rain.fill", accentSymbol: "water.waves", colors: [.blue, .indigo, .gray]), // The voice of the LORD thunders over waters
        30: .init(primarySymbol: "sun.max.fill", accentSymbol: "drop.fill", colors: [.orange, .yellow, .blue]), // Weeping at night and joy in the morning
        31: .init(primarySymbol: "hand.raised.fill", accentSymbol: "shield.fill", colors: [.blue, .purple, .teal]), // Into your hand I commit my spirit
        32: .init(primarySymbol: "heart.fill", accentSymbol: "checkmark.seal.fill", colors: [.green, .blue, .yellow]), // The blessing of confession and forgiveness
        33: .init(primarySymbol: "music.note", accentSymbol: "globe.americas.fill", colors: [.blue, .green, .yellow]), // Praise the maker of heaven who sees all people
        34: .init(primarySymbol: "fork.knife", accentSymbol: "heart.fill", colors: [.orange, .green, .yellow]), // Taste and see that the LORD is good
        35: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.up.right", colors: [.blue, .gray, .orange]), // A plea for God to contend with enemies
        36: .init(primarySymbol: "drop.fill", accentSymbol: "sun.max.fill", colors: [.blue, .teal, .yellow]), // The fountain of life and God's steadfast love
        37: .init(primarySymbol: "leaf.fill", accentSymbol: "hand.raised.fill", colors: [.green, .teal, .brown]), // Trust the LORD and do not fret over evildoers
        38: .init(primarySymbol: "bandage.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .purple]), // Suffering, confession, and a plea not to be forsaken
        39: .init(primarySymbol: "hourglass", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .brown]), // Awareness of life's brevity and hope in God
        40: .init(primarySymbol: "arrow.up", accentSymbol: "music.note", colors: [.brown, .blue, .yellow]), // Lifted from the pit with a new song
        41: .init(primarySymbol: "heart.fill", accentSymbol: "bandage.fill", colors: [.blue, .teal, .pink]), // Care for the poor and prayer amid betrayal
        42: .init(primarySymbol: "pawprint.fill", accentSymbol: "drop.fill", colors: [.brown, .blue, .teal]), // Longing for God like a deer for water
        43: .init(primarySymbol: "sun.max.fill", accentSymbol: "map.fill", colors: [.blue, .yellow, .teal]), // Send out your light and truth to lead me
        44: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.uturn.backward", colors: [.gray, .blue, .brown]), // Remembered victories and a cry for renewed help
        45: .init(primarySymbol: "crown.fill", accentSymbol: "person.2.fill", colors: [.purple, .pink, .yellow]), // The royal wedding song
        46: .init(primarySymbol: "mountain.2.fill", accentSymbol: "water.waves", colors: [.blue, .teal, .gray]), // God is refuge amid shaking earth and roaring waters
        47: .init(primarySymbol: "hand.raised.fill", accentSymbol: "crown.fill", colors: [.yellow, .orange, .purple]), // Clap and shout to the king of all the earth
        48: .init(primarySymbol: "building.2.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .brown]), // Zion, the city God protects
        49: .init(primarySymbol: "scalemass.fill", accentSymbol: "hourglass", colors: [.gray, .brown, .yellow]), // Wealth cannot ransom a life
        50: .init(primarySymbol: "flame.fill", accentSymbol: "scalemass.fill", colors: [.red, .orange, .blue]), // God calls his people to thanksgiving and judgment
        51: .init(primarySymbol: "heart.fill", accentSymbol: "sparkles", colors: [.blue, .teal, .yellow]), // Create in me a clean heart
        52: .init(primarySymbol: "tree.fill", accentSymbol: "heart.fill", colors: [.green, .teal, .brown]), // Trusting God's mercy like a green olive tree
        53: .init(primarySymbol: "lightbulb.fill", accentSymbol: "exclamationmark", colors: [.gray, .purple, .blue]), // Human corruption and longing for salvation from Zion
        54: .init(primarySymbol: "shield.fill", accentSymbol: "gift.fill", colors: [.blue, .teal, .orange]), // God my helper and a promised freewill offering
        55: .init(primarySymbol: "bird.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .purple]), // Betrayal and longing for the wings of a dove
        56: .init(primarySymbol: "drop.fill", accentSymbol: "archivebox.fill", colors: [.blue, .purple, .teal]), // God keeps count of my tears
        57: .init(primarySymbol: "mountain.2.fill", accentSymbol: "music.note", colors: [.brown, .blue, .yellow]), // Refuge in the cave and praise among the nations
        58: .init(primarySymbol: "scalemass.fill", accentSymbol: "crown.fill", colors: [.gray, .red, .purple]), // Judgment against unjust rulers
        59: .init(primarySymbol: "building.2.fill", accentSymbol: "music.note", colors: [.blue, .gray, .orange]), // God is a fortress amid lurking enemies
        60: .init(primarySymbol: "flag.fill", accentSymbol: "shield.fill", colors: [.blue, .orange, .gray]), // A banner and a plea for help after defeat
        61: .init(primarySymbol: "mountain.2.fill", accentSymbol: "arrow.up", colors: [.brown, .blue, .teal]), // Lead me to the rock higher than I
        62: .init(primarySymbol: "hourglass", accentSymbol: "shield.fill", colors: [.blue, .gray, .teal]), // Waiting on God alone
        63: .init(primarySymbol: "drop.fill", accentSymbol: "moon.stars.fill", colors: [.brown, .blue, .indigo]), // Thirsting for God in the wilderness and remembering at night
        64: .init(primarySymbol: "bubble.left.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .purple]), // Protection from secret plots and bitter words
        65: .init(primarySymbol: "cloud.rain.fill", accentSymbol: "leaf.fill", colors: [.blue, .green, .yellow]), // God waters the earth with abundance
        66: .init(primarySymbol: "globe.americas.fill", accentSymbol: "music.note", colors: [.blue, .teal, .orange]), // All the earth praises God's mighty works
        67: .init(primarySymbol: "sun.max.fill", accentSymbol: "globe.americas.fill", colors: [.yellow, .green, .blue]), // Bless us so all nations know your ways
        68: .init(primarySymbol: "person.3.fill", accentSymbol: "house.fill", colors: [.blue, .teal, .purple]), // God cares for the fatherless and widows
        69: .init(primarySymbol: "water.waves", accentSymbol: "hand.raised.fill", colors: [.blue, .indigo, .gray]), // Save me from the deep waters
        70: .init(primarySymbol: "clock.fill", accentSymbol: "hand.raised.fill", colors: [.gray, .blue, .orange]), // Make haste to help the poor and needy
        71: .init(primarySymbol: "person.fill", accentSymbol: "clock.fill", colors: [.brown, .blue, .teal]), // Trust from youth to old age
        72: .init(primarySymbol: "crown.fill", accentSymbol: "scalemass.fill", colors: [.purple, .blue, .yellow]), // A king who gives justice to the poor
        73: .init(primarySymbol: "building.columns.fill", accentSymbol: "eye.fill", colors: [.purple, .blue, .gray]), // Understanding the wicked's end in God's sanctuary
        74: .init(primarySymbol: "building.columns.fill", accentSymbol: "exclamationmark", colors: [.gray, .red, .blue]), // A lament over the ruined sanctuary
        75: .init(primarySymbol: "scalemass.fill", accentSymbol: "arrow.up", colors: [.blue, .purple, .orange]), // God judges and lifts up whom he chooses
        76: .init(primarySymbol: "shield.fill", accentSymbol: "xmark", colors: [.blue, .gray, .purple]), // God breaks the weapons of war in Zion
        77: .init(primarySymbol: "water.waves", accentSymbol: "arrow.uturn.backward", colors: [.blue, .teal, .gray]), // Remembering God's path through the sea
        78: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "figure.child", colors: [.brown, .orange, .blue]), // Tell the next generation of provision and rebellion
        79: .init(primarySymbol: "building.2.fill", accentSymbol: "drop.fill", colors: [.gray, .blue, .red]), // Jerusalem laid waste and a plea for forgiveness
        80: .init(primarySymbol: "leaf.fill", accentSymbol: "arrow.uturn.backward", colors: [.green, .blue, .brown]), // Restore the vine brought out of Egypt
        81: .init(primarySymbol: "music.note", accentSymbol: "calendar", colors: [.purple, .orange, .yellow]), // Festival praise and the call to listen
        82: .init(primarySymbol: "scalemass.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .gray, .teal]), // Defend the poor and fatherless
        83: .init(primarySymbol: "person.3.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .orange]), // Prayer against nations conspiring to destroy Israel
        84: .init(primarySymbol: "house.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .yellow]), // Longing for God's courts
        85: .init(primarySymbol: "heart.fill", accentSymbol: "link", colors: [.green, .blue, .pink]), // Mercy and truth meet in restoration
        86: .init(primarySymbol: "ear.fill", accentSymbol: "heart.fill", colors: [.blue, .purple, .teal]), // A gracious God teaches the needy
        87: .init(primarySymbol: "building.2.fill", accentSymbol: "music.note", colors: [.blue, .teal, .orange]), // Zion beloved by God and celebrated by singers
        88: .init(primarySymbol: "moon.fill", accentSymbol: "drop.fill", colors: [.indigo, .gray, .blue]), // A lament ending in darkness
        89: .init(primarySymbol: "crown.fill", accentSymbol: "seal.fill", colors: [.purple, .blue, .gray]), // David's covenant and a lament for the rejected king
        90: .init(primarySymbol: "hourglass", accentSymbol: "house.fill", colors: [.brown, .blue, .gray]), // Teach us to number our days
        91: .init(primarySymbol: "bird.fill", accentSymbol: "shield.fill", colors: [.blue, .teal, .yellow]), // Shelter beneath God's wings
        92: .init(primarySymbol: "tree.fill", accentSymbol: "sun.max.fill", colors: [.green, .yellow, .orange]), // The righteous flourish like palm trees
        93: .init(primarySymbol: "crown.fill", accentSymbol: "water.waves", colors: [.blue, .indigo, .yellow]), // The LORD reigns above the mighty seas
        94: .init(primarySymbol: "scalemass.fill", accentSymbol: "heart.fill", colors: [.gray, .blue, .teal]), // God supports those crushed by unjust rulers
        95: .init(primarySymbol: "music.note", accentSymbol: "ear.fill", colors: [.yellow, .blue, .orange]), // Worship and do not harden your hearts
        96: .init(primarySymbol: "music.note", accentSymbol: "map.fill", colors: [.green, .blue, .yellow]), // Sing a new song and declare God's glory among nations
        97: .init(primarySymbol: "crown.fill", accentSymbol: "flame.fill", colors: [.purple, .orange, .gray]), // The LORD reigns with fire before him
        98: .init(primarySymbol: "water.waves", accentSymbol: "music.note", colors: [.blue, .teal, .yellow]), // Seas and rivers join creation's new song
        99: .init(primarySymbol: "crown.fill", accentSymbol: "mountain.2.fill", colors: [.purple, .blue, .brown]), // Worship the holy king at his holy hill
        100: .init(primarySymbol: "door.left.hand.open", accentSymbol: "music.note", colors: [.yellow, .green, .blue]), // Enter his gates with thanksgiving
        101: .init(primarySymbol: "house.fill", accentSymbol: "checkmark", colors: [.blue, .teal, .brown]), // David vows to govern his household with integrity
        102: .init(primarySymbol: "building.2.fill", accentSymbol: "hourglass", colors: [.gray, .blue, .teal]), // An afflicted prayer and hope for Zion's restoration
        103: .init(primarySymbol: "heart.fill", accentSymbol: "bandage.fill", colors: [.pink, .blue, .yellow]), // Bless the LORD who forgives, heals, and shows mercy
        104: .init(primarySymbol: "globe.americas.fill", accentSymbol: "leaf.fill", colors: [.green, .blue, .yellow]), // The creator provides for every living thing
        105: .init(primarySymbol: "seal.fill", accentSymbol: "figure.walk", colors: [.brown, .blue, .orange]), // God keeps his covenant from Abraham to the exodus
        106: .init(primarySymbol: "person.3.fill", accentSymbol: "arrow.uturn.backward", colors: [.gray, .blue, .green]), // Confession of Israel's rebellion and God's repeated mercy
        107: .init(primarySymbol: "sailboat.fill", accentSymbol: "hand.raised.fill", colors: [.blue, .teal, .orange]), // The redeemed thank God for rescue from distress
        108: .init(primarySymbol: "music.note", accentSymbol: "flag.fill", colors: [.blue, .purple, .orange]), // Praise among the nations and trust for victory
        109: .init(primarySymbol: "bubble.left.fill", accentSymbol: "scalemass.fill", colors: [.gray, .purple, .red]), // A plea for judgment against hateful accusers
        110: .init(primarySymbol: "crown.fill", accentSymbol: "person.fill", colors: [.purple, .blue, .yellow]), // The enthroned Lord and priest after Melchizedek
        111: .init(primarySymbol: "lightbulb.fill", accentSymbol: "seal.fill", colors: [.yellow, .blue, .teal]), // God's works and the wisdom of fearing him
        112: .init(primarySymbol: "gift.fill", accentSymbol: "shield.fill", colors: [.green, .blue, .yellow]), // The generous righteous person stands unafraid
        113: .init(primarySymbol: "arrow.up", accentSymbol: "figure.child", colors: [.yellow, .blue, .pink]), // God raises the poor and gives the childless a home
        114: .init(primarySymbol: "water.waves", accentSymbol: "mountain.2.fill", colors: [.blue, .brown, .teal]), // The sea flees and the mountains skip at the exodus
        115: .init(primarySymbol: "hand.raised.fill", accentSymbol: "xmark", colors: [.blue, .gray, .purple]), // Glory to God rather than lifeless idols
        116: .init(primarySymbol: "cup.and.saucer.fill", accentSymbol: "heart.fill", colors: [.purple, .blue, .orange]), // The cup of salvation and vows of thanksgiving
        117: .init(primarySymbol: "globe.americas.fill", accentSymbol: "heart.fill", colors: [.blue, .green, .yellow]), // All nations praise God's enduring faithfulness
        118: .init(primarySymbol: "building.2.fill", accentSymbol: "checkmark.seal.fill", colors: [.brown, .blue, .yellow]), // The rejected stone becomes the cornerstone
        119: .init(primarySymbol: "lightbulb.fill", accentSymbol: "text.book.closed.fill", colors: [.yellow, .blue, .brown]), // God's word is a lamp to my feet
        120: .init(primarySymbol: "bubble.left.fill", accentSymbol: "exclamationmark", colors: [.gray, .blue, .purple]), // A plea for rescue from deceitful speech
        121: .init(primarySymbol: "mountain.2.fill", accentSymbol: "eye.fill", colors: [.blue, .teal, .brown]), // Help from the maker who watches over Israel
        122: .init(primarySymbol: "building.2.fill", accentSymbol: "heart.fill", colors: [.blue, .teal, .orange]), // Pray for the peace of Jerusalem
        123: .init(primarySymbol: "eye.fill", accentSymbol: "heart.fill", colors: [.blue, .purple, .teal]), // Looking to the LORD for mercy
        124: .init(primarySymbol: "bird.fill", accentSymbol: "link", colors: [.blue, .teal, .gray]), // Escape like a bird from the fowler's snare
        125: .init(primarySymbol: "mountain.2.fill", accentSymbol: "shield.fill", colors: [.green, .blue, .brown]), // The LORD surrounds his people like mountains
        126: .init(primarySymbol: "leaf.fill", accentSymbol: "drop.fill", colors: [.green, .blue, .yellow]), // Sowing in tears and reaping with joy
        127: .init(primarySymbol: "house.fill", accentSymbol: "figure.child", colors: [.brown, .orange, .blue]), // Unless the LORD builds the house
        128: .init(primarySymbol: "person.3.fill", accentSymbol: "leaf.fill", colors: [.green, .orange, .yellow]), // Blessings of work and family for those who fear God
        129: .init(primarySymbol: "leaf.fill", accentSymbol: "xmark", colors: [.gray, .brown, .green]), // Zion's enemies wither like grass on rooftops
        130: .init(primarySymbol: "sun.max.fill", accentSymbol: "hourglass", colors: [.blue, .orange, .yellow]), // Waiting for the LORD more than watchmen for morning
        131: .init(primarySymbol: "figure.child", accentSymbol: "heart.fill", colors: [.pink, .blue, .teal]), // A quiet soul like a weaned child
        132: .init(primarySymbol: "tent.fill", accentSymbol: "crown.fill", colors: [.purple, .blue, .brown]), // David's vow and God's choice of Zion
        133: .init(primarySymbol: "person.2.fill", accentSymbol: "drop.fill", colors: [.blue, .teal, .yellow]), // Unity like precious oil and the dew of Hermon
        134: .init(primarySymbol: "moon.stars.fill", accentSymbol: "hand.raised.fill", colors: [.indigo, .blue, .yellow]), // Servants bless the LORD in his house at night
        135: .init(primarySymbol: "music.note", accentSymbol: "xmark", colors: [.blue, .purple, .gray]), // Praise the living God above powerless idols
        136: .init(primarySymbol: "heart.fill", accentSymbol: "arrow.clockwise", colors: [.orange, .blue, .green]), // His mercy endures forever
        137: .init(primarySymbol: "water.waves", accentSymbol: "drop.fill", colors: [.blue, .gray, .indigo]), // Weeping beside Babylon's rivers
        138: .init(primarySymbol: "crown.fill", accentSymbol: "music.note", colors: [.purple, .blue, .yellow]), // Kings join in praise to the God who hears the lowly
        139: .init(primarySymbol: "eye.fill", accentSymbol: "figure.child", colors: [.blue, .purple, .pink]), // Known completely and formed in the womb
        140: .init(primarySymbol: "shield.fill", accentSymbol: "bubble.left.fill", colors: [.gray, .blue, .teal]), // Protection from violent and slanderous enemies
        141: .init(primarySymbol: "smoke.fill", accentSymbol: "bubble.left.fill", colors: [.purple, .blue, .gray]), // Prayer rises like incense and lips are guarded
        142: .init(primarySymbol: "mountain.2.fill", accentSymbol: "hand.raised.fill", colors: [.brown, .gray, .blue]), // David's prayer for refuge in a cave
        143: .init(primarySymbol: "hand.raised.fill", accentSymbol: "map.fill", colors: [.blue, .teal, .gray]), // A prayer to be taught and led
        144: .init(primarySymbol: "shield.fill", accentSymbol: "sun.max.fill", colors: [.blue, .orange, .green]), // Prepared for battle and blessed with peace
        145: .init(primarySymbol: "crown.fill", accentSymbol: "leaf.fill", colors: [.purple, .green, .yellow]), // Praise for God's gracious and everlasting kingdom
        146: .init(primarySymbol: "person.3.fill", accentSymbol: "basket.fill", colors: [.blue, .teal, .orange]), // Trust the LORD who upholds the oppressed and feeds the hungry
        147: .init(primarySymbol: "star.fill", accentSymbol: "bandage.fill", colors: [.blue, .indigo, .yellow]), // The healer of broken hearts counts the stars
        148: .init(primarySymbol: "globe.americas.fill", accentSymbol: "star.fill", colors: [.blue, .green, .yellow]), // All heaven and earth called to praise
        149: .init(primarySymbol: "music.note", accentSymbol: "scalemass.fill", colors: [.purple, .blue, .orange]), // A new song and the honor of executing judgment
        150: .init(primarySymbol: "music.note", accentSymbol: "speaker.wave.2.fill", colors: [.yellow, .orange, .purple]) // Everything that breathes praises with instruments
    ]
}
