import Foundation

/// How much per-day game history is kept in synced storage. iCloud key-value storage is
/// capped at 1 MB, so per-day records older than this are folded into running totals or
/// dropped. (Days read and prayed are kept in full: a day is only a date.)
enum StatsHistoryRetention {
    /// Per-day game totals in the game ledger.
    static let retainedMonths = 24
    /// Daily WORD results. They feed the Daily calendar, which goes back this far; totals,
    /// streaks and best streaks are kept in their own records.
    static let retainedWordDailyMonths = 12

    /// The first day still kept per day, as a `yyyy-MM-dd` key: the 1st of the month
    /// `months` ago. It moves once a month, so archives change rarely.
    static func cutoffDayKey(
        now: Date = Date(),
        months: Int = retainedMonths,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now)) ?? now
        let cutoff = cal.date(byAdding: .month, value: -months, to: monthStart) ?? monthStart
        return BibleStatsStore.isoDateString(cutoff, calendar: cal)
    }

    /// Day keys are zero-padded `yyyy-MM-dd`, so text order is date order.
    static func isBeforeCutoff(_ dayKey: String, cutoff: String) -> Bool {
        !cutoff.isEmpty && dayKey < cutoff
    }

    static func date(fromDayKey key: String, calendar: Calendar = .autoupdatingCurrent) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent
        return cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
