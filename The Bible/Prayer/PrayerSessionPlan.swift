import Foundation
import Observation
import SwiftData

/// What a prayer session prays through.
nonisolated enum PrayThroughMode: String, Codable, CaseIterable, Identifiable, Sendable {
    /// A short set chosen for today: pinned, coming up soon, then least recently prayed for.
    case suggested
    /// Every active topic, in every list.
    case all
    /// Every active topic in the chosen lists.
    case lists
    /// Hand-picked topics.
    case topics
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
    /// `PrayerTopic.identifier`s, for `.topics`.
    var topicIDs: [String] = []

    @MainActor static var saved: PrayThroughSelection {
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

/// Chooses which topics a session shows, and in what order. Need decides which topics are
/// picked; the Prayer List screen decides the order they're shown in.
enum PrayerSessionBuilder {
    /// Target size for suggestions, with at least two rotation slots beyond priorities.
    static let suggestedCount = 5
    /// How many days ahead a topic's event date brings it into the suggestions.
    static let upcomingDays = 3

    /// The topics for `selection`. Topics that are always included (`isAlwaysIncluded`) are
    /// added. A list or topic choice that no longer matches anything (deleted, or all
    /// answered) falls back to the suggestions, so a session is never empty while there's
    /// something to pray for.
    static func topics(
        for selection: PrayThroughSelection,
        from all: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current,
        excluding excludedIDs: Set<String> = []
    ) -> [PrayerTopic] {
        let active = available(all, now: now)
        guard let chosen = chosen(for: selection, from: active), !chosen.isEmpty else {
            return suggested(from: active, now: now, calendar: calendar).filter { !excludedIDs.contains($0.identifier) }
        }
        let chosenIDs = Set(chosen.map(\.identifier))
        let always = active.filter { $0.isAlwaysIncluded(on: now, calendar: calendar) && !chosenIDs.contains($0.identifier) }
        return inListOrder(always + chosen).filter { !excludedIDs.contains($0.identifier) }
    }

    /// The order the Prayer List screen shows: grouped by list in the lists' order, topics
    /// without a list last, and each list's topics in their own order.
    static func inListOrder(_ topics: [PrayerTopic]) -> [PrayerTopic] {
        topics.sorted { lhs, rhs in
            switch (lhs.list, rhs.list) {
            case let (left?, right?) where left.identifier != right.identifier:
                if left.sortOrder != right.sortOrder { return left.sortOrder < right.sortOrder }
                return (left.createdAt ?? .distantPast) < (right.createdAt ?? .distantPast)
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                return PrayerTopic.listOrder(lhs, rhs)
            }
        }
    }

    /// Whether a list or topic choice matches nothing to pray for today, so the session
    /// would pray through the suggestions instead.
    static func fallsBackToSuggestions(
        for selection: PrayThroughSelection,
        from all: [PrayerTopic],
        now: Date = .now
    ) -> Bool {
        guard let chosen = chosen(for: selection, from: available(all, now: now)) else { return false }
        return chosen.isEmpty
    }

    /// Topics that can be prayed for now: active, and not skipped for today.
    private static func available(_ topics: [PrayerTopic], now: Date) -> [PrayerTopic] {
        // "Skip Today" leaves a topic out of every kind of session until tomorrow.
        topics.filter { $0.isActive && !$0.isSkipped(at: now) }
    }

    /// The topics a list or topic choice names; nil for the modes that don't choose.
    private static func chosen(for selection: PrayThroughSelection, from active: [PrayerTopic]) -> [PrayerTopic]? {
        switch selection.mode {
        case .suggested, .timerOnly:
            return nil
        case .all:
            return active
        case .lists:
            let ids = Set(selection.listIDs)
            return active.filter { topic in
                topic.list.map { ids.contains($0.identifier) } ?? false
            }
        case .topics:
            let ids = Set(selection.topicIDs)
            return active.filter { ids.contains($0.identifier) }
        }
    }

    /// Topics that are always included today, ones with an event in the next few days, every
    /// topic in lists set to "Every Day", and up to `suggestedCount` of the rest, taken in
    /// turn from each list so one long list doesn't crowd out the others. Lists set to "Only
    /// When Chosen" add only their always-included and dated topics. Shown in the Prayer List
    /// screen's order.
    static func suggested(
        from topics: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PrayerTopic] {
        let active = available(topics, now: now)
        let pinned = byNeed(active.filter { $0.isAlwaysIncluded(on: now, calendar: calendar) })

        // From yesterday (an event just past may still need prayer) through a few days out.
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let windowEnd = calendar.date(byAdding: .day, value: upcomingDays + 1, to: today) ?? today
        let upcoming = active
            .filter { topic in
                guard !topic.isAlwaysIncluded(on: now, calendar: calendar), let date = topic.eventDate else { return false }
                return date >= windowStart && date < windowEnd
            }
            .sorted { ($0.eventDate ?? .distantFuture) < ($1.eventDate ?? .distantFuture) }

        var taken = Set((pinned + upcoming).map(\.identifier))
        let everyDay = byNeed(active.filter { topic in
            !taken.contains(topic.identifier) && topic.list?.suggestion == .everyDay
        })
        taken.formUnion(everyDay.map(\.identifier))

        let rest = active.filter { topic in
            !taken.contains(topic.identifier) && (topic.list?.suggestion ?? .fewEachDay) == .fewEachDay
        }
        // Priority requests may expand the session, but never starve the rotation.
        let fillCount = max(2, suggestedCount - pinned.count - upcoming.count - everyDay.count)
        return inListOrder(pinned + upcoming + everyDay + takingTurns(rest, count: fillCount))
    }

    /// Up to `count` topics, one from each list in turn. The list whose most-needed topic
    /// has waited longest goes first, so over the days every list gets its share.
    private static func takingTurns(_ topics: [PrayerTopic], count: Int) -> [PrayerTopic] {
        guard count > 0 else { return [] }
        // Topics without a list share a group of their own.
        let groups = Dictionary(grouping: topics) { $0.list?.identifier ?? "" }
            .values
            .map(byNeed)
            .sorted { lhs, rhs in
                if needsPrayerSooner(lhs[0], than: rhs[0]) { return true }
                if needsPrayerSooner(rhs[0], than: lhs[0]) { return false }
                // Equally waiting: the Prayer List's order, so the result doesn't vary.
                return (lhs[0].list?.sortOrder ?? .max) < (rhs[0].list?.sortOrder ?? .max)
            }
        var picked: [PrayerTopic] = []
        var round = 0
        while picked.count < count {
            let turn = groups.compactMap { round < $0.count ? $0[round] : nil }
            guard !turn.isEmpty else { break }
            picked += turn.prefix(count - picked.count)
            round += 1
        }
        return picked
    }

    /// Never prayed for first (oldest first), then least recently prayed for. Pinned first.
    static func byNeed(_ topics: [PrayerTopic]) -> [PrayerTopic] {
        topics.sorted(by: needsPrayerSooner)
    }

    /// The order `byNeed` sorts in.
    private static func needsPrayerSooner(_ lhs: PrayerTopic, than rhs: PrayerTopic) -> Bool {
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

/// One prayer session's topics, in the order shown.
struct PrayerSessionPlan: Identifiable {
    let id = UUID()
    let topics: [PrayerTopic]
    var isStarter = false
    /// Where a session left with its timer running picks up again; nil for a new session.
    var resume: Resume?

    /// The state of a prayer screen closed while its timer kept running.
    struct Resume {
        var currentPage: String?
        var prayedIDs: Set<String>
        var answeredIDs: Set<String>
        /// Each topic's verse, by topic identifier.
        var verses: [String: String]
        var startedAt: Date
        var startedWithTimer: Bool
        /// The same scene, in the same light, comes back with the session.
        var scene: PrayerScene
        var timeOfDay: PrayerTimeOfDay
    }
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
    /// A session closed while its timer kept running, for the timer card's Return to Prayer.
    private(set) var resumableSession: PrayerSessionPlan?

    private init() {}

    func present(_ plan: PrayerSessionPlan) {
        queuedSession = nil
        // Starting anything else replaces the session that could be returned to.
        if plan.resume == nil {
            resumableSession = nil
        }
        activeSession = plan
    }

    /// Keeps a session closed with its timer running, so it can be reopened where it was left.
    func keepForReturn(_ plan: PrayerSessionPlan) {
        resumableSession = plan
    }

    /// Reopens the session kept by `keepForReturn`. From inside a sheet, pass `deferred` and
    /// let the sheet's `onDismiss` present it.
    func returnToSession(deferred: Bool = false) {
        guard let resumableSession else { return }
        if deferred {
            queue(resumableSession)
        } else {
            present(resumableSession)
        }
    }

    func discardResumable() {
        resumableSession = nil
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
    /// and people without topics get the plain timer, as before.
    ///
    /// - Parameter deferred: Queue the prayer screen instead of presenting it, for callers
    ///   inside a sheet. Returns whether a session was queued or presented.
    @discardableResult
    static func startTimer(
        minutes: Int,
        kind: PrayerTimerKind? = nil,
        selection: PrayThroughSelection? = nil,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        let resolvedKind = kind ?? PrayerTimerKind.preferred
        let plan = resolvedKind == .prayer ? plan(for: selection ?? .saved, context: context) : nil
        // A new timer is a new session; the one left behind can't be returned to.
        PrayerSessionPresenter.shared.discardResumable()
        PrayerTimerController.shared.start(minutes: minutes, kind: resolvedKind)
        guard let plan else { return false }
        show(plan, deferred: deferred)
        return true
    }

    /// Opens the prayer screen without a timer. Returns false when there's nothing to pray for.
    @discardableResult
    static func begin(
        selection: PrayThroughSelection? = nil,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        guard let plan = plan(for: selection ?? .saved, context: context) else { return false }
        show(plan, deferred: deferred)
        return true
    }

    /// Whether presets open the prayer screen. On until the person turns it off on the timer card.
    static var guidedPresetsEnabled: Bool {
        get { UserDefaults.standard.object(forKey: AppStorageKey.guidedPrayerPresets) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: AppStorageKey.guidedPrayerPresets) }
    }

    /// Starts a preset duration from the timer card or the Today challenge. The card's
    /// "Guided prayer" switch decides between the prayer screen and a plain timer.
    @discardableResult
    static func startPreset(
        minutes: Int,
        kind: PrayerTimerKind? = nil,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        startTimer(minutes: minutes, kind: kind, selection: presetSelection, context: context, deferred: deferred)
    }

    /// What a preset prays through: the saved choice, or the plain timer when Guided is off.
    static var presetSelection: PrayThroughSelection {
        var selection = PrayThroughSelection.saved
        if !guidedPresetsEnabled {
            selection.mode = .timerOnly
        } else if selection.mode == .timerOnly {
            // "Just Timer" was chosen in setup, but Guided has since been chosen on the card.
            selection.mode = .suggested
        }
        return selection
    }

    /// What a guided session prays through: the saved choice, with "Just Timer" read as the
    /// suggestions, since a guided session always has topics.
    static func guidedSelection(from saved: PrayThroughSelection) -> PrayThroughSelection {
        var selection = saved
        if selection.mode == .timerOnly { selection.mode = .suggested }
        return selection
    }

    static func guidedSelection() -> PrayThroughSelection {
        guidedSelection(from: .saved)
    }

    /// Opens the prayer screen for the saved choice with no timer, from the timer card's Begin.
    @discardableResult
    static func beginGuided(context: ModelContext, deferred: Bool = false) -> Bool {
        PrayerSessionPresenter.shared.discardResumable()
        return begin(selection: guidedSelection(), context: context, deferred: deferred)
    }

    /// Starts what the setup sheet chose. A guided choice prays through the saved "Pray through"
    /// selection, with a timer or (when `minutes` is nil) without; otherwise a plain timer. The
    /// sheet is still up, so the prayer screen is queued for its `onDismiss`.
    static func startFromSetup(_ choice: PrayerSetupChoice, kind: PrayerTimerKind? = nil, context: ModelContext) {
        var selection = PrayThroughSelection.saved
        if !choice.isGuided {
            selection.mode = .timerOnly
        } else if selection.mode == .timerOnly {
            selection.mode = .suggested
        }
        if choice.isGuided {
            let all = (try? context.fetch(FetchDescriptor<PrayerTopic>())) ?? []
            guard let plan = PrayerSessionPlan.plan(for: choice, selection: selection, from: all) else { return }
            PrayerSessionPresenter.shared.discardResumable()
            if let minutes = choice.minutes {
                PrayerTimerController.shared.start(minutes: minutes, kind: .prayer)
            }
            show(plan, deferred: true)
        } else if let minutes = choice.minutes {
            startTimer(minutes: minutes, kind: kind, selection: selection, context: context, deferred: true)
        }
    }

    /// Opens the prayer screen for a single topic.
    static func begin(with topic: PrayerTopic) {
        PrayerSessionPresenter.shared.present(PrayerSessionPlan(topics: [topic]))
    }

    private static func plan(for selection: PrayThroughSelection, context: ModelContext) -> PrayerSessionPlan? {
        guard selection.mode != .timerOnly else { return nil }
        let all = (try? context.fetch(FetchDescriptor<PrayerTopic>())) ?? []
        let topics = PrayerSessionBuilder.topics(for: selection, from: all)
        return topics.isEmpty ? nil : PrayerSessionPlan(topics: topics)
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

extension PrayerSessionPlan {
    /// The guided session a setup choice starts: the starter prayer when chosen, even if the
    /// person has requests, otherwise their requests minus this session's exclusions. Nil
    /// when nothing is left to pray for.
    static func plan(
        for choice: PrayerSetupChoice,
        selection: PrayThroughSelection,
        from all: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PrayerSessionPlan? {
        if choice.usesStarterSession { return starter() }
        let topics = PrayerSessionBuilder.topics(
            for: selection, from: all, now: now, calendar: calendar, excluding: choice.excludedTopicIDs
        )
        return topics.isEmpty ? nil : PrayerSessionPlan(topics: topics)
    }

    /// Temporary prompts: never inserted into the person's prayer list or topic history.
    static func starter() -> PrayerSessionPlan {
        let topics = [
            PrayerTopic(title: String(localized: "Gratitude"), notes: String(localized: "Name something you are thankful for today."), category: .thanksgiving),
            PrayerTopic(title: String(localized: "Confession"), notes: String(localized: "Bring your mistakes to God and ask for forgiveness and a fresh start."), category: .forgiveness),
            PrayerTopic(title: String(localized: "Others"), notes: String(localized: "Think of someone who needs care, encouragement, or help."), category: .love),
            PrayerTopic(title: String(localized: "Personal Needs"), notes: String(localized: "Bring what is on your heart to God in your own words."), category: .general)
        ]
        return PrayerSessionPlan(topics: topics, isStarter: true)
    }
}
