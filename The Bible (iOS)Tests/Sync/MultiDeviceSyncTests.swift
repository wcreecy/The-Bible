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

    /// History an older version left in the shared totals keys is folded into the retired
    /// record, filed as history from before per-device time, and the keys are removed.
    /// Every device counts it, including one with older history of its own.
    @Test
    func historyInTheOlderTotalsKeysIsKeptAndTheKeysRemoved() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let legacyKeys = [
            BibleStatsStore.Defaults.keyTotals,
            BibleStatsStore.Defaults.keyDailyTotals,
            BibleStatsStore.Defaults.keyDailyTotalsByBook
        ]
        try oldVersionUploads(["Psalms": 100], forKey: legacyKeys[0], in: iCloud)
        try oldVersionUploads([day: 100], forKey: legacyKeys[1], in: iCloud)
        try oldVersionUploads([day: ["Psalms": 100]], forKey: legacyKeys[2], in: iCloud)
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
        #expect(readingSeconds(on: [phone, tablet]) == [150, 150])

        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [210, 210])
        for key in legacyKeys {
            #expect(iCloud.server[key] == nil)
        }
        // That history belongs to no device, so it stays in the retired record rather
        // than in every device's own.
        let legacy = BibleStatsStore.legacyContributionDevice
        #expect(try retiredReading(in: iCloud) == [
            day: ["Psalms": [legacy: 100]],
            yesterday: ["Genesis": [legacy: 50]]
        ])
        for key in deviceLedgerKeys(in: iCloud) {
            #expect(try ledgerRecord(key, in: iCloud).legacy == nil)
        }
        let laptop = iCloud.addDevice("laptop")
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: laptop) == 210)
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

    /// A device's record carries its whole history, including what the shared record an
    /// older version wrote already held, so the retired record doesn't repeat it.
    @Test
    func aDevicesRecordCarriesItsWholeHistory() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        let shared = [yesterday: ["John": [installationID(of: phone): 500]]]
        try oldVersionUploads(shared, forKey: BibleStatsStore.Defaults.keyReadingContributions, in: iCloud)
        phone.run { BibleStatsStore.shared.saveJSON(shared, key: BibleStatsStore.Defaults.keyReadingContributions) }

        read(60, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [560, 560])
        let key = try #require(deviceLedgerKeys(in: iCloud).first)
        #expect(try ledgerRecord(key, in: iCloud).days.keys.sorted() == [yesterday, BibleStatsStore.isoDateString(today)])
        #expect(iCloud.server[BibleStatsStore.Defaults.keyReadingContributions] == nil)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey] == nil)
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

    private func publishRecord(_ record: ReadingLedgerRecord, in iCloud: SimulatedICloud) throws {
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
        try publishRecord(gone, in: iCloud)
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
        try publishRecord(ReadingLedgerRecord(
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

    // MARK: - Retiring the shared keys older versions write

    /// What a version before per-device records uploads: bare, unstamped data.
    private func oldVersionUploads<Value: Encodable>(_ value: Value, forKey key: String, in iCloud: SimulatedICloud) throws {
        iCloud.server[key] = try JSONEncoder().encode(value)
    }

    /// A device still on the migration release, which writes its own record but leaves
    /// out what the shared keys hold. This ID sorts after any simulated device's, so a
    /// current device is the one that retires.
    private let migrationDeviceID = "FFFFFFFF-0000-0000-0000-000000000000"
    private let oldVersionDeviceID = "OLD-VERSION-DEVICE"

    private func publishTimeRecord(_ record: TimeLedgerRecord, in iCloud: SimulatedICloud) throws {
        iCloud.server[timeLedgerPrefix + ReadingLedgerRecord.shortID(for: record.installation)] =
            ResetStampedValue.make(try BibleStatsStore.encoder.encode(record), epoch: 0)
    }

    private func retiredReading(in iCloud: SimulatedICloud) throws -> BibleStatsStore.ReadingContributions {
        guard case .current(let data) = ResetStampedValue.read(
            iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey], currentEpoch: 0
        ) else { throw CocoaError(.coderValueNotFound) }
        return try JSONDecoder().decode(BibleStatsStore.ReadingContributions.self, from: data)
    }

    private func retiredTime(in iCloud: SimulatedICloud) throws -> [String: DailyTimeArchive.Contributions] {
        guard case .current(let data) = ResetStampedValue.read(
            iCloud.server[iCloudSyncCoordinator.retiredTimeLedgerKey], currentEpoch: 0
        ) else { throw CocoaError(.coderValueNotFound) }
        return try JSONDecoder().decode([String: DailyTimeArchive.Contributions].self, from: data)
    }

    private var timeSharedKeys: [String] {
        PrayerTimerKind.allCases.map(\.contributionsKey) + [StudyTimeTracker.contributionsKey]
    }

    /// An older version, a device on the migration release, and two current devices. The
    /// shared record holds the older version's reading and the migration device's from
    /// before it updated; its own record has only what's new since.
    @Test
    func aMixOfVersionsCountsEveryonesReadingOnceWhenTheSharedRecordIsRemoved() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        let sharedKey = BibleStatsStore.Defaults.keyReadingContributions
        let shared = [
            day: ["Psalms": [oldVersionDeviceID: 100]],
            yesterday: ["John": [migrationDeviceID: 200]]
        ]
        try oldVersionUploads(shared, forKey: sharedKey, in: iCloud)
        try publishRecord(ReadingLedgerRecord(
            installation: migrationDeviceID,
            updated: today,
            days: [day: ["Mark": 50]]
        ), in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(10, on: phone)
        read(20, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [380, 380])
        #expect(iCloud.server[sharedKey] == nil)
        // Only what no device's record holds is kept.
        #expect(try retiredReading(in: iCloud) == shared)

        // A device set up later counts all of it without the shared record.
        let laptop = iCloud.addDevice("laptop")
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: laptop) == 380)
    }

    @Test
    func aMixOfVersionsCountsEveryonesPrayerAndStudyTimeOnceWhenTheSharedRecordsAreRemoved() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let prayerKey = PrayerTimerKind.prayer.contributionsKey
        try oldVersionUploads([day: [oldVersionDeviceID: 100, migrationDeviceID: 200]], forKey: prayerKey, in: iCloud)
        try oldVersionUploads([day: [oldVersionDeviceID: 45]], forKey: StudyTimeTracker.contributionsKey, in: iCloud)
        // The migration device prayed more since updating, so its record has that day too.
        try publishTimeRecord(TimeLedgerRecord(
            installation: migrationDeviceID,
            updated: today,
            records: [prayerKey: [day: 250]]
        ), in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        pray(30, on: phone)
        pray(20, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: [phone, tablet]) == [400, 400])
        #expect([phone, tablet].map(studyBibleSeconds) == [45, 45])
        for key in timeSharedKeys {
            #expect(iCloud.server[key] == nil)
        }

        let laptop = iCloud.addDevice("laptop")
        #expect(iCloud.settle() != nil)
        #expect(prayerSeconds(on: laptop) == 400)
        #expect(studyBibleSeconds(on: laptop) == 45)
    }

    /// The migration device's reading from before it updated is only in the shared
    /// record. Removing that record must not lose it.
    @Test
    func aMigrationDevicesOlderHistorySurvivesTheSharedRecordsRemoval() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        let sharedKey = BibleStatsStore.Defaults.keyReadingContributions
        try oldVersionUploads([yesterday: ["John": [migrationDeviceID: 200]]], forKey: sharedKey, in: iCloud)
        try publishRecord(ReadingLedgerRecord(installation: migrationDeviceID, updated: today, days: [:]), in: iCloud)
        let phone = iCloud.addDevice("phone")
        read(10, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(iCloud.server[sharedKey] == nil)
        let tablet = iCloud.addDevice("tablet")
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [210, 210])
    }

    /// An older version that keeps running uploads its shared record again after it was
    /// removed. Its new time is kept and the record removed again.
    @Test
    func aSharedRecordUploadedAgainIsFoldedInAndRemovedAgain() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let readingKey = BibleStatsStore.Defaults.keyReadingContributions
        let prayerKey = PrayerTimerKind.prayer.contributionsKey
        try oldVersionUploads([day: ["Psalms": [oldVersionDeviceID: 100]]], forKey: readingKey, in: iCloud)
        try oldVersionUploads([day: [oldVersionDeviceID: 100]], forKey: prayerKey, in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(60, on: phone)
        pray(60, on: tablet)
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [160, 160])
        #expect(prayerSeconds(on: [phone, tablet]) == [160, 160])
        #expect(iCloud.server[readingKey] == nil)
        #expect(iCloud.server[prayerKey] == nil)

        // The older version reads and prays some more and uploads everything it has.
        try oldVersionUploads([day: ["Psalms": [oldVersionDeviceID: 150]]], forKey: readingKey, in: iCloud)
        try oldVersionUploads([day: [oldVersionDeviceID: 150]], forKey: prayerKey, in: iCloud)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [210, 210])
        #expect(prayerSeconds(on: [phone, tablet]) == [210, 210])
        #expect(iCloud.server[readingKey] == nil)
        #expect(iCloud.server[prayerKey] == nil)
        #expect(try retiredReading(in: iCloud) == [day: ["Psalms": [oldVersionDeviceID: 150]]])
        #expect(try retiredTime(in: iCloud) == [prayerKey: [day: [oldVersionDeviceID: 150]]])
    }

    /// Once the shared record is gone, the migration device publishes its whole history
    /// (as it does after updating, too), and the retired record drops what it repeats.
    @Test
    func theRetiredRecordDropsWhatADevicesRecordNowCovers() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        try oldVersionUploads([
            day: ["Psalms": [oldVersionDeviceID: 100]],
            yesterday: ["John": [migrationDeviceID: 200]]
        ], forKey: BibleStatsStore.Defaults.keyReadingContributions, in: iCloud)
        try publishRecord(ReadingLedgerRecord(
            installation: migrationDeviceID,
            updated: today,
            days: [day: ["Mark": 50]]
        ), in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(10, on: phone)
        iCloud.settle()
        #expect(try retiredReading(in: iCloud)[yesterday]?["John"]?[migrationDeviceID] == 200)

        try publishRecord(ReadingLedgerRecord(
            installation: migrationDeviceID,
            updated: today,
            days: [day: ["Mark": 50], yesterday: ["John": 200]]
        ), in: iCloud)

        #expect(iCloud.settle() != nil)
        #expect(try retiredReading(in: iCloud) == [day: ["Psalms": [oldVersionDeviceID: 100]]])
        #expect(readingSeconds(on: [phone, tablet]) == [360, 360])

        // Once every device's time is in its own record, the retired record goes too.
        try oldVersionUploads(
            [day: ["Psalms": [oldVersionDeviceID: 100]]],
            forKey: BibleStatsStore.Defaults.keyReadingContributions,
            in: iCloud
        )
        try publishRecord(ReadingLedgerRecord(
            installation: oldVersionDeviceID,
            updated: today,
            days: [day: ["Psalms": 100]]
        ), in: iCloud)
        #expect(iCloud.settle() != nil)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey] == nil)
        #expect(readingSeconds(on: [phone, tablet]) == [360, 360])
    }

    /// When a device on the migration release has the lowest key, it's the one that
    /// retires, and it doesn't remove shared records. Current devices still count them.
    @Test
    func sharedRecordsStillCountWhileAMigrationDeviceRetires() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let yesterday = BibleStatsStore.isoDateString(today.addingTimeInterval(-86_400))
        let lowestID = "00000000-0000-0000-0000-000000000000"
        let sharedKey = BibleStatsStore.Defaults.keyReadingContributions
        try oldVersionUploads([
            day: ["Psalms": [oldVersionDeviceID: 100]],
            yesterday: ["John": [lowestID: 200]]
        ], forKey: sharedKey, in: iCloud)
        try publishRecord(ReadingLedgerRecord(installation: lowestID, updated: today, days: [day: ["Mark": 50]]), in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(10, on: phone)
        read(20, on: tablet)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [380, 380])
        #expect(iCloud.server[sharedKey] != nil)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey] == nil)
    }

    /// A reset removes the shared records too. An older version that hasn't heard of the
    /// reset may upload its record again; that copy predates the reset, so it's removed
    /// without being counted.
    @Test
    func aResetRemovesSharedRecordsAndAnOlderUploadAfterItIsNotCounted() throws {
        let iCloud = SimulatedICloud()
        defer { iCloud.tearDown() }
        let day = BibleStatsStore.isoDateString(today)
        let readingKey = BibleStatsStore.Defaults.keyReadingContributions
        let prayerKey = PrayerTimerKind.prayer.contributionsKey
        let olderReading = [day: ["Psalms": [oldVersionDeviceID: 100]]]
        let olderPrayer = [day: [oldVersionDeviceID: 100]]
        try oldVersionUploads(olderReading, forKey: readingKey, in: iCloud)
        try oldVersionUploads(olderPrayer, forKey: prayerKey, in: iCloud)
        let phone = iCloud.addDevice("phone")
        let tablet = iCloud.addDevice("tablet")
        read(30, on: phone)
        pray(30, on: tablet)
        iCloud.settle()
        #expect(readingSeconds(on: [phone, tablet]) == [130, 130])
        #expect(prayerSeconds(on: [phone, tablet]) == [130, 130])

        phone.run {
            iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions()
            iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime()
        }
        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [0, 0])
        #expect(prayerSeconds(on: [phone, tablet]) == [0, 0])
        #expect(iCloud.server[iCloudSyncCoordinator.retiredReadingLedgerKey] == nil)
        #expect(iCloud.server[iCloudSyncCoordinator.retiredTimeLedgerKey] == nil)

        try oldVersionUploads(olderReading, forKey: readingKey, in: iCloud)
        try oldVersionUploads(olderPrayer, forKey: prayerKey, in: iCloud)
        read(20, on: tablet)
        pray(20, on: phone)

        #expect(iCloud.settle() != nil)
        #expect(readingSeconds(on: [phone, tablet]) == [20, 20])
        #expect(prayerSeconds(on: [phone, tablet]) == [20, 20])
        #expect(iCloud.server[readingKey] == nil)
        #expect(iCloud.server[prayerKey] == nil)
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
