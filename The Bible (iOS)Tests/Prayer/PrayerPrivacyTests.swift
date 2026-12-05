import Foundation
import Testing
@testable import Bible

@MainActor
struct PrayerPrivacyLockTests {
    @Test func titlesAreNeverShownWhilePrayerListIsLocked() {
        #expect(!PrayerPrivacyLock.shouldShowTitles(lockEnabled: true, titlesEnabled: true))
        #expect(PrayerPrivacyLock.shouldShowTitles(lockEnabled: false, titlesEnabled: true))
    }

    @Test func widgetSnapshotOmitsTitlesByDefault() {
        let snapshot = GuidedPrayerWidgetMirror.Snapshot(
            topicCount: 2,
            lastPrayedDay: nil,
            inSessionUntil: nil,
            verses: []
        )

        #expect(snapshot.topics == nil)
        #expect(snapshot.prayedFor?.titles == nil)
        #expect(snapshot.dated == nil)
    }

    @Test func widgetSnapshotFromAnEarlierVersionStillDecodes() throws {
        let json = #"{"topicCount":3,"inSessionUntil":null,"topicTitles":null,"verses":[]}"#
        let snapshot = try JSONDecoder().decode(GuidedPrayerWidgetMirror.Snapshot.self, from: Data(json.utf8))

        #expect(snapshot.topicCount == 3)
        #expect(snapshot.topics == nil)
        #expect(snapshot.streak == nil)
    }

    @Test func relockClearsAnUnlockedSession() {
        let lock = PrayerPrivacyLock.shared
        lock.relock()

        #expect(!lock.isUnlocked)
    }
}
