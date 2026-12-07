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

    // MARK: - Sync size

    /// Days read and prayed are kept in full, with no cutoff: a day is a 10-character date
    /// in one shared value, not a record per device. Ten years of every day for both still
    /// fits in a small part of the budget, next to a year of Daily WORD results.
    ///
    /// (Reading and prayer time older versions wrote stays in iCloud alongside, at most what
    /// their own cutoffs kept, until a later release removes it; see `LegacyStatsImporter`.)
    @Test
    func tenYearsOfDaysFitTheSyncBudget() throws {
        let now = try date("2036-12-31")
        var days: Set<String> = []
        var day = try date("2027-01-01")
        while day <= now {
            days.insert(BibleStatsStore.isoDateString(day, calendar: calendar))
            day = try #require(calendar.date(byAdding: .day, value: 1, to: day))
        }
        let record = ActivityDayRecord(days: days, earlierBestStreak: 400)
        let stamped = ResetStampedValue.make(try BibleStatsStore.encoder.encode(record), epoch: 1_800_000_000)
        let dayBytes = try PropertyListSerialization.data(fromPropertyList: stamped, format: .binary, options: 0).count

        let result = WordleDailyResult(won: true, guesses: 4, elapsed: 120, word: "GRACE")
        var wordResults: [String: WordleDailyResult] = [:]
        for key in days.sorted().suffix(400) {
            wordResults[key] = result
        }
        let wordBytes = try cloudBytes(JSONEncoder().encode(wordResults))

        let bytes = ActivityKind.allCases.count * dayBytes + wordBytes
        let budget = iCloudSyncCoordinator.keyValueStoreLimitBytes / 2
        #expect(dayBytes < 64 * 1024, "Ten years of days use \(dayBytes / 1024) KB.")
        #expect(bytes <= budget, "Days and WORD results use \(bytes / 1024) KB of a \(budget / 1024) KB budget.")
    }

    /// The size iCloud key-value storage counts for a value, measured the way the app does.
    private func cloudBytes(_ data: Data) throws -> Int {
        try PropertyListSerialization.data(fromPropertyList: data, format: .binary, options: 0).count
    }
}
