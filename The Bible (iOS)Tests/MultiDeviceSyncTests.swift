import Foundation
import Testing
@testable import Bible

/// Reading and prayer stats synced between simulated devices through the real merge code.
/// See `SimulatedICloud` for how devices are simulated.
@MainActor
@Suite(.serialized)
struct MultiDeviceSyncTests {
    private let today = Date()

    // MARK: - Helpers

    private func read(_ seconds: Int, of book: String = "John", on device: SimulatedDevice) {
        device.act {
            BibleStatsStore.shared.addReadingTime(bookName: book, seconds: seconds, on: today)
        }
    }

    private func pray(_ seconds: Int, on device: SimulatedDevice) {
        let end = Date()
        device.act {
            PrayerStatsStore.shared.record(from: end.addingTimeInterval(-Double(seconds)), to: end)
        }
    }

    private func readingSeconds(on device: SimulatedDevice) -> Int {
        device.run { BibleStatsStore.shared.loadDailyTotals().values.reduce(0, +) }
    }

    private func prayerSeconds(on device: SimulatedDevice) -> Int {
        device.run { PrayerStatsStore.shared.allTimeSeconds }
    }

    private func readingSeconds(on devices: [SimulatedDevice]) -> [Int] {
        devices.map { readingSeconds(on: $0) }
    }

    private func prayerSeconds(on devices: [SimulatedDevice]) -> [Int] {
        devices.map { prayerSeconds(on: $0) }
    }

    // MARK: - Concurrent and delayed activity

    @Test
    func readingOnTwoOfflineDevicesAddsUpOnBoth() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        phone.isOnline = false
        tablet.isOnline = false

        read(60, on: phone)
        read(120, on: tablet)
        phone.isOnline = true
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [180, 180])
    }

    @Test
    func devicesSyncingInAnyOrderConverge() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")

        read(10, of: "Genesis", on: phone)
        read(20, of: "John", on: tablet)
        read(30, of: "John", on: laptop)
        // Delayed delivery: the laptop and tablet sync before the phone does.
        laptop.sync()
        tablet.sync()
        phone.sync()

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet, laptop]) == [60, 60, 60])
    }

    @Test
    func deliveringTheSameChangesTwiceChangesNothing() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(45, on: phone)
        pray(30, on: phone)
        read(15, on: tablet)
        iCloud.settle()

        let keys = iCloudSyncCoordinator.bibleStatsKeys + iCloudSyncCoordinator.prayerStatsKeys
        tablet.deliver(keys)
        tablet.deliver(keys)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [60, 60])
        #expect(prayerSeconds(on: [phone, tablet]) == [30, 30])
    }

    @Test
    func prayerTimeFromEveryDeviceAddsUp() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        tablet.isOnline = false

        pray(300, on: phone)
        pray(120, on: tablet)
        tablet.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet]) == [420, 420])
    }

    // MARK: - Derived reading totals

    /// With per-device contributions saved, every total is computed from them and the
    /// archive. The older shared totals keys aren't read, so they don't need to sync.
    @Test
    func readingTotalsComeFromContributionsNotTheOlderTotalsKeys() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(60, of: "John", on: phone)
        read(40, of: "Genesis", on: tablet)
        iCloud.settle()

        // Contradictory values in the older keys change nothing.
        let day = BibleStatsStore.isoDateString(today)
        tablet.run {
            let store = BibleStatsStore.shared
            store.saveJSON(["John": 9_999], key: BibleStatsStore.Defaults.keyTotals)
            store.saveJSON([day: 9_999], key: BibleStatsStore.Defaults.keyDailyTotals)
            store.saveJSON([day: ["John": 9_999]], key: BibleStatsStore.Defaults.keyDailyTotalsByBook)
        }

        for device in [phone, tablet] {
            device.run {
                let store = BibleStatsStore.shared
                #expect(store.loadTotals() == ["John": 60, "Genesis": 40])
                #expect(store.loadDailyTotals() == [day: 100])
                #expect(store.loadDailyTotalsByBook() == [day: ["John": 60, "Genesis": 40]])
            }
        }
    }

    /// A device updated from a version that kept only the shared totals keys still shows
    /// that history after another device's contributions arrive.
    @Test
    func anUpdatedDeviceKeepsItsOlderReadingHistory() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let updated = iCloud.addDevice("updated")
        let day = BibleStatsStore.isoDateString(today)
        updated.run {
            let store = BibleStatsStore.shared
            store.saveJSON(["Psalms": 100], key: BibleStatsStore.Defaults.keyTotals)
            store.saveJSON([day: 100], key: BibleStatsStore.Defaults.keyDailyTotals)
            store.saveJSON([day: ["Psalms": 100]], key: BibleStatsStore.Defaults.keyDailyTotalsByBook)
        }

        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, updated]) == [160, 160])
    }

    /// History an older version left in the shared totals keys is imported once by a new
    /// device, then reaches the others through its contributions. Current versions only
    /// read those keys; they never republish them.
    @Test
    func aNewDeviceImportsHistoryAnOlderVersionLeftInICloud() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        // Older versions upload bare, unstamped values.
        let legacy: [String: Data] = [
            BibleStatsStore.Defaults.keyTotals: try JSONEncoder().encode(["Psalms": 100]),
            BibleStatsStore.Defaults.keyDailyTotals: try JSONEncoder().encode([day: 100]),
            BibleStatsStore.Defaults.keyDailyTotalsByBook: try JSONEncoder().encode([day: ["Psalms": 100]])
        ]
        for (key, data) in legacy {
            iCloud.server[key] = data
        }
        let phone = iCloud.addDevice("phone")
        // The tablet was updated from an older version and has history of its own.
        let tablet = iCloud.addDevice("tablet")
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        tablet.run {
            let store = BibleStatsStore.shared
            store.saveJSON(["Genesis": 50], key: BibleStatsStore.Defaults.keyTotals)
            store.saveJSON([yesterday: 50], key: BibleStatsStore.Defaults.keyDailyTotals)
            store.saveJSON([yesterday: ["Genesis": 50]], key: BibleStatsStore.Defaults.keyDailyTotalsByBook)
        }
        iCloud.settle()
        #expect(readingSeconds(on: [phone, tablet]) == [100, 150])

        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [210, 210])
        for (key, data) in legacy {
            #expect(iCloud.server[key] as? Data == data)
        }
    }

    // MARK: - Per-device reading records

    private var ledgerPrefix: String { iCloudSyncCoordinator.readingLedgerKeyPrefix }

    private func deviceLedgerKeys(in iCloud: SimulatedICloud) -> Set<String> {
        Set(iCloud.server.keys.filter {
            $0.hasPrefix(ledgerPrefix) && $0 != iCloudSyncCoordinator.retiredReadingLedgerKey
        })
    }

    /// A device's reading record as the server holds it.
    private func ledgerRecord(_ key: String, in iCloud: SimulatedICloud) throws -> ReadingLedgerRecord {
        guard case .current(let data) = ResetStampedValue.read(iCloud.server[key], currentEpoch: 0) else {
            throw CocoaError(.coderValueNotFound)
        }
        return try JSONDecoder().decode(ReadingLedgerRecord.self, from: data)
    }

    private func installationID(of device: SimulatedDevice) -> String {
        device.run { BibleStatsStore.shared.installationID }
    }

    @Test
    func eachDevicePublishesOnlyItsOwnReading() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let devices = ["phone", "tablet", "laptop"].map(iCloud.addDevice)
        for (index, device) in devices.enumerated() {
            read(10 * (index + 1), on: device)
        }

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: devices) == [60, 60, 60])
        let keys = deviceLedgerKeys(in: iCloud)
        #expect(keys.count == 3)
        for key in keys {
            let record = try ledgerRecord(key, in: iCloud)
            #expect(key == ledgerPrefix + ReadingLedgerRecord.shortID(for: record.installation))
            #expect(devices.map(installationID).contains(record.installation))
        }
        // Current versions no longer write the shared record.
        #expect(iCloud.server[BibleStatsStore.Defaults.keyReadingContributions] == nil)
    }

    /// Nothing is republished, so devices settle as soon as each has downloaded the others'
    /// records: at most two rounds, as devices sync in turn, plus one that finds nothing new.
    @Test
    func readingFromThreeDevicesSettlesWithoutRewrites() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let devices = ["phone", "tablet", "laptop"].map(iCloud.addDevice)
        for device in devices {
            read(20, on: device)
        }

        #expect(try #require(iCloud.settle()) <= 3)
        #expect(readingSeconds(on: devices) == [60, 60, 60])

        read(5, on: devices[1])
        #expect(try #require(iCloud.settle()) <= 3)
        #expect(readingSeconds(on: devices) == [65, 65, 65])
    }

    /// For one release, current versions still read the shared record older versions write,
    /// but never write it, so those versions stop receiving updates until they update.
    @Test
    func readingAnOlderVersionRecordsStillArrivesDuringTheMigration() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let sharedKey = BibleStatsStore.Defaults.keyReadingContributions
        let oldVersion = try JSONEncoder().encode([day: ["Psalms": ["OLD-VERSION-DEVICE": 100]]])
        iCloud.server[sharedKey] = oldVersion
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [160, 160])
        #expect(iCloud.server[sharedKey] as? Data == oldVersion)

        // The older version reads some more.
        iCloud.server[sharedKey] = try JSONEncoder().encode([day: ["Psalms": ["OLD-VERSION-DEVICE": 150]]])
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [210, 210])
    }

    /// A device's reading from before it updated is already in the shared record, so its
    /// own record only carries what's new. That keeps the two from doubling the space used.
    @Test
    func readingAlreadyInTheSharedRecordIsNotPublishedAgain() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        let shared = [yesterday: ["John": [installationID(of: phone): 500]]]
        iCloud.server[BibleStatsStore.Defaults.keyReadingContributions] = try JSONEncoder().encode(shared)
        phone.run { BibleStatsStore.shared.saveJSON(shared, key: BibleStatsStore.Defaults.keyReadingContributions) }

        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [560, 560])
        let key = try #require(deviceLedgerKeys(in: iCloud).first)
        #expect(try ledgerRecord(key, in: iCloud).days.keys.sorted() == [BibleStatsStore.isoDateString(today)])
    }

    /// Reading kept only on a device updated from a version before contributions reaches
    /// the others through its record.
    @Test
    func olderHistoryOnlyOneDeviceHasTravelsInItsRecord() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let updated = iCloud.addDevice("updated")
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        updated.run {
            BibleStatsStore.shared.saveJSON(
                [yesterday: ["Psalms": 100]],
                key: BibleStatsStore.Defaults.keyDailyTotalsByBook
            )
        }

        read(60, on: updated)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, updated]) == [160, 160])
    }

    private func publishInactiveRecord(_ record: ReadingLedgerRecord, in iCloud: SimulatedICloud) throws {
        let data = try BibleStatsStore.encoder.encode(record)
        iCloud.server[ledgerPrefix + ReadingLedgerRecord.shortID(for: record.installation)] =
            ResetStampedValue.make(data, epoch: 0)
    }

    @Test
    func aDeviceUnusedForAYearIsRetiredWithoutChangingTotals() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let gone = ReadingLedgerRecord(
            installation: "0000AAAA-0000-0000-0000-000000000000",
            updated: today.addingTimeInterval(-400 * 86_400),
            days: [day: ["Mark": 70]]
        )
        try publishInactiveRecord(gone, in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(20, on: phone)
        read(10, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [100, 100])
        #expect(deviceLedgerKeys(in: iCloud).count == 2)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey] != nil)

        // A device set up later still counts the retired reading.
        let laptop = iCloud.addDevice("laptop")
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: laptop) == 100)
    }

    @Test
    func aRetiredDeviceThatReadsAgainIsNotCountedTwice() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let phone = iCloud.addDevice("phone")
        let laptop = iCloud.addDevice("laptop")
        let laptopID = installationID(of: laptop)
        laptop.isOnline = false
        laptop.run {
            BibleStatsStore.shared.saveJSON(
                [day: ["Mark": [laptopID: 70]]],
                key: BibleStatsStore.Defaults.keyReadingContributions
            )
        }
        try publishInactiveRecord(ReadingLedgerRecord(
            installation: laptopID,
            updated: today.addingTimeInterval(-400 * 86_400),
            days: [day: ["Mark": 70]]
        ), in: iCloud)
        read(30, on: phone)
        iCloud.settle()
        #expect(deviceLedgerKeys(in: iCloud).count == 1)

        laptop.isOnline = true
        read(10, of: "Mark", on: laptop)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, laptop]) == [110, 110])
    }

    @Test
    func aResetRemovesEveryDevicesReadingRecord() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(30, on: phone)
        read(30, on: tablet)
        iCloud.settle()
        #expect(deviceLedgerKeys(in: iCloud).count == 2)

        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }

        #expect(iCloud.settle() != nil)
        #expect(deviceLedgerKeys(in: iCloud).isEmpty)
        #expect(readingSeconds(on: [phone, tablet]) == [0, 0])
    }

    // MARK: - Per-device prayer and study time records

    private var timeLedgerPrefix: String { iCloudSyncCoordinator.timeLedgerKeyPrefix }

    private func timeLedgerKeys(in iCloud: SimulatedICloud) -> Set<String> {
        Set(iCloud.server.keys.filter {
            $0.hasPrefix(timeLedgerPrefix) && $0 != iCloudSyncCoordinator.retiredTimeLedgerKey
        })
    }

    private func studyBibleSeconds(on device: SimulatedDevice) -> Int {
        device.run { StudyTimeTracker.shared.allTimeSeconds }
    }

    @Test
    func eachDevicePublishesOneRecordForAllItsPrayerAndStudyTime() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        pray(60, on: phone)
        pray(30, on: tablet)
        let day = BibleStatsStore.isoDateString(today)
        tablet.act {
            StudyTimeTracker.shared.saveContributions([day: [BibleStatsStore.shared.installationID: 45]])
        }

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet]) == [90, 90])
        #expect([phone, tablet].map(studyBibleSeconds) == [45, 45])
        #expect(timeLedgerKeys(in: iCloud).count == 2)
        // Current versions no longer write the shared per-day records.
        for kind in PrayerTimerKind.allCases {
            #expect(iCloud.server[kind.contributionsKey] == nil)
        }
        #expect(iCloud.server[StudyTimeTracker.contributionsKey] == nil)
    }

    @Test
    func prayerAnOlderVersionRecordsStillArrivesDuringTheMigration() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let sharedKey = PrayerTimerKind.prayer.contributionsKey
        let oldVersion = try JSONEncoder().encode([day: ["OLD-VERSION-DEVICE": 100]])
        iCloud.server[sharedKey] = oldVersion
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        pray(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet]) == [160, 160])
        #expect(iCloud.server[sharedKey] as? Data == oldVersion)
    }

    @Test
    func aDeviceWithoutPrayerForAYearIsRetiredWithoutChangingTotals() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let gone = TimeLedgerRecord(
            installation: "0000AAAA-0000-0000-0000-000000000000",
            updated: today.addingTimeInterval(-400 * 86_400),
            records: [PrayerTimerKind.prayer.contributionsKey: [day: 70]]
        )
        iCloud.server[timeLedgerPrefix + ReadingLedgerRecord.shortID(for: gone.installation)] =
            ResetStampedValue.make(try BibleStatsStore.encoder.encode(gone), epoch: 0)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        pray(20, on: phone)
        pray(10, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet]) == [100, 100])
        #expect(timeLedgerKeys(in: iCloud).count == 2)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredTimeLedgerKey] != nil)
    }

    @Test
    func aPrayerResetRemovesEveryDevicesTimeRecord() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        pray(30, on: phone)
        pray(30, on: tablet)
        iCloud.settle()
        #expect(timeLedgerKeys(in: iCloud).count == 2)

        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime() }

        #expect(iCloud.settle() != nil)
        #expect(timeLedgerKeys(in: iCloud).isEmpty)
        #expect(prayerSeconds(on: [phone, tablet]) == [0, 0])
    }

    // MARK: - Devices restored from a backup

    /// A phone set up from another's backup arrives with its settings, installation ID
    /// included. It has to get its own, or the two would overwrite each other's records.
    @Test
    func aDeviceRestoredFromAnotherDevicesBackupGetsItsOwnRecords() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        read(60, on: phone)
        pray(30, on: phone)
        iCloud.settle()

        let newPhone = iCloud.addDevice("new phone", restoredFrom: phone)
        #expect(installationID(of: newPhone) != installationID(of: phone))
        read(40, on: newPhone)
        pray(20, on: newPhone)
        read(5, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, newPhone]) == [105, 105])
        #expect(prayerSeconds(on: [phone, newPhone]) == [50, 50])
        #expect(deviceLedgerKeys(in: iCloud).count == 2)
        #expect(timeLedgerKeys(in: iCloud).count == 2)
    }

    @Test
    func theSameDeviceKeepsItsInstallationID() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let first = installationID(of: phone)
        read(10, on: phone)
        #expect(installationID(of: phone) == first)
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
        read(100, on: phone)
        read(100, on: tablet)
        read(100, on: laptop)
        iCloud.settle()
        #expect(readingSeconds(on: [phone, tablet, laptop]) == [300, 300, 300])

        // The laptop goes offline still holding all 300 seconds; the phone resets.
        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        #expect(readingSeconds(on: [phone, tablet]) == [0, 0])

        // The tablet reads after the reset, then the laptop reconnects.
        read(50, on: tablet)
        iCloud.settle()
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet, laptop]) == [50, 50, 50])
    }

    @Test
    func aPrayerResetReachesAnOfflineDeviceAndKeepsNewerPrayer() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        pray(100, on: phone)
        pray(100, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime() }
        iCloud.settle()
        pray(40, on: tablet)
        iCloud.settle()
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet, laptop]) == [40, 40, 40])
    }

    @Test
    func aResetDoesNotTouchTheOtherKindOfStats() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(60, on: phone)
        pray(90, on: tablet)
        iCloud.settle()

        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime() }

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [60, 60])
        #expect(prayerSeconds(on: [phone, tablet]) == [0, 0])
    }

    @Test
    func anOutOfDateUploadDoesNotHideReadingRecordedSinceTheReset() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        read(100, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        read(50, on: tablet)
        iCloud.settle()
        // Not knowing about the reset, the laptop reads too. When it reconnects, its upload,
        // stamped with the old reset, replaces the tablet's newer value on the server.
        read(30, on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet, laptop]) == [50, 50, 50])
    }

    @Test
    func anOutOfDateUploadDoesNotHidePrayerRecordedSinceTheReset() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let laptop = iCloud.addDevice("laptop")
        pray(100, on: laptop)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime() }
        iCloud.settle()
        pray(40, on: tablet)
        iCloud.settle()
        pray(20, on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet, laptop]) == [40, 40, 40])
    }

    /// A known limit: per-day records can't separate time before and after a reset, so
    /// reading done on a device before it hears about the reset is cleared with the rest.
    @Test
    func readingOnADeviceThatHasNotHeardOfTheResetIsCleared() {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let laptop = iCloud.addDevice("laptop")
        read(100, on: phone)
        iCloud.settle()

        laptop.isOnline = false
        phone.run { iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions() }
        iCloud.settle()
        read(30, on: laptop)
        laptop.isOnline = true

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, laptop]) == [0, 0])
    }
}
