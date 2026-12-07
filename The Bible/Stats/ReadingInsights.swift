import Foundation

struct ReadingInsights: Equatable {
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    /// Days read in the window `ReadingInsightsCalculator.recentDays` describes.
    var recentDaysRead: Int = 0
    var recentDaysCounted: Int = 0
    var daysReadThisYear: Int = 0

    /// "13 of 18 days", or "—" before there's a day to count.
    static func daysText(read: Int, counted: Int) -> String {
        guard counted > 0 else { return "—" }
        let read = min(max(0, read), counted)
        return counted == 1 ? "\(read) of 1 day" : "\(read) of \(counted) days"
    }
}

@MainActor
enum ReadingInsightsCalculator {
    static func calculate(now: Date = Date(), calendar: Calendar = ActivityDayStore.calendar) -> ReadingInsights {
        calculate(days: ActivityDayStore.reading.load(), now: now, calendar: calendar)
    }

    /// Days in the last 30, but none before the first day read, so someone who started last
    /// week isn't measured against days before they began. Today counts only once it's read,
    /// since it isn't over yet.
    static func recentDays(
        _ days: ActivityDayRecord,
        now: Date,
        calendar cal: Calendar
    ) -> (read: Int, counted: Int) {
        let today = cal.startOfDay(for: now)
        guard let windowStart = cal.date(byAdding: .day, value: -29, to: today),
              let firstDay = days.days.min().flatMap({ StatsHistoryRetention.date(fromDayKey: $0, calendar: cal) }) else {
            return (0, 0)
        }

        // Older versions' history without dates means reading began before the first date.
        var cursor = days.earlierBestStreak > 0 ? windowStart : max(windowStart, cal.startOfDay(for: firstDay))
        var read = 0
        var counted = 0
        while cursor <= today {
            let didRead = days.contains(cursor, calendar: cal)
            if cursor < today || didRead {
                counted += 1
                if didRead { read += 1 }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return (read, counted)
    }

    static func calculate(
        days: ActivityDayRecord,
        now: Date = Date(),
        calendar: Calendar = ActivityDayStore.calendar
    ) -> ReadingInsights {
        let streak = days.streak(now: now, calendar: calendar)
        let recent = recentDays(days, now: now, calendar: calendar)
        let yearPrefix = String(calendar.component(.year, from: now)) + "-"
        return ReadingInsights(
            currentStreak: streak.current,
            bestStreak: streak.best,
            recentDaysRead: recent.read,
            recentDaysCounted: recent.counted,
            daysReadThisYear: days.days.filter { $0.hasPrefix(yearPrefix) }.count
        )
    }
}
