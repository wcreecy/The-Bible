import Foundation
import Testing
@testable import Bible

@MainActor
struct PrayerPrivacyTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "PrayerPrivacyTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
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

    @Test func someoneWhoUsedTheOldLockIsToldOnceItsGone() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppStorageKey.retiredLocksPrayerList)
        defaults.set(true, forKey: AppStorageKey.prayerPrivacyNoteDismissed)

        PrayerPrivacy.retireAppLockIfNeeded(in: defaults)

        #expect(defaults.object(forKey: AppStorageKey.retiredLocksPrayerList) == nil)
        #expect(defaults.bool(forKey: AppStorageKey.prayerLockRemovalNoticePending))
        #expect(!defaults.bool(forKey: AppStorageKey.prayerPrivacyNoteDismissed))
    }

    @Test func someoneWhoNeverUsedTheOldLockGetsNoNotice() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: AppStorageKey.retiredLocksPrayerList)

        PrayerPrivacy.retireAppLockIfNeeded(in: defaults)

        #expect(defaults.object(forKey: AppStorageKey.retiredLocksPrayerList) == nil)
        #expect(!defaults.bool(forKey: AppStorageKey.prayerLockRemovalNoticePending))
    }

    @Test func aDismissedNoteStaysDismissedOnLaterLaunches() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AppStorageKey.retiredLocksPrayerList)
        PrayerPrivacy.retireAppLockIfNeeded(in: defaults)
        defaults.set(true, forKey: AppStorageKey.prayerPrivacyNoteDismissed)

        PrayerPrivacy.retireAppLockIfNeeded(in: defaults)

        #expect(defaults.bool(forKey: AppStorageKey.prayerPrivacyNoteDismissed))
    }
}
