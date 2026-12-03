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
