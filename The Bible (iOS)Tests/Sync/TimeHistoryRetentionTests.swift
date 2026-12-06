import Foundation
import Testing
@testable import Bible

@MainActor
struct TimeHistoryRetentionTests {
    private var calendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

    private func dayKey(_ year: Int, _ month: Int, _ day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    private func date(_ key: String) throws -> Date {
        try #require(StatsHistoryRetention.date(fromDayKey: key, calendar: calendar))
    }

    // MARK: - Archive

    @Test
    func foldMovesOldDaysIntoTotalsAndKeepsRecentDays() {
        var contributions: DailyTimeArchive.Contributions = [
            "2024-12-30": ["phone": 120],
            "2024-12-31": ["phone": 90, "ipad": 30],
            "2025-01-01": ["phone": 600]
        ]
        var archive = DailyTimeArchive()

        let changed = archive.fold(&contributions, upTo: "2025-01-01", minimumStreakSeconds: 60, calendar: calendar)

        #expect(changed)
        #expect(archive.cutoff == "2025-01-01")
        #expect(archive.devices == ["phone": 210, "ipad": 30])
        #expect(archive.totalSeconds == 240)
        // Both archived days met the minimum, so a streak of two runs into the cutoff.
        #expect(archive.streakRunAtCutoff == 2)
        #expect(archive.bestStreak == 2)
        #expect(contributions == ["2025-01-01": ["phone": 600]])

        // Nothing left to move, so a second fold changes nothing.
        #expect(!archive.fold(&contributions, upTo: "2025-01-01", minimumStreakSeconds: 60, calendar: calendar))
    }

    @Test
    func foldBreaksTheStreakOnShortOrMissingDays() {
        var contributions: DailyTimeArchive.Contributions = [
            "2024-12-27": ["phone": 120],
            "2024-12-28": ["phone": 120],
            "2024-12-29": ["phone": 120],
            "2024-12-30": ["phone": 30],
            // 2024-12-31 is missing.
        ]
        var archive = DailyTimeArchive()

        archive.fold(&contributions, upTo: "2025-01-01", minimumStreakSeconds: 60, calendar: calendar)

        #expect(archive.streakRunAtCutoff == 0)
        #expect(archive.bestStreak == 3)
        #expect(archive.totalSeconds == 390)
    }

    @Test
    func foldSkipsDaysAnEarlierFoldAlreadyCounted() {
        var archive = DailyTimeArchive(cutoff: "2025-01-01", devices: ["phone": 500], streakRunAtCutoff: 1, bestStreak: 4)
        // A device that hadn't compacted republished a day the archive already holds.
        var contributions: DailyTimeArchive.Contributions = [
            "2024-12-31": ["phone": 300],
            "2025-01-01": ["phone": 60]
        ]

        archive.fold(&contributions, upTo: "2025-02-01", minimumStreakSeconds: 60, calendar: calendar)

        #expect(archive.devices == ["phone": 560])
        #expect(contributions.isEmpty)
        // The run continues through January 1, then breaks on January 2.
        #expect(archive.streakRunAtCutoff == 0)
        #expect(archive.bestStreak == 4)
    }

    @Test
    func archiveMergeKeepsTheMostCompleteCopyAndSettles() {
        var contributions: DailyTimeArchive.Contributions = ["2025-01-15": ["phone": 100]]
        let local = DailyTimeArchive(cutoff: "2025-01-01", devices: ["phone": 400], streakRunAtCutoff: 3, bestStreak: 9)
        let remote = DailyTimeArchive(cutoff: "2025-02-01", devices: ["phone": 450, "ipad": 70], streakRunAtCutoff: 0, bestStreak: 6)

        let merged = DailyTimeArchive.merged(
            local: local,
            remote: remote,
            localContributions: &contributions,
            minimumStreakSeconds: 60,
            calendar: calendar
        )

        #expect(merged.cutoff == "2025-02-01")
        // This device's January day is folded into its own copy (400 + 100 = 500).
        #expect(merged.devices == ["phone": 500, "ipad": 70])
        #expect(merged.bestStreak == 9)
        #expect(contributions.isEmpty)

        // Delivering the same copy again changes nothing.
        var none: DailyTimeArchive.Contributions = [:]
        let again = DailyTimeArchive.merged(local: merged, remote: remote, localContributions: &none, minimumStreakSeconds: 60, calendar: calendar)
        #expect(again == merged)
    }

    // MARK: - Summary

    @Test
    func summaryContinuesTheStreakFromTheArchive() throws {
        let archive = DailyTimeArchive(cutoff: "2025-01-01", devices: ["phone": 6_000], streakRunAtCutoff: 40, bestStreak: 40)
        let totals = ["2025-01-01": 120, "2025-01-02": 120, "2025-01-03": 120]

        let summary = PrayerStatsSummary.make(
            dailyTotals: totals,
            archive: archive,
            now: try date("2025-01-03").addingTimeInterval(3_600),
            calendar: calendar
        )

        #expect(summary.currentStreak == 43)
        #expect(summary.bestStreak == 43)
    }

    @Test
    func summaryStreakWaitsForTodayAndBreaksOnAMissedDay() throws {
        let totals = ["2025-03-01": 120, "2025-03-02": 120, "2025-03-04": 120, "2025-03-05": 120]

        let morning = PrayerStatsSummary.make(
            dailyTotals: totals,
            archive: nil,
            now: try date("2025-03-06").addingTimeInterval(3_600),
            calendar: calendar
        )
        // Today has no time yet, so the streak runs through yesterday.
        #expect(morning.currentStreak == 2)
        #expect(morning.bestStreak == 2)

        let missed = PrayerStatsSummary.make(
            dailyTotals: totals,
            archive: nil,
            now: try date("2025-03-07").addingTimeInterval(3_600),
            calendar: calendar
        )
        #expect(missed.currentStreak == 0)
        #expect(missed.bestStreak == 2)
    }

    // MARK: - WORD Daily results

    @Test
    func wordDailyResultsKeepAYearAndTheCurrentMonth() throws {
        let result = WordleDailyResult(won: true, guesses: 4, elapsed: 120, word: "GRACE")
        let results = [
            "2025-11-30": result,
            "2025-12-01": result,
            "2026-12-31": result
        ]

        let kept = WordleDailyResult.retained(results, now: try date("2026-12-31"))

        #expect(WordleDailyResult.cutoffDayKey(now: try date("2026-12-31")) == "2025-12-01")
        #expect(Set(kept.keys) == ["2025-12-01", "2026-12-31"])
    }

    // MARK: - Sync keys

    @Test
    func archiveKeysAreUniqueAndSynced() {
        let archiveKeys = PrayerTimerKind.allCases.map(\.archiveKey) + [StudyTimeTracker.archiveKey]
        let allTimeKeys = iCloudSyncCoordinator.prayerStatsKeys

        #expect(Set(allTimeKeys).count == allTimeKeys.count)
        for key in archiveKeys {
            #expect(iCloudSyncCoordinator.shared.allKnownKeys.contains(key))
        }
        for kind in PrayerTimerKind.allCases {
            #expect(PrayerStatsStore.store(owningKey: kind.archiveKey) === PrayerStatsStore.store(for: kind))
        }
    }

    // MARK: - Sync size

    /// Fills every synced record that grows day by day with the most its retention cutoff
    /// keeps (24 months of reading, 6 of prayer and study time, and 12 of Daily WORD results,
    /// each plus the current month), as three devices used daily, and checks it stays within budget. The rest of
    /// the 1 MB store holds data that doesn't grow with time, such as verses read and settings.
    ///
    /// Devices on current versions publish their whole history in their own record. A
    /// device on an older version that only wrote the shared keys has its history in the
    /// retired record instead, filed under its 36-character ID, which costs more per entry.
    /// Each entry is in one place or the other, so the worst case is every device but the
    /// one that retires still on an older version.
    @Test(arguments: 0...2)
    func retainedHistoryFitsTheSyncBudget(devicesOnOlderVersions: Int) throws {
        let devices = (0..<3).map { _ in UUID().uuidString }
        let books = ["Psalms", "John", "1 Thessalonians"]
        let now = try date("2026-12-31")
        let readingCutoff = try date(StatsHistoryRetention.cutoffDayKey(now: now, calendar: calendar))
        let timeCutoffKey = StatsHistoryRetention.cutoffDayKey(
            now: now,
            months: StatsHistoryRetention.retainedTimeMonths,
            calendar: calendar
        )
        let timeCutoff = try date(timeCutoffKey)

        // Prayer, study timer, and Study Bible time: one record per device for all three.
        let timeKeys = PrayerTimerKind.allCases.map(\.contributionsKey) + [StudyTimeTracker.contributionsKey]
        var time = devices.map { TimeLedgerRecord(installation: $0, updated: now, records: [:]) }
        var reading = devices.map { ReadingLedgerRecord(installation: $0, updated: now, days: [:]) }
        var day = readingCutoff
        while day <= now {
            let key = BibleStatsStore.isoDateString(day, calendar: calendar)
            for index in time.indices where day >= timeCutoff {
                for timeKey in timeKeys {
                    time[index].records[timeKey, default: [:]][key] = 1_234
                }
            }
            for index in reading.indices {
                for book in books {
                    reading[index].days[key, default: [:]][book] = 1_234
                }
            }
            day = try #require(calendar.date(byAdding: .day, value: 1, to: day))
        }
        let archive = DailyTimeArchive(
            cutoff: timeCutoffKey,
            devices: Dictionary(uniqueKeysWithValues: devices.map { ($0, 9_999_999) }),
            streakRunAtCutoff: 999,
            bestStreak: 999
        )

        let area = iCloudSyncCoordinator.readingLedger
        let timeArea = iCloudSyncCoordinator.timeLedger
        var retiredReading: DeviceLedgerEntries = [:]
        var retiredTime: DeviceLedgerEntries = [:]
        for index in 0..<devicesOnOlderVersions {
            retiredReading = iCloudSyncCoordinator.shared.mergeContributionMap(
                local: retiredReading, remote: area.entries(in: reading[index])
            )
            retiredTime = iCloudSyncCoordinator.shared.mergeContributionMap(
                local: retiredTime, remote: timeArea.entries(in: time[index])
            )
        }

        // A Daily WORD result for every retained day, each with six guesses.
        var wordResults: [String: WordleDailyResult] = [:]
        day = try date(WordleDailyResult.cutoffDayKey(now: now))
        while day <= now {
            let guessWords = ["FAITH", "HEART", "LIGHT", "PEACE", "MERCY", "GLORY"]
            wordResults[BibleStatsStore.isoDateString(day, calendar: calendar)] = WordleDailyResult(
                won: false, guesses: 6, elapsed: 9_999, word: "GRACE", guessWords: guessWords, hardMode: true
            )
            day = try #require(calendar.date(byAdding: .day, value: 1, to: day))
        }

        // Each kind of time also syncs an archive.
        let encoder = JSONEncoder()
        let bytes = try reading.dropFirst(devicesOnOlderVersions).reduce(0) { $0 + (try cloudBytes(encoder.encode($1))) }
            + time.dropFirst(devicesOnOlderVersions).reduce(0) { $0 + (try cloudBytes(encoder.encode($1))) }
            + (retiredReading.isEmpty ? 0 : try cloudBytes(encoder.encode(retiredReading)))
            + (retiredTime.isEmpty ? 0 : try cloudBytes(encoder.encode(retiredTime)))
            + timeKeys.count * (try cloudBytes(encoder.encode(archive)))
            + iCloudSyncCoordinator.maximumCloudSessionBytes
            + (try cloudBytes(encoder.encode(wordResults)))

        let budget = iCloudSyncCoordinator.keyValueStoreLimitBytes / 2
        #expect(bytes <= budget, "Retained history uses \(bytes / 1024) KB of a \(budget / 1024) KB budget.")
    }

    /// The size iCloud key-value storage counts for a value, measured the way the app does.
    private func cloudBytes(_ data: Data) throws -> Int {
        try PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0).count
    }
}
