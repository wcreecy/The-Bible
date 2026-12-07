import Foundation
import Testing
@testable import Bible

/// Reading and prayer stats synced between simulated devices through the real merge code.
/// See `SimulatedICloud` for how devices are simulated.
@MainActor
@Suite(.serialized)
struct MultiDeviceSyncTests {
    private let today = Date()

    @Test
    func spacedReviewProgressSurvivesAnOfflineDeviceSync() throws {
        let missedAt = Date().addingTimeInterval(-2 * 86_400)
        let phone = MissedGameQuestionStore(entries: [])
        phone.record(game: .bibleQuiz, bookNames: ["John"], topic: "Test", questionID: "q1", date: missedAt)
        let tablet = MissedGameQuestionStore(entries: phone.cloudPayload().entries)
        let stale = tablet.cloudPayload()
        phone.resolveReviewQuestion(game: .bibleQuiz, questionID: "q1")
        let downloaded = try JSONDecoder().decode(MissedGameQuestionStore.CloudPayload.self,
            from: JSONEncoder().encode(phone.cloudPayload()))
        tablet.merge(downloaded)
        phone.merge(stale)
        let mode = MissedGameQuestionStore.ReviewMode(game: .bibleQuiz)
        #expect(phone.dueCount(for: mode) == 0)
        #expect(tablet.dueCount(for: mode) == 0)
        #expect(Set(phone.cloudPayload().entries) == Set(tablet.cloudPayload().entries))
        #expect(tablet.cloudPayload().entries.first?.successfulReviews == 1)
    }

    /// Turning off Time to Listen on one device turns it off on the others, and a later
    /// change on another device wins over it.
    @Test
    func timeToListenFollowsTheMostRecentChange() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let key = AppStorageKey.prayerSessionTimeToListen

        func set(_ isOn: Bool, on device: SimulatedDevice) {
            device.run {
                SyncStorage.defaults.set(isOn, forKey: key)
                iCloudSyncCoordinator.shared.writeLocalTimestampNow(for: key)
                iCloudSyncCoordinator.shared.mirrorLocalKeyToKVS(key)
            }
        }
        func value(on device: SimulatedDevice) -> Bool? {
            device.run { SyncStorage.defaults.object(forKey: key) as? Bool }
        }

        set(false, on: phone)
        #expect(iCloud.settle() != nil)
        #expect(value(on: tablet) == false)

        Thread.sleep(forTimeInterval: 0.01)
        set(true, on: tablet)
        #expect(iCloud.settle() != nil)
        #expect(value(on: phone) == true)
    }

    // MARK: - Helpers

    private let calendar = ActivityDayStore.calendar

    private func date(_ daysAgo: Int) -> Date {
        calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
    }

    private func dayKey(_ daysAgo: Int) -> String {
        BibleStatsStore.isoDateString(date(daysAgo), calendar: calendar)
    }

    /// Reads for `seconds` on the day `daysAgo` days before today.
    private func read(_ seconds: Int = 60, daysAgo: Int = 0, on device: SimulatedDevice) {
        device.act {
            ActivityDayStore.reading.addTime(seconds, on: date(daysAgo))
        }
    }

    private func pray(_ seconds: Int = 60, daysAgo: Int = 0, on device: SimulatedDevice) {
        device.act {
            ActivityDayStore.prayer.addTime(seconds, on: date(daysAgo))
        }
    }

    private func readingDays(on device: SimulatedDevice) -> Set<String> {
        device.run { ActivityDayStore.reading.load().days }
    }

    private func prayerDays(on device: SimulatedDevice) -> Set<String> {
        device.run { ActivityDayStore.prayer.load().days }
    }

    private func readingDayCounts(on devices: [SimulatedDevice]) -> [Int] {
        devices.map { readingDays(on: $0).count }
    }

    private func prayerDayCounts(on devices: [SimulatedDevice]) -> [Int] {
        devices.map { prayerDays(on: $0).count }
    }

    // MARK: - Days on every device

    @Test
    func daysReadOnTwoOfflineDevicesAreReadOnBoth() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        phone.isOnline = false
        tablet.isOnline = false

        read(daysAgo: 1, on: phone)
        read(daysAgo: 0, on: tablet)
        // The same day on both counts once.
        read(daysAgo: 0, on: phone)
        phone.isOnline = true
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: phone) == [dayKey(1), dayKey(0)])
        #expect(readingDays(on: tablet) == readingDays(on: phone))
    }

    @Test
    func devicesSyncingInAnyOrderConverge() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")

        read(daysAgo: 3, on: phone)
        read(daysAgo: 2, on: tablet)
        read(daysAgo: 1, on: laptop)
        // Delayed delivery: the laptop and tablet sync before the phone does.
        laptop.sync()
        tablet.sync()
        phone.sync()

        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, tablet, laptop]) == [3, 3, 3])
    }

    @Test
    func deliveringTheSameChangesTwiceChangesNothing() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(daysAgo: 1, on: phone)
        pray(on: phone)
        read(on: tablet)
        iCloud.settle()

        let keys = iCloudSyncCoordinator.bibleStatsKeys + iCloudSyncCoordinator.activityDayKeys
        tablet.deliver(keys)
        tablet.deliver(keys)

        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, tablet]) == [2, 2])
        #expect(prayerDayCounts(on: [phone, tablet]) == [1, 1])
    }

    @Test
    func aDayCountsAfterAMinuteOnOneDevice() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")

        // Less than a minute anywhere doesn't count; a minute in pieces does.
        read(30, on: phone)
        pray(59, on: tablet)
        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, tablet]) == [0, 0])
        #expect(prayerDayCounts(on: [phone, tablet]) == [0, 0])

        read(30, on: phone)
        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, tablet]) == [1, 1])
    }

    /// All three write the same shared key at once, so each upload replaces the others' for a
    /// moment. Nothing is lost: each device keeps its days and publishes them again whenever
    /// the cloud copy lacks any, until every copy holds them all.
    @Test
    func threeDevicesWritingAtOnceConverge() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let devices = ["phone", "tablet", "laptop"].map { iCloud.addDevice($0) }
        for (index, device) in devices.enumerated() {
            read(daysAgo: index, on: device)
            pray(daysAgo: index, on: device)
        }

        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: devices) == [3, 3, 3])
        #expect(prayerDayCounts(on: devices) == [3, 3, 3])
    }

    /// The Amen screen tells a prayer's length from this device's running total, which keeps
    /// counting past midnight and starts over when prayer days are deleted.
    @Test
    func thisDevicesPrayerTotalCarriesAcrossDays() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        pray(300, daysAgo: 1, on: phone)
        pray(120, daysAgo: 0, on: phone)

        #expect(phone.run { ActivityDayStore.prayer.localTotalSeconds() } == 420)
        #expect(phone.run { ActivityDayStore.prayer.secondsToday(now: today) } == 120)

        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerDays() }
        #expect(phone.run { ActivityDayStore.prayer.localTotalSeconds() } == 0)
    }

    // MARK: - Bringing older versions' time in as days

    /// What a version that counted minutes uploads, stamped with no reset (epoch 0).
    private func olderVersionUploads<Value: Encodable>(_ value: Value, forKey key: String, in iCloud: SimulatedICloud) throws {
        iCloud.server[key] = ResetStampedValue.make(try JSONEncoder().encode(value), epoch: 0)
    }

    /// A device's reading record as an 8.8 device writes it.
    private struct OlderReadingRecord: Encodable {
        var installation: String
        var updated = Date()
        var days: [String: [String: Int]]
    }

    /// A device's prayer and study time record as an 8.8 device writes it.
    private struct OlderTimeRecord: Encodable {
        var installation: String
        var updated = Date()
        var records: [String: [String: Int]]
    }

    @Test
    func aDeviceOnAnOlderVersionStillAddsItsDays() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(daysAgo: 0, on: phone)
        iCloud.settle()

        // An older iPad reads and prays two days ago, in two books, and uploads its records.
        try olderVersionUploads(
            OlderReadingRecord(installation: "OLD-IPAD", days: [dayKey(2): ["John": 40, "Acts": 40]]),
            forKey: "readingLedger_v1_OLDIPAD0",
            in: iCloud
        )
        try olderVersionUploads(
            OlderTimeRecord(installation: "OLD-IPAD", records: ["prayerContributionsV1": [dayKey(2): 300], "studyContributionsV1": [dayKey(3): 600]]),
            forKey: "timeLedger_v1_OLDIPAD0",
            in: iCloud
        )

        #expect(iCloud.settle() != nil)
        // 40 + 40 seconds is a reading day; study timer time isn't prayer.
        #expect(readingDays(on: tablet) == [dayKey(0), dayKey(2)])
        #expect(prayerDays(on: phone) == [dayKey(2)])
        #expect(prayerDays(on: tablet) == [dayKey(2)])
        // Nothing an older version writes is ever removed; it would only write it again.
        #expect(iCloud.server["readingLedger_v1_OLDIPAD0"] != nil)
        #expect(iCloud.server["timeLedger_v1_OLDIPAD0"] != nil)
    }

    @Test
    func theSameTimeInTwoOlderCopiesIsCountedOnce() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")

        // 40 seconds in both a device's record and the retired record is the same 40 seconds.
        try olderVersionUploads(
            OlderReadingRecord(installation: "OLD-IPAD", days: [dayKey(1): ["John": 40]]),
            forKey: "readingLedger_v1_OLDIPAD0",
            in: iCloud
        )
        try olderVersionUploads(
            [dayKey(1): ["John": ["OLD-IPAD": 40]]],
            forKey: "readingLedger_v1_retired",
            in: iCloud
        )

        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: phone).isEmpty)
    }

    @Test
    func olderTimeFromBeforeAResetIsNotBroughtBack() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        try olderVersionUploads(
            [dayKey(1): ["John": ["OLD-IPAD": 600]]],
            forKey: "readingTimeContributionsV2",
            in: iCloud
        )
        iCloud.settle()
        #expect(readingDays(on: phone) == [dayKey(1)])

        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: phone).isEmpty)

        // An older version's upload after the reset, stamped with it, comes in.
        let epoch = phone.run { iCloudSyncCoordinator.shared.currentResetEpoch(.reading) }
        iCloud.server["readingTimeContributionsV2"] = ResetStampedValue.make(
            try JSONEncoder().encode([dayKey(0): ["John": ["OLD-IPAD": 90]]]),
            epoch: epoch
        )
        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: phone) == [dayKey(0)])
    }

    @Test
    func thisDevicesOwnHistoryIsBroughtInOnce() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        try phone.run {
            let defaults = SyncStorage.defaults
            defaults.set(try JSONEncoder().encode([
                dayKey(3): ["Psalms": ["phone-id": 1_800]],
                dayKey(2): ["Psalms": ["phone-id": 20]]
            ]), forKey: AppStorageKey.readingTimeContributionsV2)
            defaults.set(try JSONEncoder().encode([dayKey(1): ["phone-id": 120]]), forKey: "prayerContributionsV1")
            // Folded history: a 3-day run ending the day before the cutoff, and a best of 9.
            defaults.set(try JSONEncoder().encode(LegacyArchive(cutoff: dayKey(10), streakRunAtCutoff: 3, bestStreak: 9)),
                         forKey: AppStorageKey.readingHistoryArchiveV1)

            LegacyStatsImporter.importLocalHistoryIfNeeded()
        }

        let reading = phone.run { ActivityDayStore.reading.load() }
        #expect(reading.days == [dayKey(3), dayKey(11), dayKey(12), dayKey(13)])
        #expect(reading.earlierBestStreak == 9)
        #expect(prayerDays(on: phone) == [dayKey(1)])
        // Someone who had stats is told, once, how they changed.
        #expect(phone.run { SyncStorage.defaults.bool(forKey: AppStorageKey.statsChangeNoticePendingV1) })

        // A second launch doesn't bring it in again, so a reset since then stays a reset.
        phone.run {
            ActivityDayStore.reading.clearLocal()
            LegacyStatsImporter.importLocalHistoryIfNeeded()
        }
        #expect(readingDays(on: phone).isEmpty)
    }

    @Test
    func aNewInstallIsNotToldAboutTheStatsChange() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        phone.run { LegacyStatsImporter.importLocalHistoryIfNeeded() }
        #expect(!phone.run { SyncStorage.defaults.bool(forKey: AppStorageKey.statsChangeNoticePendingV1) })
    }

    // MARK: - Devices restored from a backup

    @Test
    func theSameDeviceKeepsItsInstallationID() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let first = phone.run { BibleStatsStore.shared.installationID }
        read(on: phone)
        #expect(phone.run { BibleStatsStore.shared.installationID } == first)

        let newPhone = iCloud.addDevice("new phone", restoredFrom: phone)
        #expect(newPhone.run { BibleStatsStore.shared.installationID } != first)
    }

    // MARK: - Chapter progress

    private func see(_ verses: [Int], of chapter: Int = 3, in book: String = "John",
                     totalVerses: Int = 36, at date: Date, on device: SimulatedDevice) {
        device.act {
            BibleStatsStore.shared.markVersesSeen(Set(verses.map {
                SeenVerseUpdate(bookName: book, chapter: chapter, verse: $0, totalVerses: totalVerses)
            }), date: date)
        }
    }

    private func seenVerses(of chapter: Int = 3, in book: String = "John", on device: SimulatedDevice) -> Set<Int> {
        device.run { BibleStatsStore.shared.loadSeenVerses(bookName: book, chapter: chapter) }
    }

    private func completionDate(of key: String, on device: SimulatedDevice) -> Date? {
        device.run { BibleStatsStore.shared.loadChapterCompletionDates()[key] }
    }

    private func isVisited(_ key: String, on device: SimulatedDevice) -> Bool {
        device.run { BibleStatsStore.shared.loadVisitedChapters().contains(key) }
    }

    @Test
    func versesSeenOnEachDeviceAreSeenOnAll() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        see([1, 2], at: today, on: phone)
        see([2, 3], at: today, on: tablet)
        see([16], at: today, on: laptop)

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet, laptop] {
            #expect(seenVerses(on: device) == [1, 2, 3, 16])
        }
    }

    @Test
    func aChapterFinishedAcrossDevicesKeepsTheEarliestCompletionDate() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let earlier = today.addingTimeInterval(-3_600)
        phone.isOnline = false
        tablet.isOnline = false
        // Each device finishes the chapter on its own, an hour apart.
        see([1, 2, 3], of: 1, in: "Jude", totalVerses: 3, at: today, on: phone)
        see([1, 2, 3], of: 1, in: "Jude", totalVerses: 3, at: earlier, on: tablet)
        phone.isOnline = true
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet] {
            #expect(completionDate(of: "Jude:1", on: device) == earlier)
            #expect(isVisited("Jude:1", on: device))
        }
    }

    @Test
    func aChapterFinishedOnOneDeviceIsFinishedOnAll() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        // Neither device sees the whole chapter, but together they do. Completion is
        // recorded where it happened, so only the phone finishing it counts.
        see([1, 2], of: 1, in: "Jude", totalVerses: 3, at: today, on: tablet)
        iCloud.settle()
        see([3], of: 1, in: "Jude", totalVerses: 3, at: today, on: phone)

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet] {
            #expect(seenVerses(of: 1, in: "Jude", on: device) == [1, 2, 3])
            #expect(isVisited("Jude:1", on: device))
            #expect(completionDate(of: "Jude:1", on: device) == today)
        }
    }

    @Test
    func markingAChapterUnreadReachesAnOfflineDeviceThatStillHasItsVerses() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        let readDate = today.addingTimeInterval(-600)
        see([1, 2, 3], of: 1, in: "Jude", totalVerses: 3, at: readDate, on: phone)
        iCloud.settle()
        #expect(isVisited("Jude:1", on: laptop))

        laptop.isOnline = false
        phone.act { BibleStatsStore.shared.markChapterUnread(bookName: "Jude", chapter: 1, date: today) }
        iCloud.settle()
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet, laptop] {
            #expect(seenVerses(of: 1, in: "Jude", on: device).isEmpty)
            #expect(!isVisited("Jude:1", on: device))
            #expect(completionDate(of: "Jude:1", on: device) == nil)
        }
    }

    @Test
    func versesSeenAfterAChapterIsMarkedUnreadStillCount() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        see([1, 2, 3], of: 1, in: "Jude", totalVerses: 3, at: today.addingTimeInterval(-600), on: phone)
        iCloud.settle()
        phone.act {
            BibleStatsStore.shared.markChapterUnread(bookName: "Jude", chapter: 1, date: today.addingTimeInterval(-300))
        }
        iCloud.settle()

        // The tablet reads the chapter again after it was marked unread.
        see([1], of: 1, in: "Jude", totalVerses: 3, at: today, on: tablet)

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet] {
            #expect(seenVerses(of: 1, in: "Jude", on: device) == [1])
            #expect(!isVisited("Jude:1", on: device))
        }
    }

    // MARK: - Resets

    @Test
    func aReadingResetReachesAnOfflineDeviceAndKeepsNewerReading() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        read(daysAgo: 3, on: phone)
        read(daysAgo: 2, on: tablet)
        read(daysAgo: 1, on: laptop)
        iCloud.settle()
        #expect(readingDayCounts(on: [phone, tablet, laptop]) == [3, 3, 3])

        // The laptop goes offline still holding all three days; the phone resets.
        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        #expect(readingDayCounts(on: [phone, tablet]) == [0, 0])

        // The tablet reads after the reset, then the laptop reconnects.
        read(on: tablet)
        iCloud.settle()
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: laptop) == [dayKey(0)])
        #expect(readingDayCounts(on: [phone, tablet, laptop]) == [1, 1, 1])
    }

    @Test
    func aPrayerResetReachesAnOfflineDeviceAndKeepsNewerPrayer() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        pray(daysAgo: 2, on: phone)
        pray(daysAgo: 1, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerDays() }
        iCloud.settle()
        pray(on: tablet)
        iCloud.settle()
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(prayerDays(on: laptop) == [dayKey(0)])
        #expect(prayerDayCounts(on: [phone, tablet, laptop]) == [1, 1, 1])
    }

    @Test
    func aResetDoesNotTouchTheOtherKindOfStats() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(on: phone)
        pray(on: tablet)
        iCloud.settle()

        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerDays() }

        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, tablet]) == [1, 1])
        #expect(prayerDayCounts(on: [phone, tablet]) == [0, 0])
    }

    @Test
    func anOutOfDateUploadDoesNotHideReadingRecordedSinceTheReset() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        read(daysAgo: 2, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        read(on: tablet)
        iCloud.settle()
        // Not knowing about the reset, the laptop reads too. When it reconnects, its upload,
        // stamped with the old reset, replaces the tablet's newer value on the server.
        read(daysAgo: 1, on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingDays(on: phone) == [dayKey(0)])
        #expect(readingDayCounts(on: [phone, tablet, laptop]) == [1, 1, 1])
    }

    @Test
    func anOutOfDateUploadDoesNotHidePrayerRecordedSinceTheReset() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        pray(daysAgo: 2, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerDays() }
        iCloud.settle()
        pray(on: tablet)
        iCloud.settle()
        pray(daysAgo: 1, on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(prayerDays(on: phone) == [dayKey(0)])
        #expect(prayerDayCounts(on: [phone, tablet, laptop]) == [1, 1, 1])
    }

    // MARK: - WORD Daily results

    private func finishDaily(_ day: String, _ result: WordleDailyResult, on device: SimulatedDevice) {
        device.run {
            let key = AppStorageKey.wordleDailyResultMap
            var map = (try? JSONDecoder().decode([String: WordleDailyResult].self,
                from: SyncStorage.defaults.data(forKey: key) ?? Data())) ?? [:]
            map[day] = result
            SyncStorage.defaults.set(try? JSONEncoder().encode(map), forKey: key)
            iCloudSyncCoordinator.shared.mirrorLocalKeyToKVS(key)
        }
    }

    private func dailyResults(on device: SimulatedDevice) -> [String: WordleDailyResult] {
        device.run { WordleGameViewModel.dailyResults(defaults: SyncStorage.defaults) }
    }

    /// Each day's guesses and Hard Mode flag outlive a merge, so a past Daily can still be
    /// shared from any device.
    @Test
    func wordDailyResultsKeepTheirGuessesAndHardModeAcrossDevices() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let monday = WordleDailyResult(won: true, guesses: 2, elapsed: 60, word: "GRACE",
                                       guessWords: ["FAITH", "GRACE"], hardMode: true)
        let tuesday = WordleDailyResult(won: false, guesses: 6, elapsed: 300, word: "MERCY",
                                        guessWords: ["ANGEL", "CROSS", "MOSES", "DAVID", "PEACE", "GLORY"],
                                        hardMode: false)
        let yesterday = GameStats.localDayKey(for: today.addingTimeInterval(-86_400))
        let todayKey = GameStats.localDayKey(for: today)
        finishDaily(yesterday, monday, on: phone)
        iCloud.settle()
        finishDaily(todayKey, tuesday, on: tablet)

        #expect(iCloud.settle() != nil)
        let expected = [yesterday: monday, todayKey: tuesday]
        #expect(dailyResults(on: phone) == expected)
        #expect(dailyResults(on: tablet) == expected)
    }

    /// Days older than the Daily calendar's year are dropped when results arrive, so an old
    /// upload can't grow the synced map past its budget.
    @Test
    func wordDailyResultsOlderThanAYearAreDroppedWhenMerged() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let result = WordleDailyResult(won: true, guesses: 3, elapsed: 90, word: "FAITH",
                                       guessWords: ["GRACE", "MERCY", "FAITH"], hardMode: false)
        let todayKey = GameStats.localDayKey(for: today)
        let oldDay = GameStats.localDayKey(for: today.addingTimeInterval(-400 * 86_400))
        // As an older version would have uploaded it, with a day past the cutoff.
        finishDaily(oldDay, result, on: phone)
        finishDaily(todayKey, result, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(dailyResults(on: tablet) == [todayKey: result])
    }

    /// A known limit: a device can't tell days it read before hearing about a reset from
    /// days before it, so reading done on a device before it hears about the reset is
    /// cleared with the rest.
    @Test
    func readingOnADeviceThatHasNotHeardOfTheResetIsCleared() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let laptop = iCloud.addDevice("laptop")
        read(daysAgo: 1, on: phone)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        read(on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingDayCounts(on: [phone, laptop]) == [0, 0])
    }

    // MARK: - Game records and iCloud's key limit

    private let tapStreak = "bookorderPersistentStreak_tap_ot_easy"
    private let tapBestStreak = "bookorderPersistentBestStreak_tap_ot_easy"
    private let bestScore = GameBestScore.Kind.quiz.key(difficulty: "easy")
    private let bestTime = GameBestTime.crosswordKey(difficulty: "easy", largeBoard: false)

    /// Saves a record on a device, stamped as the games stamp it, and pushes it.
    private func saveRecord(_ value: Int, forKey key: String, updated: Double, on device: SimulatedDevice) {
        device.run {
            let coordinator = iCloudSyncCoordinator.shared
            coordinator.defaults.set(value, forKey: key)
            coordinator.defaults.set(updated, forKey: coordinator.tsKey(for: key))
            coordinator.mirrorLocalKeyToKVS(key)
        }
    }

    private func record(_ key: String, on device: SimulatedDevice) -> Int {
        device.run { iCloudSyncCoordinator.shared.defaults.integer(forKey: key) }
    }

    private func cloudGameRecords(in iCloud: SimulatedICloud) throws -> iCloudSyncCoordinator.GameRecords {
        let data = try #require(iCloud.server[iCloudSyncCoordinator.gameRecordsKVSKey] as? Data)
        return try JSONDecoder().decode(iCloudSyncCoordinator.GameRecords.self, from: data)
    }

    /// iCloud allows 1,024 keys. A streak, best score, or best time that's 0 everywhere
    /// reads the same as a missing one, so pushing it, as every push to the background does,
    /// writes no key.
    @Test
    func recordsNeverPlayedTakeNoICloudKeys() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        phone.run {
            let coordinator = iCloudSyncCoordinator.shared
            for key in iCloudSyncCoordinator.allPersistentStreakKeys {
                coordinator.mirrorLocalKeyToKVS(key)
            }
            // Devices also hold zeros downloaded before records were grouped.
            for key in iCloudSyncCoordinator.allPersistentStreakKeys {
                coordinator.defaults.set(0, forKey: key)
                coordinator.mirrorLocalKeyToKVS(key)
            }
        }

        iCloud.settle()
        #expect(iCloud.server.isEmpty)
    }

    /// Every game, mode, section, and difficulty has its own records, several hundred in
    /// all. However many there are, or are added later, they sync in one key.
    @Test
    func everyGameRecordSyncsInOneKey() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let keys = iCloudSyncCoordinator.gameRecordKeySet
        for key in keys {
            saveRecord(3, forKey: key, updated: 100, on: phone)
        }

        #expect(iCloud.settle() != nil)
        #expect(Set(iCloud.server.keys) == [iCloudSyncCoordinator.gameRecordsKVSKey])
        #expect(try cloudGameRecords(in: iCloud).count == keys.count)
        #expect(keys.filter { record($0, on: tablet) != 3 }.isEmpty)
    }

    @Test
    func aBrokenStreakReplacesAnOlderLongerOne() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        saveRecord(5, forKey: tapStreak, updated: 100, on: phone)
        saveRecord(5, forKey: tapBestStreak, updated: 100, on: phone)
        iCloud.settle()

        saveRecord(0, forKey: tapStreak, updated: 200, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(record(tapStreak, on: phone) == 0)
        #expect(record(tapStreak, on: tablet) == 0)
        #expect(record(tapBestStreak, on: phone) == 5)
    }

    @Test
    func devicesPlayingOfflineAgreeOnTheLaterStreak() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        phone.isOnline = false
        tablet.isOnline = false
        saveRecord(3, forKey: tapStreak, updated: 300, on: phone)
        saveRecord(7, forKey: tapStreak, updated: 250, on: tablet)
        phone.isOnline = true
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(record(tapStreak, on: phone) == 3)
        #expect(record(tapStreak, on: tablet) == 3)
    }

    /// Bests never go down in a merge, whichever device saved last.
    @Test
    func bestsKeepTheHigherScoreAndStreakAndTheFasterTime() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        phone.isOnline = false
        tablet.isOnline = false
        saveRecord(10, forKey: bestScore, updated: 300, on: phone)
        saveRecord(8, forKey: tapBestStreak, updated: 300, on: phone)
        saveRecord(90, forKey: bestTime, updated: 300, on: phone)
        saveRecord(15, forKey: bestScore, updated: 200, on: tablet)
        saveRecord(12, forKey: tapBestStreak, updated: 200, on: tablet)
        saveRecord(60, forKey: bestTime, updated: 200, on: tablet)
        phone.isOnline = true
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        for device in [phone, tablet] {
            #expect(record(bestScore, on: device) == 15)
            #expect(record(tapBestStreak, on: device) == 12)
            #expect(record(bestTime, on: device) == 60)
        }
    }

    /// Versions before the shared key upload each record as its own key. A current device
    /// merges them as they arrive, but only removes them in its launch sweep, so it never
    /// answers an older device's upload with a removal it would upload again.
    @Test
    func recordsAnOlderVersionUploadedAreMergedThenSweptAtLaunch() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let tablet = iCloud.addDevice("tablet")
        iCloud.server[tapStreak] = NSNumber(value: 7)
        iCloud.server["__ts__" + tapStreak] = NSNumber(value: 50.0)
        iCloud.server[bestTime] = NSNumber(value: 80)
        iCloud.server["bookorderStreaks_v1"] = Data("{}".utf8)

        #expect(iCloud.settle() != nil)
        #expect(record(tapStreak, on: tablet) == 7)
        #expect(record(bestTime, on: tablet) == 80)
        #expect(iCloud.server[tapStreak] != nil)

        tablet.run { iCloudSyncCoordinator.shared.sweepRetiredGameRecordKeys() }
        #expect(iCloud.settle() != nil)
        #expect(Set(iCloud.server.keys) == [iCloudSyncCoordinator.gameRecordsKVSKey])
        #expect(try cloudGameRecords(in: iCloud)[tapStreak] == GameRecordEntry(value: 7, updated: 50))

        // A new device gets them from the shared key alone.
        let phone = iCloud.addDevice("phone")
        #expect(iCloud.settle() != nil)
        #expect(record(tapStreak, on: phone) == 7)
        #expect(record(bestTime, on: phone) == 80)

        // An older device uploads a slower time again: it changes nothing, and goes at the
        // next sweep.
        iCloud.server[bestTime] = NSNumber(value: 120)
        #expect(iCloud.settle() != nil)
        #expect(record(bestTime, on: phone) == 80)
        #expect(record(bestTime, on: tablet) == 80)
        phone.run { iCloudSyncCoordinator.shared.sweepRetiredGameRecordKeys() }
        #expect(iCloud.settle() != nil)
        #expect(Set(iCloud.server.keys) == [iCloudSyncCoordinator.gameRecordsKVSKey])
    }

    /// A reset here removes the shared key from iCloud, and a reset from another device
    /// removes it here. (A full reset also clears the game ledger, which uses the real
    /// store, so it isn't run here.)
    @Test
    func bothGameResetsRemoveTheGameRecords() {
        let key = iCloudSyncCoordinator.gameRecordsKVSKey
        #expect(iCloudSyncCoordinator.resettableSyncedGameDataKeys.contains(key))
        #expect(iCloudSyncCoordinator.allKnownGameDataKeySet.contains(key))
    }
}
