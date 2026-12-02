import SwiftUI

// The prayer scenes and their light, shared by the app's prayer screen and the Guided Prayer
// widget, so both show the same scene at the same time. Only the data lives here; each draws
// its own views (see `PrayerSceneBackground` and `GuidedPrayerWidgetScene`).

/// Night scenes for the prayer screen, drawn in code so they add nothing to the app's size.
/// Each shares the same starry sky and differs in what sits along the bottom.
enum PrayerScene: String, CaseIterable, Identifiable {
    /// Dunes and a tent: "Look now toward heaven, and tell the stars." (Genesis 15:5)
    case dunes
    /// Rolling hills and an olive tree: "I will lift up mine eyes unto the hills." (Psalm 121:1)
    case hills
    /// A calm sea under a crescent moon, like Galilee at night.
    case water

    var id: String { rawValue }

    /// The scene for a day: one landscape from dawn through night, then the next one the
    /// following day, in turn. A day starts at dawn (5 AM), so praying after midnight still
    /// shows that evening's scene.
    static func forDay(of date: Date, calendar: Calendar = .current) -> PrayerScene {
        let shifted = calendar.date(byAdding: .hour, value: -dayStartHour, to: date) ?? date
        let day = localDayNumber(shifted, calendar: calendar)
        return allCases[((day % allCases.count) + allCases.count) % allCases.count]
    }

    /// The hour a scene's day begins, matching the start of dawn.
    static let dayStartHour = 5

    /// Where the moon hangs, as a fraction of the screen. The water scene's moonlit path
    /// lines up beneath it.
    static let moonPosition = UnitPoint(x: 0.72, y: 0.2)

    static let moonColor = Color(red: 0.98, green: 0.96, blue: 0.86)

    /// Days since a fixed date in the calendar's time zone, so a day's scene and verse don't
    /// change partway through the day.
    nonisolated static func localDayNumber(_ date: Date, calendar: Calendar) -> Int {
        let reference = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? .distantPast
        return calendar.dateComponents([.day], from: reference, to: calendar.startOfDay(for: date)).day ?? 0
    }
}

/// The light a scene is drawn in, from the hour: dawn 5–8, day 8–5, dusk 5–8, night after.
enum PrayerTimeOfDay: String, CaseIterable, Identifiable {
    case dawn
    case day
    case dusk
    case night

    var id: String { rawValue }

    /// The next time the light changes, which is also when a new day's scene begins.
    static func nextChange(after date: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        return (0...1)
            .compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .flatMap { day in [5, 8, 17, 20].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) } }
            .first { $0 > date }
    }

    static func at(_ date: Date, calendar: Calendar = .current) -> PrayerTimeOfDay {
        switch calendar.component(.hour, from: date) {
        case 5..<8: .dawn
        case 8..<17: .day
        case 17..<20: .dusk
        default: .night
        }
    }

    /// The sky, top to bottom.
    var skyColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.06, green: 0.08, blue: 0.22),
            Color(red: 0.30, green: 0.26, blue: 0.46),
            Color(red: 0.78, green: 0.48, blue: 0.50),
            Color(red: 0.96, green: 0.72, blue: 0.50)
        ]
        case .day: [
            Color(red: 0.13, green: 0.28, blue: 0.52),
            Color(red: 0.26, green: 0.46, blue: 0.68),
            Color(red: 0.50, green: 0.66, blue: 0.80)
        ]
        case .dusk: [
            Color(red: 0.08, green: 0.07, blue: 0.24),
            Color(red: 0.36, green: 0.20, blue: 0.44),
            Color(red: 0.84, green: 0.40, blue: 0.38),
            Color(red: 0.97, green: 0.60, blue: 0.34)
        ]
        case .night: [
            Color(red: 0.01, green: 0.02, blue: 0.07),
            Color(red: 0.04, green: 0.07, blue: 0.16),
            Color(red: 0.10, green: 0.14, blue: 0.26)
        ]
        }
    }

    /// How bright the stars are: all of them at night, the first few at dusk, the last few at dawn.
    var starBrightness: Double {
        switch self {
        case .dawn: 0.3
        case .day: 0
        case .dusk: 0.4
        case .night: 1
        }
    }

    /// The light rising from the horizon.
    var horizonGlow: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.82, blue: 0.6).opacity(0.35)
        case .day: Color.white.opacity(0.18)
        case .dusk: Color(red: 1, green: 0.62, blue: 0.4).opacity(0.35)
        case .night: Color(red: 0.45, green: 0.55, blue: 0.8).opacity(0.28)
        }
    }

    /// The sun's place as a fraction of the screen; nil at night, when the moon is out.
    var sunPosition: UnitPoint? {
        switch self {
        case .dawn: UnitPoint(x: 0.28, y: 0.76)
        // High, but below the top buttons and clear of the text.
        case .day: UnitPoint(x: 0.74, y: 0.17)
        case .dusk: UnitPoint(x: 0.72, y: 0.76)
        case .night: nil
        }
    }

    /// The sun, or the moon at night.
    var celestialColor: Color {
        self == .night ? PrayerScene.moonColor : sunColor
    }

    var sunColor: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.86, blue: 0.62)
        case .day: Color(red: 1, green: 0.98, blue: 0.9)
        case .dusk: Color(red: 1, green: 0.7, blue: 0.42)
        case .night: .clear
        }
    }

    /// Far, middle, and near dunes.
    var duneColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.44, green: 0.30, blue: 0.38),
            Color(red: 0.28, green: 0.19, blue: 0.29),
            Color(red: 0.13, green: 0.09, blue: 0.17)
        ]
        case .day: [
            Color(red: 0.70, green: 0.56, blue: 0.42),
            Color(red: 0.58, green: 0.44, blue: 0.32),
            Color(red: 0.42, green: 0.31, blue: 0.23)
        ]
        case .dusk: [
            Color(red: 0.40, green: 0.22, blue: 0.32),
            Color(red: 0.24, green: 0.13, blue: 0.24),
            Color(red: 0.10, green: 0.06, blue: 0.14)
        ]
        case .night: [
            Color(red: 0.17, green: 0.15, blue: 0.29),
            Color(red: 0.11, green: 0.10, blue: 0.20),
            Color(red: 0.05, green: 0.05, blue: 0.11)
        ]
        }
    }

    /// Far, middle, and near hills.
    var hillColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.40, green: 0.36, blue: 0.48),
            Color(red: 0.24, green: 0.23, blue: 0.34),
            Color(red: 0.11, green: 0.11, blue: 0.18)
        ]
        case .day: [
            Color(red: 0.42, green: 0.55, blue: 0.47),
            Color(red: 0.30, green: 0.43, blue: 0.34),
            Color(red: 0.19, green: 0.30, blue: 0.22)
        ]
        case .dusk: [
            Color(red: 0.38, green: 0.24, blue: 0.38),
            Color(red: 0.22, green: 0.14, blue: 0.26),
            Color(red: 0.10, green: 0.06, blue: 0.14)
        ]
        case .night: [
            Color(red: 0.15, green: 0.22, blue: 0.32),
            Color(red: 0.08, green: 0.12, blue: 0.19),
            Color(red: 0.04, green: 0.06, blue: 0.11)
        ]
        }
    }

    var oliveTreeColor: Color {
        switch self {
        case .dawn: Color(red: 0.13, green: 0.13, blue: 0.20)
        case .day: Color(red: 0.16, green: 0.24, blue: 0.17)
        case .dusk: Color(red: 0.12, green: 0.07, blue: 0.15)
        case .night: Color(red: 0.06, green: 0.09, blue: 0.15)
        }
    }

    /// How thick the mist between the hills is; heaviest in the morning.
    var mistOpacity: Double {
        switch self {
        case .dawn: 0.16
        case .day: 0.08
        case .dusk: 0.08
        case .night: 0.07
        }
    }

    var shoreColor: Color {
        switch self {
        case .dawn: Color(red: 0.22, green: 0.18, blue: 0.30)
        case .day: Color(red: 0.24, green: 0.35, blue: 0.40)
        case .dusk: Color(red: 0.20, green: 0.10, blue: 0.22)
        case .night: Color(red: 0.07, green: 0.10, blue: 0.18)
        }
    }

    /// The sea, from the horizon toward the viewer.
    var seaColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.58, green: 0.42, blue: 0.48), Color(red: 0.13, green: 0.11, blue: 0.23)]
        case .day: [Color(red: 0.24, green: 0.43, blue: 0.59), Color(red: 0.10, green: 0.21, blue: 0.35)]
        case .dusk: [Color(red: 0.66, green: 0.36, blue: 0.36), Color(red: 0.12, green: 0.06, blue: 0.18)]
        case .night: [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.02, green: 0.03, blue: 0.08)]
        }
    }

    /// The color of the light's path across the water.
    var glintColor: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.86, blue: 0.66)
        case .day: .white
        case .dusk: Color(red: 1, green: 0.74, blue: 0.48)
        case .night: Color(red: 0.88, green: 0.9, blue: 1)
        }
    }

    /// Where the sun or moon is across the screen, for the path of light beneath it.
    var lightX: CGFloat { (sunPosition ?? PrayerScene.moonPosition).x }

    var tentColor: Color {
        switch self {
        case .day: Color(red: 0.30, green: 0.21, blue: 0.16)
        default: Color(red: 0.08, green: 0.07, blue: 0.14)
        }
    }

    /// The tent's lamp is lit once the light fades.
    var tentIsLit: Bool { self == .dusk || self == .night }

    /// Darkening over the whole scene so white text reads; brighter skies need more.
    var scrim: Double {
        switch self {
        case .dawn: 0.24
        case .day: 0.22
        case .dusk: 0.24
        case .night: 0.15
        }
    }
}
