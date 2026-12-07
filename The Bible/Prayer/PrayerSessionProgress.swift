import Foundation
import Observation

/// What a prayer session has covered so far: its topics and their verses, which topics were
/// reached, prayed for, or answered, and the scene it's drawn in. `PrayerSessionView` shows this
/// and saves the changes it describes; keeping it here lets a closed session reopen as it was.
@MainActor
@Observable
final class PrayerSessionProgress {
    let plan: PrayerSessionPlan
    @ObservationIgnored private let catalog: PrayerScriptureCatalog
    /// This device's prayer time on record from a day on. Replaceable for tests.
    @ObservationIgnored private let recordedPrayerSeconds: @MainActor (Date) -> Int

    private(set) var topics: [PrayerTopic] = []
    /// Each topic's verse, dealt as the session begins so a verse doesn't change while it's
    /// on screen as the topic is counted, keyed by topic identifier.
    private(set) var verses: [String: String] = [:]
    /// Topics counted as prayed for: reached by the end of the session, or answered during it.
    private(set) var prayedIDs: Set<String> = []
    var answeredIDs: Set<String> = []
    /// Pray Once topics archived by this session that the person chose to keep praying for.
    var keptIDs: Set<String> = []
    /// Topic pages the person reached.
    private(set) var viewedIDs: Set<String> = []
    private(set) var startedAt = Date()
    private(set) var startedWithTimer = false
    /// `recordedPrayerSeconds` as the session began, so the summary can tell how much prayer
    /// time this session added, timer and untimed alike.
    private(set) var prayerSecondsAtStart = 0
    /// The scene behind this session, chosen as it begins, and the light it's drawn in.
    private(set) var scene: PrayerScene = .dunes
    private(set) var timeOfDay: PrayerTimeOfDay = .night
    /// The page a reopened session was left on.
    private(set) var resumedPage: String?

    init(
        plan: PrayerSessionPlan,
        catalog: PrayerScriptureCatalog = .shared,
        recordedPrayerSeconds: @escaping @MainActor (Date) -> Int = { PrayerStatsStore.shared.deviceSeconds(onOrAfter: $0) }
    ) {
        self.plan = plan
        self.catalog = catalog
        self.recordedPrayerSeconds = recordedPrayerSeconds
    }

    /// Sets up the session from its plan, or restores where a reopened session left off.
    /// Returns false when it has already begun, so appearing again changes nothing.
    @discardableResult
    func begin(timerIsRunning: Bool, now: Date = Date()) -> Bool {
        guard topics.isEmpty else { return false }
        topics = plan.topics
        if let resume = plan.resume {
            verses = resume.verses
            prayedIDs = resume.prayedIDs
            answeredIDs = resume.answeredIDs
            keptIDs = resume.keptIDs
            viewedIDs = resume.viewedIDs
            startedAt = resume.startedAt
            startedWithTimer = resume.startedWithTimer
            prayerSecondsAtStart = resume.prayerSecondsAtStart
            resumedPage = resume.currentPage
            scene = resume.scene
            timeOfDay = resume.timeOfDay
        } else {
            scene = PrayerScene.forDay(of: now)
            timeOfDay = PrayerTimeOfDay.at(now)
            startedAt = now
            verses = catalog.dealVerses(for: plan.topics, on: startedAt, taken: openingAndClosingVerses)
            startedWithTimer = timerIsRunning
            prayerSecondsAtStart = recordedPrayerSeconds(now)
        }
        return true
    }

    /// The plan that reopens this session on `currentPage`, as it is now.
    func resumePlan(currentPage: String?) -> PrayerSessionPlan {
        var kept = PrayerSessionPlan(topics: topics, isStarter: plan.isStarter)
        kept.resume = PrayerSessionPlan.Resume(
            currentPage: currentPage,
            prayedIDs: prayedIDs,
            answeredIDs: answeredIDs,
            keptIDs: keptIDs,
            viewedIDs: viewedIDs,
            verses: verses,
            startedAt: startedAt,
            startedWithTimer: startedWithTimer,
            prayerSecondsAtStart: prayerSecondsAtStart,
            scene: scene,
            timeOfDay: timeOfDay
        )
        return kept
    }

    func isAnswered(_ topic: PrayerTopic) -> Bool {
        answeredIDs.contains(topic.identifier) || topic.isAnswered
    }

    func isPrayed(_ topic: PrayerTopic) -> Bool {
        prayedIDs.contains(topic.identifier)
    }

    func noteViewed(_ topic: PrayerTopic) {
        viewedIDs.insert(topic.identifier)
    }

    func noteAnswered(_ topic: PrayerTopic) {
        prayedIDs.insert(topic.identifier)
        answeredIDs.insert(topic.identifier)
    }

    /// Takes a skipped or archived topic out of this session.
    func remove(_ topic: PrayerTopic) {
        topics.removeAll { $0.identifier == topic.identifier }
    }

    /// Deals again for topics edited during the session whose verse no longer fits, such as
    /// one given a verse of its own or moved to another category.
    func redealEditedTopics() {
        let changed = topics.filter { topic in
            guard let verse = verses[topic.identifier] else { return true }
            if !topic.verseReferences.isEmpty {
                return !topic.verseReferences.contains(verse)
            }
            let category = catalog.effectiveCategory(category: topic.category, title: topic.title, notes: topic.notes)
            return !(catalog.entry(for: category)?.verses.contains(verse) ?? false)
        }
        guard !changed.isEmpty else { return }
        let changedIDs = Set(changed.map(\.identifier))
        let kept = verses.filter { !changedIDs.contains($0.key) }.values
        let taken = openingAndClosingVerses.union(kept)
        verses.merge(catalog.dealVerses(for: changed, on: startedAt, taken: taken)) { _, redealt in redealt }
    }

    /// Topics added from the menu join the session just before the closing. `candidates` are
    /// the active topics; only ones created since the session began and not already in it join.
    func addTopicsCreatedDuringSession(from candidates: [PrayerTopic]) {
        guard !plan.isStarter else { return }
        let known = Set(topics.map(\.identifier))
        let added = candidates.filter {
            !known.contains($0.identifier) && ($0.createdAt ?? .distantPast) >= startedAt
        }
        guard !added.isEmpty else { return }
        let taken = openingAndClosingVerses.union(verses.values)
        verses.merge(catalog.dealVerses(for: added, on: startedAt, taken: taken)) { current, _ in current }
        topics += added
    }

    /// The welcome and closing verses, which topic pages don't repeat.
    private var openingAndClosingVerses: Set<String> {
        let welcome = catalog.welcome(on: startedAt)?.reference
        let closing = catalog.closingReference(on: startedAt)
        return Set([welcome, closing].compactMap { $0 })
    }

    // MARK: Ending

    /// Reached topics not yet counted, in session order. Reaching a topic's page counts as
    /// praying for it; one skipped or archived from the menu has left the session, so it
    /// doesn't count and comes up first next time.
    var topicsToCount: [PrayerTopic] {
        topics.filter { viewedIDs.contains($0.identifier) && !prayedIDs.contains($0.identifier) }
    }

    /// Topics counted as prayed for in this session, in session order.
    var prayedTopics: [PrayerTopic] {
        topics.filter { prayedIDs.contains($0.identifier) }
    }

    /// Prayer time this session added to Stats, once its timer and clock have recorded it.
    /// Time from before a deletion of prayer time isn't counted, so this is never negative.
    var secondsPrayed: Int {
        max(0, recordedPrayerSeconds(startedAt) - prayerSecondsAtStart)
    }

    /// Records topics as counted once they're saved.
    func didCount(_ counted: [PrayerTopic]) {
        prayedIDs.formUnion(counted.map(\.identifier))
    }
}

/// How a session ends: every topic reached counts as prayed for, and there's nothing to ask.
enum PrayerSessionWrapUp {
    /// Whether ending shows the summary: anything was prayed for, or any topic page was reached.
    /// Closing from the welcome page just closes.
    static func showsSummary(prayed: Set<String>, viewed: Set<String>) -> Bool {
        !prayed.isEmpty || !viewed.isEmpty
    }
}
