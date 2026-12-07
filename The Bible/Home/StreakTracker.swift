import Foundation

/// Steps through days in order and keeps a streak.
///
/// Each day that counts adds to the run; any other day ends it.
struct StreakRunner {
    private(set) var run: Int
    private(set) var best: Int
    /// The length of the most recent run that ended, or 0 if none ended since this runner
    /// started. Not saved anywhere; it's only for describing a streak that just ended.
    private(set) var lastRun: Int = 0

    init(run: Int = 0, best: Int = 0) {
        self.run = run
        self.best = max(best, run)
    }

    mutating func advance(goalMet: Bool) {
        if goalMet {
            run += 1
            best = max(best, run)
        } else {
            if run > 0 { lastRun = run }
            run = 0
        }
    }
}

/// Everything the reading streak UI needs, computed once from the days read.
struct StreakSummary {
    var current: Int = 0
    var best: Int = 0
    /// The most recent run that ended, or 0 if none has.
    var lastRun: Int = 0
    /// Whether today already counts as a day read.
    var readToday: Bool = false
    /// The days the summary was built from, for callers that look up other days.
    var days = ActivityDayRecord()

    func didRead(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        days.contains(date, calendar: calendar)
    }
}

/// The reading streak: days in a row with reading. A day counts once it has a minute of
/// reading on any device (`ActivityDayStore.reading`); there's no goal to reach, so a short
/// reading counts as much as a long one.
enum StreakTracker {
    static func summary(now: Date = Date(), calendar: Calendar = ActivityDayStore.calendar) -> StreakSummary {
        summary(days: ActivityDayStore.reading.load(), now: now, calendar: calendar)
    }

    static func summary(days: ActivityDayRecord, now: Date = Date(), calendar: Calendar = ActivityDayStore.calendar) -> StreakSummary {
        let streak = days.streak(now: now, calendar: calendar)
        return StreakSummary(
            current: streak.current,
            best: streak.best,
            lastRun: streak.lastRun,
            readToday: streak.countsToday,
            days: days
        )
    }
}
