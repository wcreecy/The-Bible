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
}
