import Foundation

/// What the timer card and its setup sheet start: a plain prayer timer, prayer through the
/// Prayer List, or study.
///
/// Stored as two settings that predate it: the timer kind (prayer or study) and whether prayer
/// presets are guided. Guided is offered only once there are prayer topics; without any, a
/// guided choice shows and acts as plain prayer.
nonisolated enum PrayerTimerMode: String, CaseIterable, Identifiable, Hashable, Sendable {
    case prayer
    case guided
    case study

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: "Prayer"
        case .guided: "Guided"
        case .study: "Study"
        }
    }

    /// The card's header icon for this mode.
    var systemImage: String {
        switch self {
        case .prayer: "hands.clap.fill"
        case .guided: "list.bullet.rectangle.fill"
        case .study: "book.fill"
        }
    }

    var kind: PrayerTimerKind {
        self == .study ? .study : .prayer
    }

    /// The modes to offer, in the order shown: Guided first, and only once there's something
    /// to pray through.
    static func available(offersGuided: Bool) -> [PrayerTimerMode] {
        offersGuided ? [.guided, .prayer, .study] : [.prayer, .study]
    }

    /// The mode the saved settings describe.
    static func resolve(kind: PrayerTimerKind, guidedEnabled: Bool, offersGuided: Bool) -> PrayerTimerMode {
        switch kind {
        case .study: .study
        case .prayer: offersGuided && guidedEnabled ? .guided : .prayer
        }
    }

    /// The "guided presets" setting this mode implies; nil for Study, which leaves it alone so
    /// switching back to prayer returns to the same choice.
    var guidedSetting: Bool? {
        switch self {
        case .prayer: false
        case .guided: true
        case .study: nil
        }
    }
}

/// What the setup sheet chose: a duration (nil to pray without a timer) and whether to pray
/// through the Prayer List.
struct PrayerSetupChoice: Equatable {
    var minutes: Int?
    var isGuided: Bool
    var excludedTopicIDs: Set<String> = []
    var usesStarterSession = false
}
