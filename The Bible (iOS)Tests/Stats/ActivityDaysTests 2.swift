import Foundation
import Testing
@testable import Bible

/// Days read and prayed, and how older versions' time becomes days.
@MainActor
struct ActivityDaysTests {
    private let calendar = ActivityDayStore.calendar
    private let now = Date()

    private func day(_ offset: Int) -> String {
        let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
        return BibleStatsStore.isoDateString(date, calendar: calendar)
    }

    // MARK: - The record

    @Test
    func mergingIsAUnionThatNeverDropsADay() {
        let phone = ActivityDayRecord(days: [day(-2), day(-1)], earlierBestStreak: 4)
        let tablet = ActivityDayRecord(days: [day(-1), day(0)], earlierBestStreak: 9)
        let merged = phone.merged(with: tablet)

        #expect(merged.days == [day(-2), day(-1), day(0)])
        #expect(merged.earlierBestStreak == 9)
        #expect(merged == tablet.merged(with: phone))
        #expect(merged.merged(with: phone) == merged)
    }

    @Test
    func theSameDaysAlwaysEncodeToTheSameBytes() throws {
        let days = (0..<50).map { day(-$0) }
        let forward = ActivityDayRecord(days: Set(days))
        let backward = ActivityDayRecord(days: Set(days.reversed()))
        #expect(try BibleStatsStore.encoder.encode(forward) == BibleStatsStore.encoder.encode(backward))

        let decoded = try JSONDecoder().decode(ActivityDayRecord.self, from: BibleStatsStore.encoder.encode(forward))
        #expect(decoded == forward)
    }

    @Test
    func theStreakWaitsForTodayAndBreaksOnADayWithoutReading() {
        let running = ActivityDayRecord(days: [day(-3), day(-2), day(-1)])
        #expect(running.streak(now: now, calendar: calendar).current == 3)
        #expect(!running.streak(now: now, calendar: calendar).countsToday)

        let withToday = ActivityDayRecord(days: [day(-3), day(-2), day(-1), day(0)])
        #expect(withToday.streak(now: now, calendar: calendar).current == 4)

        let broken = ActivityDayRecord(days: [day(-5), day(-4), day(-3), day(-1)])
        let streak = broken.streak(now: now, calendar: calendar)
        #expect(streak.current == 1)
        #expect(streak.best == 3)
        #expect(streak.lastRun == 3)
    }

    @Test
    func anEarlierBestStreakIsKept() {
        let record = ActivityDayRecord(days: [day(-1)], earlierBestStreak: 40)
        #expect(record.streak(now: now, calendar: calendar).best == 40)
        #expect(ActivityDayRecord().streak(now: now, calendar: calendar) == ActivityStreak())
    }

    @Test
    func daysInTheLastWeekIncludeToday() {
        let record = ActivityDayRecord(days: [day(0), day(-6), day(-7), day(2)])
        #expect(record.days(inLast: 7, now: now, calendar: calendar) == 2)
    }

    // MARK: - Older versions' time

    @Test
    func aDayCountsOnceItsTimeAcrossDevicesReachesAMinute() throws {
        var history = LegacyHistory()
        history.calendar = calendar
        history.add(try JSONEncoder().encode([
            day(-1): ["John": ["phone": 30, "ipad": 30]],
            day(-2): ["John": ["phone": 59]]
        ]), forKey: LegacyStatsImporter.readingContributionsKey)
        history.add(try JSONEncoder().encode([day(-3): ["phone": 60]]), forKey: LegacyStatsImporter.prayerContributionsKey)

        #expect(history.record(for: .reading).days == [day(-1)])
        #expect(history.record(for: .prayer).days == [day(-3)])
    }

    @Test
    func totalsWithoutDevicesAreTheSameTimeAsTheDevicesHold() throws {
        var history = LegacyHistory()
        history.calendar = calendar
        // The earliest versions' daily totals repeat what the per-device copy has.
        history.add(try JSONEncoder().encode([day(-1): ["John": ["phone": 40]]]), forKey: LegacyStatsImporter.readingContributionsKey)
        history.add(try JSONEncoder().encode([day(-1): 40]), forKey: LegacyStatsImporter.readingTotalsByDayKey)
        #expect(history.record(for: .reading).days.isEmpty)

        history.add(try JSONEncoder().encode([day(-1): 90]), forKey: LegacyStatsImporter.readingTotalsByDayKey)
        #expect(history.record(for: .reading).days == [day(-1)])
    }

    @Test
    func anArchivesRunBecomesTheDaysBeforeItsCutoff() throws {
        var history = LegacyHistory()
        history.calendar = calendar
        history.add(
            try JSONEncoder().encode(LegacyArchive(cutoff: day(-10), streakRunAtCutoff: 2, bestStreak: 30)),
            forKey: LegacyStatsImporter.prayerArchiveKey
        )
        let record = history.record(for: .prayer)
        #expect(record.days == [day(-11), day(-12)])
        #expect(record.earlierBestStreak == 30)
    }

    @Test
    func unreadableOlderValuesAreSkipped() {
        var history = LegacyHistory()
        history.add(Data("not json".utf8), forKey: LegacyStatsImporter.readingContributionsKey)
        history.add(Data("[]".utf8), forKey: LegacyStatsImporter.readingRecordPrefix + "ABCD1234")
        #expect(history.record(for: .reading).isEmpty)
    }

    @Test
    func onlyOlderVersionsKeysAreReadAsLegacy() {
        #expect(LegacyStatsImporter.isLegacyCloudKey("readingLedger_v1_ABCD1234"))
        #expect(LegacyStatsImporter.isLegacyCloudKey("timeLedger_v1_retired"))
        #expect(LegacyStatsImporter.isLegacyCloudKey("prayerContributionsV1"))
        #expect(!LegacyStatsImporter.isLegacyCloudKey(ActivityKind.reading.daysKey))
        #expect(!LegacyStatsImporter.isLegacyCloudKey(ActivityKind.prayer.daysKey))
        #expect(!LegacyStatsImporter.isLegacyCloudKey(AppStorageKey.seenVersesByChapter))
    }
}
