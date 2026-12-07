import Foundation
import Observation
import SwiftData
import SwiftUI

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
            guard let data = try? JSONEncoder().encode(newValue),
                  data != UserDefaults.standard.data(forKey: AppStorageKey.prayThroughSelection) else { return }
            UserDefaults.standard.set(data, forKey: AppStorageKey.prayThroughSelection)
            // Every device prays through the same choice.
            iCloudSyncCoordinator.shared.pushKey(AppStorageKey.prayThroughSelection)
        }
    }
}

/// Chooses which topics a session shows, and in what order. Need decides which topics are
/// picked; the Prayer List screen decides the order they're shown in.
enum PrayerSessionBuilder {
    /// How many topics the app picks when nothing is marked Every Session.
    static let suggestedCount = 5
    /// Every Session topics grow the suggestions up to this size; past it, the app's own
    /// picks shrink to make room, down to none.
    static let maxSuggestedCount = 8
    /// Places among the app's picks kept for requests taking their turn.
    static let rotationSlots = 2
    /// How many days ahead a topic's event date brings it into the suggestions.
    nonisolated static let upcomingDays = 3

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
        topics.sorted { comesFirstInList($0, $1) }
    }

    /// The order `inListOrder` sorts in.
    private static func comesFirstInList(_ lhs: PrayerTopic, _ rhs: PrayerTopic) -> Bool {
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

    /// How many topics the app picks beside `fixedCount` Every Session and "Every Day" list
    /// topics: `suggestedCount`, shrinking so the total stays within `maxSuggestedCount`.
    static func pickCount(besides fixedCount: Int) -> Int {
        max(0, min(suggestedCount, maxSuggestedCount - fixedCount))
    }

    /// Every Session topics and topics in "Every Day" lists: the ones suggested every time.
    static func alwaysSuggested(_ topics: [PrayerTopic], now: Date = .now) -> [PrayerTopic] {
        available(topics, now: now).filter {
            !$0.isOnlyWhenTriggered && ($0.isPinned || $0.list?.suggestion == .everyDay)
        }
    }

    /// Whether the always-suggested topics fill the suggestions, so nothing takes its turn.
    static func alwaysSuggestedFillsSession(_ topics: [PrayerTopic], now: Date = .now) -> Bool {
        pickCount(besides: alwaysSuggested(topics, now: now).count) == 0
    }

    /// Every Session topics and every topic in lists set to "Every Day", which are always
    /// included, plus the app's picks (`pickCount`): other scheduled topics and ones with an
    /// event in the next few days first, keeping `rotationSlots` for requests waiting their
    /// turn, then the rest, taken in turn from each list so one long list doesn't crowd out
    /// the others. Lists set to "Only When Chosen" add only their scheduled and dated topics.
    /// Shown in the Prayer List screen's order.
    static func suggested(
        from topics: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [PrayerTopic] {
        let active = available(topics, now: now)

        // Always included: Every Session topics, and every topic in an "Every Day" list
        // (`alwaysSuggested`), kept apart here so Every Session topics come first.
        let everySession = active.filter(\.isPinned)
        var taken = Set(everySession.map(\.identifier))
        let everyDay = active.filter { topic in
            !taken.contains(topic.identifier)
                && !topic.isOnlyWhenTriggered
                && topic.list?.suggestion == .everyDay
        }
        taken.formUnion(everyDay.map(\.identifier))
        let pickCount = pickCount(besides: everySession.count + everyDay.count)

        // The app's picks, first: Next Session, Pray Once, and today's weekday topics, then
        // events from yesterday (one just past may still need prayer) through a few days out.
        let scheduled = byNeed(active.filter { topic in
            !taken.contains(topic.identifier) && topic.isAlwaysIncluded(on: now, calendar: calendar)
        }, calendar: calendar)
        taken.formUnion(scheduled.map(\.identifier))
        let today = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let windowEnd = calendar.date(byAdding: .day, value: upcomingDays + 1, to: today) ?? today
        let upcoming = active
            .filter { topic in
                guard !taken.contains(topic.identifier), let date = topic.eventDate else { return false }
                return date >= windowStart && date < windowEnd
            }
            .sorted { ($0.eventDate ?? .distantFuture) < ($1.eventDate ?? .distantFuture) }
        let priorities = scheduled + upcoming
        taken.formUnion(upcoming.map(\.identifier))

        let rest = active.filter { topic in
            !taken.contains(topic.identifier)
                && !topic.isOnlyWhenTriggered
                && (topic.list?.suggestion ?? .fewEachDay) == .fewEachDay
        }
        // Priorities never take the last `rotationSlots` places while there are requests
        // waiting their turn; extra priorities wait for a later session.
        let reserved = min(rotationSlots, rest.count, pickCount)
        let shownPriorities = Array(priorities.prefix(pickCount - reserved))
        let rotation = takingTurns(rest, count: pickCount - shownPriorities.count, calendar: calendar)
        return inListOrder(everySession + everyDay + shownPriorities + rotation)
    }

    /// Up to `count` topics, one from each list in turn. The list whose most-needed topic
    /// has waited longest goes first, so over the days every list gets its share.
    private static func takingTurns(_ topics: [PrayerTopic], count: Int, calendar: Calendar) -> [PrayerTopic] {
        guard count > 0 else { return [] }
        // Topics without a list share a group of their own.
        let groups = Dictionary(grouping: topics) { $0.list?.identifier ?? "" }
            .values
            .map { byNeed($0, calendar: calendar) }
            .sorted { lhs, rhs in
                if needsPrayerSooner(lhs[0], than: rhs[0], calendar: calendar) { return true }
                if needsPrayerSooner(rhs[0], than: lhs[0], calendar: calendar) { return false }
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

    /// Never prayed for first, then by the day last prayed for, oldest first; topics on the
    /// same footing go in the Prayer List's order. Pinned first.
    ///
    /// This walks each list from the top in cycles: what's prayed for moves to the back, so
    /// the next session continues down the list, and once the whole list has been prayed
    /// through, the top topics are the oldest again and the next cycle starts there.
    static func byNeed(_ topics: [PrayerTopic], calendar: Calendar = .current) -> [PrayerTopic] {
        topics.sorted { needsPrayerSooner($0, than: $1, calendar: calendar) }
    }

    /// The order `byNeed` sorts in.
    private static func needsPrayerSooner(_ lhs: PrayerTopic, than rhs: PrayerTopic, calendar: Calendar) -> Bool {
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
        // By day, so topics prayed for in the same session keep their list order.
        switch (lhs.lastPrayedAt.map(calendar.startOfDay), rhs.lastPrayedAt.map(calendar.startOfDay)) {
        case (nil, _?):
            return true
        case (_?, nil):
            return false
        case let (left?, right?) where left != right:
            return left < right
        default:
            return comesFirstInList(lhs, rhs)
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
        /// Pray Once topics the person chose to keep praying for.
        var keptIDs: Set<String> = []
        /// Topic pages reached, which count as prayed for when the session ends.
        var viewedIDs: Set<String> = []
        /// Each topic's verse, by topic identifier.
        var verses: [String: String]
        var startedAt: Date
        var startedWithTimer: Bool
        /// This device's prayer time on record as the session began; see `PrayerSessionProgress`.
        var prayerSecondsAtStart = 0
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
    /// While a queued session waits for its sheet to close: the scene that session will open
    /// on. The app shows it behind the sheet, so closing the sheet doesn't reveal the screen
    /// underneath for a moment before the session appears.
    private(set) var handoff: Handoff?
    /// The Prepare to Pray sheet is rippling into the prayer scene over the app. The prayer
    /// screen waits for this to end, so its words appear only once the water is still.
    var isLaunchTransitionActive = false

    struct Handoff: Equatable {
        let scene: PrayerScene
        let timeOfDay: PrayerTimeOfDay
    }
    /// Guided setup to show over the app, such as from a reminder with nothing to pray
    /// through today.
    var setupRequest: SetupRequest?

    struct SetupRequest: Identifiable {
        let id = UUID()
        /// The timer's length to start with; nil to pray without one.
        var minutes: Int?
    }

    func requestSetup(minutes: Int?) {
        setupRequest = SetupRequest(minutes: minutes)
    }
    /// A session closed while its timer kept running, for the timer card's Return to Prayer.
    private(set) var resumableSession: PrayerSessionPlan?

    private init() {}

    func present(_ plan: PrayerSessionPlan) {
        GuidedPrayerTip().complete()
        if plan.resume == nil {
            TodayChallengeStore.shared.recordGuidedPrayerStarted()
        }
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
        // The scene the session will choose for itself, or the one it left off on.
        withAnimation(.easeIn(duration: 0.25)) {
            handoff = Handoff(
                scene: plan.resume?.scene ?? PrayerScene.forDay(of: Date()),
                timeOfDay: plan.resume?.timeOfDay ?? PrayerTimeOfDay.at(Date())
            )
        }
    }

    func presentQueued() {
        guard let queuedSession else {
            handoff = nil
            return
        }
        // The session opens over the same scene, so it appears in place instead of sliding up.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            present(queuedSession)
        }
        // Normally the session clears this when it appears; this keeps the scene from
        // staying on screen if the session never does.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            handoff = nil
        }
    }

    /// The session is on screen and covers the scene shown while the sheet closed.
    func sessionDidAppear() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            handoff = nil
        }
    }
}

/// Starts prayer sessions and the timer together.
enum PrayerSessionLauncher {
    /// Starts a timer for `minutes`, opening the prayer screen when the saved "Pray through"
    /// choice calls for it and there's something to pray for. "Just timer" and people without
    /// topics get the plain timer.
    ///
    /// - Parameter deferred: Queue the prayer screen instead of presenting it, for callers
    ///   inside a sheet. Returns whether a session was queued or presented.
    @discardableResult
    static func startTimer(
        minutes: Int,
        selection: PrayThroughSelection? = nil,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        let plan = plan(for: selection ?? .saved, context: context)
        // A new timer is a new session; the one left behind can't be returned to.
        PrayerSessionPresenter.shared.discardResumable()
        PrayerTimerController.shared.start(minutes: minutes)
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
        set {
            guard newValue != guidedPresetsEnabled else { return }
            UserDefaults.standard.set(newValue, forKey: AppStorageKey.guidedPrayerPresets)
            iCloudSyncCoordinator.shared.pushKey(AppStorageKey.guidedPrayerPresets)
        }
    }

    /// Starts a preset duration from the timer card or the Today challenge. The card's
    /// "Guided prayer" switch decides between the prayer screen and a plain timer.
    @discardableResult
    static func startPreset(
        minutes: Int,
        context: ModelContext,
        deferred: Bool = false
    ) -> Bool {
        startTimer(minutes: minutes, selection: presetSelection, context: context, deferred: deferred)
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

    /// The timer length Begin repeats: what the last guided setup chose, or nil for no timer.
    static var rememberedBeginMinutes: Int? {
        let minutes = UserDefaults.standard.integer(forKey: AppStorageKey.guidedBeginMinutes)
        return (1...120).contains(minutes) ? minutes : nil
    }

    /// Begins straight away as the last guided setup did, with or without its timer, from the
    /// Home card's Begin. Returns false, starting nothing, when there's nothing to pray for
    /// today, so the caller can offer setup, where the starter prayer is.
    @discardableResult
    static func beginRemembered(context: ModelContext, deferred: Bool = false) -> Bool {
        let selection = guidedSelection()
        let all = (try? context.fetch(FetchDescriptor<PrayerTopic>())) ?? []
        guard !PrayerSessionBuilder.topics(for: selection, from: all).isEmpty else { return false }
        if let minutes = rememberedBeginMinutes {
            return startTimer(minutes: minutes, selection: selection, context: context, deferred: deferred)
        }
        return beginGuided(context: context, deferred: deferred)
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
    static func startFromSetup(_ choice: PrayerSetupChoice, context: ModelContext) {
        var selection = PrayThroughSelection.saved
        if !choice.isGuided {
            selection.mode = .timerOnly
        } else if selection.mode == .timerOnly {
            selection.mode = .suggested
        }
        if choice.isGuided {
            let all = (try? context.fetch(FetchDescriptor<PrayerTopic>())) ?? []
            guard let plan = PrayerSessionPlan.plan(for: choice, selection: selection, from: all) else { return }
            // Begin on the Home card repeats this: the same timer, or none.
            UserDefaults.standard.set(choice.minutes ?? 0, forKey: AppStorageKey.guidedBeginMinutes)
            PrayerSessionPresenter.shared.discardResumable()
            if let minutes = choice.minutes {
                PrayerTimerController.shared.start(minutes: minutes)
            }
            show(plan, deferred: true)
        } else if let minutes = choice.minutes {
            startTimer(minutes: minutes, selection: selection, context: context, deferred: true)
        }
    }

    /// Starts a prayer timer alone, never the prayer screen, such as from the Timer menu on
    /// Home's Prayer card, where Begin is the way into guided prayer.
    static func startPlainTimer(minutes: Int, context: ModelContext) {
        var selection = PrayThroughSelection.saved
        selection.mode = .timerOnly
        startTimer(minutes: minutes, selection: selection, context: context)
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
