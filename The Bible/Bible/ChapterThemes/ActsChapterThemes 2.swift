import SwiftUI

/// Chapter artwork used only on the verse-by-verse chapter opening pages.
/// Each symbol pair reflects a scene or theme in the corresponding chapter.
enum ActsChapterThemes {
    static func theme(for chapterNumber: Int) -> BookChapterTheme? {
        themes[chapterNumber]
    }

    private static let themes: [Int: BookChapterTheme] = [
        1: .init(primarySymbol: "cloud.fill", accentSymbol: "arrow.up", colors: [.blue, .teal, .yellow]), // Jesus ascends and promises power to witness
        2: .init(primarySymbol: "flame.fill", accentSymbol: "person.3.fill", colors: [.orange, .red, .yellow]), // The Holy Spirit fills believers at Pentecost
        3: .init(primarySymbol: "door.left.hand.open", accentSymbol: "figure.walk", colors: [.blue, .orange, .teal]), // The lame man healed at the temple gate
        4: .init(primarySymbol: "person.3.fill", accentSymbol: "gift.fill", colors: [.blue, .green, .orange]), // Bold witness, prayer, and shared possessions
        5: .init(primarySymbol: "lock.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .yellow]), // Ananias and Sapphira judged and the apostles freed
        6: .init(primarySymbol: "basket.fill", accentSymbol: "person.3.fill", colors: [.orange, .blue, .green]), // Seven chosen to serve and Stephen accused
        7: .init(primarySymbol: "eye.fill", accentSymbol: "cloud.fill", colors: [.gray, .blue, .yellow]), // Stephen sees Jesus in heaven and is martyred
        8: .init(primarySymbol: "drop.fill", accentSymbol: "text.book.closed.fill", colors: [.blue, .teal, .brown]), // Philip explains Scripture and baptizes the Ethiopian
        9: .init(primarySymbol: "sun.max.fill", accentSymbol: "figure.walk", colors: [.yellow, .blue, .purple]), // Saul meets Jesus on the Damascus road
        10: .init(primarySymbol: "person.3.fill", accentSymbol: "bird.fill", colors: [.blue, .green, .yellow]), // Peter's vision and the Spirit received by Cornelius's household
        11: .init(primarySymbol: "house.fill", accentSymbol: "person.3.fill", colors: [.blue, .green, .orange]), // Gentile faith explained and the church grows at Antioch
        12: .init(primarySymbol: "lock.fill", accentSymbol: "sparkles", colors: [.blue, .gray, .yellow]), // Peter freed from prison by an angel
        13: .init(primarySymbol: "map.fill", accentSymbol: "person.2.fill", colors: [.blue, .teal, .orange]), // Barnabas and Saul sent out to preach
        14: .init(primarySymbol: "figure.walk", accentSymbol: "bandage.fill", colors: [.brown, .blue, .orange]), // Healing, persecution, and churches strengthened
        15: .init(primarySymbol: "person.3.fill", accentSymbol: "checkmark.seal.fill", colors: [.blue, .purple, .green]), // The Jerusalem council welcomes Gentiles without circumcision
        16: .init(primarySymbol: "lock.fill", accentSymbol: "music.note", colors: [.indigo, .blue, .yellow]), // Paul and Silas sing in prison and the jailer believes
        17: .init(primarySymbol: "building.columns.fill", accentSymbol: "bubble.left.fill", colors: [.brown, .blue, .purple]), // Paul proclaims the unknown God at Athens
        18: .init(primarySymbol: "hammer.fill", accentSymbol: "person.2.fill", colors: [.brown, .blue, .teal]), // Paul works with Aquila and Priscilla at Corinth
        19: .init(primarySymbol: "text.book.closed.fill", accentSymbol: "flame.fill", colors: [.orange, .blue, .gray]), // Magic books burned and a riot erupts at Ephesus
        20: .init(primarySymbol: "moon.stars.fill", accentSymbol: "bubble.left.fill", colors: [.indigo, .blue, .orange]), // Eutychus revived and Paul bids the elders farewell
        21: .init(primarySymbol: "building.columns.fill", accentSymbol: "shield.fill", colors: [.gray, .blue, .brown]), // Paul seized in the temple and rescued by Roman troops
        22: .init(primarySymbol: "bubble.left.fill", accentSymbol: "person.fill", colors: [.blue, .purple, .brown]), // Paul recounts his conversion and declares Roman citizenship
        23: .init(primarySymbol: "shield.fill", accentSymbol: "arrow.right", colors: [.gray, .blue, .teal]), // Paul protected from a plot and sent to Caesarea
        24: .init(primarySymbol: "scalemass.fill", accentSymbol: "lock.fill", colors: [.gray, .blue, .purple]), // Paul's defense before Felix and prolonged custody
        25: .init(primarySymbol: "scalemass.fill", accentSymbol: "crown.fill", colors: [.purple, .blue, .gray]), // Paul appeals to Caesar before Festus
        26: .init(primarySymbol: "crown.fill", accentSymbol: "bubble.left.fill", colors: [.purple, .blue, .orange]), // Paul recounts his calling before Agrippa
        27: .init(primarySymbol: "sailboat.fill", accentSymbol: "water.waves", colors: [.blue, .gray, .orange]), // Storm and shipwreck on the voyage to Rome
        28: .init(primarySymbol: "house.fill", accentSymbol: "text.book.closed.fill", colors: [.brown, .blue, .green]) // Paul heals on Malta and preaches freely in Rome
    ]
}
