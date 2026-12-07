import Foundation
import Testing
@testable import Bible

@MainActor
struct TodayPrayerStepTests {
    @Test
    func prayerTasksFollowTheActiveList() {
        #expect(TodayChallengeStore.eligiblePrayerOptions(activeTopicCount: 0) == [.timer, .addToList])
        #expect(TodayChallengeStore.eligiblePrayerOptions(activeTopicCount: 1) == [.timer, .guidedSession])
        #expect(TodayChallengeStore.eligiblePrayerOptions(activeTopicCount: 3) == [.timer, .guidedSession])
        #expect(TodayChallengeStore.eligiblePrayerOptions(activeTopicCount: nil) == [.timer])
    }

    @Test
    func prayerTaskSurvivesSnapshotEncoding() throws {
        let challenge = TodayChallenge(
            id: UUID(), kind: .reflection, title: "Start a guided prayer session",
            detail: "Pray through your list.", bookName: nil, chapterNumber: nil,
            gameName: nil, minimumMinutes: nil, isCompleted: false,
            prayerTask: .guidedSession
        )
        let decoded = try JSONDecoder().decode(TodayChallenge.self, from: JSONEncoder().encode(challenge))
        #expect(decoded.isGuidedPrayer)
        #expect(decoded.kind == .reflection)
    }

    @Test
    func dailyPrayerGoalUsesCombinedRecordedTime() {
        let timedSeconds = 10 * 60
        let guidedSeconds = 10 * 60
        #expect(!TodayChallengeStore.meetsPrayerGoal(
            secondsToday: timedSeconds + guidedSeconds - 1,
            minimumMinutes: 20
        ))
        #expect(TodayChallengeStore.meetsPrayerGoal(
            secondsToday: timedSeconds + guidedSeconds,
            minimumMinutes: 20
        ))
    }

    @Test
    func highlightColorChangesCompleteTheTask() {
        #expect(TodayChallengeStore.shouldRecordHighlight(previousColor: nil, selectedColor: "yellow"))
        #expect(TodayChallengeStore.shouldRecordHighlight(previousColor: "yellow", selectedColor: "blue"))
        #expect(!TodayChallengeStore.shouldRecordHighlight(previousColor: "yellow", selectedColor: "yellow"))
        #expect(!TodayChallengeStore.shouldRecordHighlight(previousColor: "yellow", selectedColor: nil))
    }

    @Test
    func existingHighlightTaskGetsShorterTitle() {
        let oldTask = TodayChallenge(
            id: UUID(), kind: .highlightVerse,
            title: "Highlight a verse to study later", detail: "Mark one verse.",
            bookName: nil, chapterNumber: nil, gameName: nil,
            minimumMinutes: nil, isCompleted: false
        )
        let repaired = TodayChallengeStore.repairedChallenge(oldTask)
        #expect(repaired.title == "Highlight a verse")
        #expect(repaired.kind == .highlightVerse)

        var legacyTask = oldTask
        legacyTask.kind = .reflection
        let repairedLegacy = TodayChallengeStore.repairedChallenge(legacyTask)
        #expect(repairedLegacy.title == "Highlight a verse")
        #expect(repairedLegacy.kind == .highlightVerse)
    }
}
