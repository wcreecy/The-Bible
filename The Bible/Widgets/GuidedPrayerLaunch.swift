import AppIntents
import Foundation
import Observation

// Shared by the app and the widget extension: the widget builds these links and the
// Start Prayer control's intent, and the app opens them.

/// What a `thebible://prayer` link starts. Anything unrecognized opens the setup sheet.
enum GuidedPrayerLaunch: Equatable {
    /// `thebible://prayer`: the setup sheet.
    case setup
    /// `thebible://prayer?start=guided[&minutes=Int]`: a guided session through the saved
    /// "Pray through" choice, with a timer when minutes are given.
    case guided(minutes: Int?)
    /// `thebible://prayer?start=timer&minutes=Int`: a plain prayer timer.
    case timer(minutes: Int)
    /// `thebible://prayer?topic=ID`: a session for one topic.
    case topic(id: String)

    init(params: [String: String]) {
        let minutes = params["minutes"].flatMap(Int.init).flatMap { $0 > 0 ? $0 : nil }
        if let id = params["topic"], !id.isEmpty {
            self = .topic(id: id)
        } else if params["start"]?.lowercased() == "guided" {
            self = .guided(minutes: minutes)
        } else if params["start"]?.lowercased() == "timer", let minutes {
            self = .timer(minutes: minutes)
        } else {
            self = .setup
        }
    }

    /// The link that starts this.
    var url: URL {
        var components = URLComponents()
        components.scheme = "thebible"
        components.host = "prayer"
        switch self {
        case .setup:
            break
        case let .guided(minutes):
            components.queryItems = [URLQueryItem(name: "start", value: "guided")]
                + (minutes.map { [URLQueryItem(name: "minutes", value: String($0))] } ?? [])
        case let .timer(minutes):
            components.queryItems = [
                URLQueryItem(name: "start", value: "timer"),
                URLQueryItem(name: "minutes", value: String(minutes))
            ]
        case let .topic(id):
            components.queryItems = [URLQueryItem(name: "topic", value: id)]
        }
        return components.url ?? URL(fileURLWithPath: "/")
    }
}

/// What the Start Prayer control opens.
enum GuidedPrayerControlTarget: String, AppEnum {
    /// A guided session through the saved "Pray through" choice.
    case session
    /// The setup sheet, to choose first.
    case setup

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Prayer"
    }

    static var caseDisplayRepresentations: [GuidedPrayerControlTarget: DisplayRepresentation] {
        [
            .session: "Guided Prayer",
            .setup: "Prayer Setup"
        ]
    }

    var launch: GuidedPrayerLaunch {
        switch self {
        case .session: .guided(minutes: nil)
        case .setup: .setup
        }
    }
}

/// Opens guided prayer from the Start Prayer control. It belongs to both the app and the
/// widget extension, as controls that open the app require; `perform()` runs in the app.
struct OpenGuidedPrayerIntent: OpenIntent {
    static let title: LocalizedStringResource = "Start Prayer"
    static let description = IntentDescription("Opens a guided prayer session.")

    @Parameter(title: "Open", default: .session)
    var target: GuidedPrayerControlTarget

    init() {}

    init(target: GuidedPrayerControlTarget) {
        self.target = target
    }

    func perform() async throws -> some IntentResult {
        let launch = target.launch
        await MainActor.run {
            GuidedPrayerLaunchRequests.shared.pending = launch
        }
        return .result()
    }
}

/// Hands a launch from an intent to the app's root view, which starts it once it's on screen.
@MainActor
@Observable
final class GuidedPrayerLaunchRequests {
    static let shared = GuidedPrayerLaunchRequests()

    var pending: GuidedPrayerLaunch?

    private init() {}
}
