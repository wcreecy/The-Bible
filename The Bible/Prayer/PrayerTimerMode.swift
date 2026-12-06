import Foundation

/// What the timer card and its setup sheet start: a plain prayer timer, or prayer through the
/// Prayer List.
///
/// Stored as a setting that predates it: whether prayer presets are guided. Guided is offered
/// only once there are prayer topics; without any, a guided choice shows and acts as plain
/// prayer. (There was a Study mode until the study timer was retired; time in the study
/// screens is counted on its own. See `StudyTimeTracker`.)
nonisolated enum PrayerTimerMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case prayer
    case guided

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: "Prayer"
        case .guided: "Guided"
        }
    }

    /// The card's header icon for this mode.
    var systemImage: String {
        switch self {
        case .prayer: "hands.clap.fill"
        case .guided: "list.bullet.rectangle.fill"
        }
    }

    /// The modes to offer, in the order shown: Guided first, and only once there's something
    /// to pray through.
    static func available(offersGuided: Bool) -> [PrayerTimerMode] {
        offersGuided ? [.guided, .prayer] : [.prayer]
    }

    /// The mode the saved setting describes.
    static func resolve(guidedEnabled: Bool, offersGuided: Bool) -> PrayerTimerMode {
        offersGuided && guidedEnabled ? .guided : .prayer
    }

    /// The "guided presets" setting this mode implies.
    var guidedSetting: Bool { self == .guided }
}

/// What the setup sheet chose: a duration (nil to pray without a timer) and whether to pray
/// through the Prayer List.
struct PrayerSetupChoice: Equatable {
    var minutes: Int?
    var isGuided: Bool
    var excludedTopicIDs: Set<String> = []
    var usesStarterSession = false
}
