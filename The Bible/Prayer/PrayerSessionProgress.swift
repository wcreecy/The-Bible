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

    private(set) var topics: [PrayerTopic] = []
    /// Each topic's verse, dealt as the session begins so a verse doesn't change while it's
    /// on screen as the topic is counted, keyed by topic identifier.
    private(set) var verses: [String: String] = [:]
    private(set) var prayedIDs: Set<String> = []
    var answeredIDs: Set<String> = []
    /// Pray Once topics archived in this session that the person chose to keep praying for.
    var keptIDs: Set<String> = []
    /// Topic pages the person reached, marked or not.
    private(set) var viewedIDs: Set<String> = []
    /// Topics viewed but not marked that the summary will mark prayed on Done; all of them
    /// to start, unchecked one by one.
    var confirmedIDs: Set<String> = []
    private(set) var startedAt = Date()
    private(set) var startedWithTimer = false
    /// The scene behind this session, chosen as it begins, and the light it's drawn in.
    private(set) var scene: PrayerScene = .dunes
    private(set) var timeOfDay: PrayerTimeOfDay = .night
    /// The page a reopened session was left on.
    private(set) var resumedPage: String?

    init(plan: PrayerSessionPlan, catalog: PrayerScriptureCatalog = .shared) {
        self.plan = plan
        self.catalog = catalog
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
            resumedPage = resume.currentPage
            scene = resume.scene
            timeOfDay = resume.timeOfDay
        } else {
            scene = PrayerScene.forDay(of: now)
            timeOfDay = PrayerTimeOfDay.at(now)
            startedAt = now
            verses = catalog.dealVerses(for: plan.topics, on: startedAt, taken: openingAndClosingVerses)
            startedWithTimer = timerIsRunning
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

    func notePrayed(_ topic: PrayerTopic) {
        prayedIDs.insert(topic.identifier)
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

    /// Readies the summary when there's anything to wrap up, with every viewed topic checked so
    /// confirming the session is one tap. Returns false when the session can just close.
    func prepareSummary() -> Bool {
        guard PrayerSessionWrapUp.showsSummary(prayed: prayedIDs, viewed: viewedIDs) else { return false }
        if !plan.isStarter {
            confirmedIDs = Set(PrayerSessionWrapUp.unmarked(topics, viewed: viewedIDs, prayed: prayedIDs).map(\.identifier))
        }
        return true
    }

    /// Topics the summary marks prayed on Done.
    var topicsToConfirm: [PrayerTopic] {
        topics.filter { confirmedIDs.contains($0.identifier) && !prayedIDs.contains($0.identifier) }
    }

    /// Topics the summary marks answered on Done.
    var topicsToMarkAnswered: [PrayerTopic] {
        topics.filter { answeredIDs.contains($0.identifier) && !$0.isAnswered }
    }

    /// Records the summary's choices once they're saved.
    func didSaveSummary(confirmed: [PrayerTopic]) {
        prayedIDs.formUnion(confirmed.map(\.identifier))
        confirmedIDs.removeAll()
    }
}

/// How a session ends. Rotation moves on only for topics counted as prayed for, so the
/// summary asks about any page the person reached without marking it.
enum PrayerSessionWrapUp {
    /// Topics whose page was reached but that weren't marked, in session order.
    static func unmarked(_ topics: [PrayerTopic], viewed: Set<String>, prayed: Set<String>) -> [PrayerTopic] {
        topics.filter { viewed.contains($0.identifier) && !prayed.contains($0.identifier) }
    }

    /// Whether ending shows the summary: anything was marked, or any topic page was reached.
    /// Closing from the welcome page just closes.
    static func showsSummary(prayed: Set<String>, viewed: Set<String>) -> Bool {
        !prayed.isEmpty || !viewed.isEmpty
    }
}
