import Foundation
import SwiftData
import Testing
@testable import Bible

@MainActor
struct PrayerSessionProgressTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Held for the test's lifetime: a context doesn't keep its container alive.
    private let container: ModelContainer

    init() throws {
        let schema = Schema([PrayerList.self, PrayerTopic.self])
        let configuration = ModelConfiguration(
            "PrayerSessionProgressTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            // The test host has the iCloud entitlement; keep the account's data out.
            cloudKitDatabase: .none
        )
        container = try ModelContainer(for: schema, configurations: [configuration])
    }

    private func topic(_ title: String, createdAt: Date? = nil) -> PrayerTopic {
        let topic = PrayerTopic(title: title)
        topic.createdAt = createdAt ?? now.addingTimeInterval(-10 * 86_400)
        container.mainContext.insert(topic)
        return topic
    }

    @Test func beginningTwiceKeepsWhatTheSessionHasDone() {
        let first = topic("First")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [first]))

        #expect(progress.begin(timerIsRunning: true, now: now))
        progress.didCount([first])

        #expect(!progress.begin(timerIsRunning: false, now: now.addingTimeInterval(60)))
        #expect(progress.isPrayed(first))
        #expect(progress.startedAt == now)
        #expect(progress.startedWithTimer)
        #expect(progress.verses[first.identifier] != nil)
    }

    @Test func aReopenedSessionComesBackAsItWasLeft() {
        let first = topic("First")
        let second = topic("Second")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [first, second]))
        progress.begin(timerIsRunning: true, now: now)
        progress.noteViewed(first)
        progress.didCount([first])
        progress.noteAnswered(second)
        progress.keptIDs = [second.identifier]

        let reopened = PrayerSessionProgress(plan: progress.resumePlan(currentPage: second.identifier))
        reopened.begin(timerIsRunning: false, now: now.addingTimeInterval(600))

        #expect(reopened.resumedPage == second.identifier)
        #expect(reopened.topics.map(\.identifier) == [first.identifier, second.identifier])
        #expect(reopened.isPrayed(first) && reopened.isPrayed(second))
        #expect(reopened.isAnswered(second))
        #expect(reopened.viewedIDs == [first.identifier])
        #expect(reopened.keptIDs == [second.identifier])
        #expect(reopened.verses == progress.verses)
        #expect(reopened.startedAt == now)
        #expect(reopened.startedWithTimer)
        #expect(reopened.scene == progress.scene && reopened.timeOfDay == progress.timeOfDay)
    }

    @Test func onlyTopicsCreatedDuringTheSessionJoinIt() {
        let existing = topic("Existing")
        let older = topic("Older")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [existing]))
        progress.begin(timerIsRunning: false, now: now)

        let added = topic("Added", createdAt: now.addingTimeInterval(30))
        progress.addTopicsCreatedDuringSession(from: [existing, older, added])

        #expect(progress.topics.map(\.title) == ["Existing", "Added"])
        #expect(progress.verses[added.identifier] != nil)
    }

    @Test func aStarterSessionTakesNoNewTopics() {
        let starter = topic("Starter")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [starter], isStarter: true))
        progress.begin(timerIsRunning: false, now: now)

        progress.addTopicsCreatedDuringSession(from: [topic("Added", createdAt: now.addingTimeInterval(30))])

        #expect(progress.topics.map(\.title) == ["Starter"])
    }

    @Test func everyTopicReachedCountsAsPrayedFor() {
        let first = topic("First")
        let skipped = topic("Skipped")
        let answered = topic("Answered")
        let unseen = topic("Unseen")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [first, skipped, answered, unseen]))
        progress.begin(timerIsRunning: false, now: now)
        progress.noteViewed(first)
        // Skip for Now takes a reached topic out of the session, so it isn't counted.
        progress.noteViewed(skipped)
        progress.remove(skipped)
        // Answered during the session, it was counted as it was saved.
        progress.noteViewed(answered)
        progress.noteAnswered(answered)

        #expect(progress.topicsToCount.map(\.title) == ["First"])

        progress.didCount(progress.topicsToCount)
        #expect(progress.topicsToCount.isEmpty)
        #expect(progress.prayedTopics.map(\.title) == ["First", "Answered"])
    }

    @Test func prayerTimeIsWhatTheSessionAddedAndCarriesOverWhenReopened() {
        var recorded = 600
        let progress = PrayerSessionProgress(
            plan: PrayerSessionPlan(topics: [topic("Only")]),
            recordedPrayerSeconds: { _ in recorded }
        )
        progress.begin(timerIsRunning: true, now: now)
        recorded += 300

        #expect(progress.secondsPrayed == 300)

        let reopened = PrayerSessionProgress(
            plan: progress.resumePlan(currentPage: nil),
            recordedPrayerSeconds: { _ in recorded }
        )
        reopened.begin(timerIsRunning: false, now: now.addingTimeInterval(900))
        recorded += 120
        #expect(reopened.secondsPrayed == 420)

        // Prayer time deleted mid-session never shows as negative.
        recorded = 0
        #expect(reopened.secondsPrayed == 0)
    }

    @Test func theSummaryNamesUpToThreeTopicsAndCountsTheRest() {
        #expect(PrayerSessionSummaryView.titlesText(["A", "B"]) == "A and B")
        #expect(PrayerSessionSummaryView.titlesText(["A", "B", "C", "D", "E"]) == "A, B, C, and 2 more")
    }

    @Test func closingBeforeAnyTopicHasNoSummary() {
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [topic("Only")]))
        progress.begin(timerIsRunning: false, now: now)

        #expect(!PrayerSessionWrapUp.showsSummary(prayed: progress.prayedIDs, viewed: progress.viewedIDs))
        #expect(progress.topicsToCount.isEmpty)
    }

    @Test func removingATopicTakesItOutOfTheSession() {
        let kept = topic("Kept")
        let skipped = topic("Skipped")
        let progress = PrayerSessionProgress(plan: PrayerSessionPlan(topics: [kept, skipped]))
        progress.begin(timerIsRunning: false, now: now)

        progress.remove(skipped)

        #expect(progress.topics.map(\.title) == ["Kept"])
    }
}
