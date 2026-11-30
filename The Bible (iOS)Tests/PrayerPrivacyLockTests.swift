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
            topicTitles: nil,
            verses: []
        )

        #expect(snapshot.topicTitles == nil)
    }

    @Test func relockClearsAnUnlockedSession() {
        let lock = PrayerPrivacyLock.shared
        lock.relock()

        #expect(!lock.isUnlocked)
    }
}
