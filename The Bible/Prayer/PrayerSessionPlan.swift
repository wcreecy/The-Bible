import Foundation
import Observation
import SwiftData

/// What a prayer session prays through.
nonisolated enum PrayThroughMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// A short set chosen for today: pinned, coming up soon, then least recently prayed for.
    case suggested
    /// Every active request in the chosen lists.
    case lists
    /// Hand-picked requests.
    case requests
    /// The plain timer, without the prayer screen.
    case timerOnly

    var id: String { rawValue }
}

/// The last "Pray through" choice. The timer presets reuse it, so a person who prays through
/// "Family" each morning only chooses it once.
nonisolated struct PrayThroughSelection: Codable, Equatable, Sendable {
    var mode: PrayThroughMode = .suggested
    /// `PrayerList.identifier`s, for `.lists`.
    var listIDs: [String] = []
    /// `PrayerRequest.identifier`s, for `.requests`.
    var requestIDs: [String] = []

    static var saved: PrayThroughSelection {
        get {
            guard let data = UserDefaults.standard.data(forKey: AppStorageKey.prayThroughSelection),
                  let selection = try? JSONDecoder().decode(PrayThroughSelection.self, from: data) else {
                return PrayThroughSelection()
            }
            return selection
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue) else { return }
            UserDefaults.standard.set(data, forKey: AppStorageKey.prayThroughSelection)
        }
    }
}

/// Chooses which requests a session shows, and in what order.
enum PrayerSessionBuilder {
    /// How many requests "Suggested for today" picks, beyond pinned and upcoming ones.
    static let suggestedCount = 5
    /// How many days ahead a request's event date brings it into the suggestions.
    static let upcomingDays = 3

    /// The requests for `selection`. Pinned requests are always included. A list or request
    /// choice that no longer matches anything (deleted, or all answered) falls back to the
    /// suggestions, so a session is never empty while there's something to pray for.
    static func requests(
        for selection: PrayThroughSelection,
        from all: [PrayerRequest],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PrayerRequest] {
        let active = all.filter { !$0.isAnswered }
        let chosen: [PrayerRequest]
        switch selection.mode {
        case .suggested, .timerOnly:
            return suggested(from: active, now: now, calendar: calendar)
        case .lists:
            let ids = Set(selection.listIDs)
            chosen = active.filter { request in
                request.list.map { ids.contains($0.identifier) } ?? false
            }
        case .requests:
            let ids = Set(selection.requestIDs)
            chosen = active.filter { ids.contains($0.identifier) }
        }
        guard !chosen.isEmpty else {
            return suggested(from: active, now: now, calendar: calendar)
        }
        let chosenIDs = Set(chosen.map(\.identifier))
        let pinned = active.filter { $0.isPinned && !chosenIDs.contains($0.identifier) }
        return byNeed(pinned + chosen)
    }

    /// Pinned requests, then ones with an event in the next few days (soonest first), then
    /// the least recently prayed for, up to `suggestedCount` of those last ones.
    static func suggested(
        from requests: [PrayerRequest],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PrayerRequest] {
        let active = requests.filter { !$0.isAnswered }
        let pinned = byNeed(active.filter(\.isPinned))

        // From yesterday (an event just past may still need prayer) through a few days out.
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let windowEnd = calendar.date(byAdding: .day, value: upcomingDays + 1, to: today) ?? today
        let upcoming = active
            .filter { request in
                guard !request.isPinned, let date = request.eventDate else { return false }
                return date >= windowStart && date < windowEnd
            }
            .sorted { ($0.eventDate ?? .distantFuture) < ($1.eventDate ?? .distantFuture) }

        let taken = Set((pinned + upcoming).map(\.identifier))
        let rest = byNeed(active.filter { !taken.contains($0.identifier) })
        let fillCount = max(0, suggestedCount - pinned.count - upcoming.count)
        return pinned + upcoming + rest.prefix(fillCount)
    }

    /// Never prayed for first (oldest first), then least recently prayed for. Pinned first.
    static func byNeed(_ requests: [PrayerRequest]) -> [PrayerRequest] {
        requests.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            switch (lhs.lastPrayedAt, rhs.lastPrayedAt) {
            case (nil, nil):
                return (lhs.createdAt ?? .distantPast) < (rhs.createdAt ?? .distantPast)
            case (nil, _?):
                return true
            case (_?, nil):
                return false
            case let (left?, right?):
                return left < right
            }
        }
    }
}

/// One prayer session's requests, in the order shown.
struct PrayerSessionPlan: Identifiable {
    let id = UUID()
    let requests: [PrayerRequest]
}

/// Presents the full-screen prayer session from the app's root.
///
/// A screen inside a sheet can't present over the whole app until its sheet is gone, so it
/// queues the session and the sheet's `onDismiss` presents it.
@MainActor
@Observable
final class PrayerSessionPresenter {
    static let shared = PrayerSessionPresenter()

    var activeSession: PrayerSessionPlan?
    private(set) var queuedSession: PrayerSessionPlan?

    private init() {}

    func present(_ plan: PrayerSessionPlan) {
        queuedSession = nil
        activeSession = plan
    }

    /// Keeps `plan` until `presentQueued()`, for a caller inside a sheet.
    func queue(_ plan: PrayerSessionPlan) {
        queuedSession = plan
    }

    func presentQueued() {
        guard let queuedSession else { return }
        present(queuedSession)
    }
}

/// Starts prayer sessions and the timer together.
enum PrayerSessionLauncher {
    /// Starts a timer for `minutes`, opening the prayer screen when the saved "Pray through"
    /// choice calls for it and there's something to pray for. Study sessions, "Just timer",
    /// and people without requests get the plain timer, as before.
    ///
    /// - Parameter deferred: Queue the prayer screen instead of presenting it, for callers
    ///   inside a sheet. Returns whether a session was queued or presented.
    @discardableResult
    static func startTimer(
        minutes: Int,
        kind: PrayerTimerKind? = nil,
        selection: PrayThroughSelection = .saved,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        let resolvedKind = kind ?? PrayerTimerKind.preferred
        let plan = resolvedKind == .prayer ? plan(for: selection, context: context) : nil
        PrayerTimerController.shared.start(minutes: minutes, kind: resolvedKind)
        guard let plan else { return false }
        show(plan, deferred: deferred)
        return true
    }

    /// Opens the prayer screen without a timer. Returns false when there's nothing to pray for.
    @discardableResult
    static func begin(
        selection: PrayThroughSelection = .saved,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        guard let plan = plan(for: selection, context: context) else { return false }
        show(plan, deferred: deferred)
        return true
    }

    /// Opens the prayer screen for a single request.
    static func begin(with request: PrayerRequest) {
        PrayerSessionPresenter.shared.present(PrayerSessionPlan(requests: [request]))
    }

    private static func plan(for selection: PrayThroughSelection, context: ModelContext) -> PrayerSessionPlan? {
        guard selection.mode != .timerOnly else { return nil }
        let all = (try? context.fetch(FetchDescriptor<PrayerRequest>())) ?? []
        let requests = PrayerSessionBuilder.requests(for: selection, from: all)
        return requests.isEmpty ? nil : PrayerSessionPlan(requests: requests)
    }

    private static func show(_ plan: PrayerSessionPlan, deferred: Bool) {
        if deferred {
            PrayerSessionPresenter.shared.queue(plan)
        } else {
            PrayerSessionPresenter.shared.present(plan)
        }
    }
}

extension PrayerTimerKind {
    /// The kind chosen for the next session on the card or setup sheet.
    static var preferred: PrayerTimerKind {
        UserDefaults.standard.string(forKey: preferenceKey).flatMap(PrayerTimerKind.init(rawValue:)) ?? .prayer
    }
}
