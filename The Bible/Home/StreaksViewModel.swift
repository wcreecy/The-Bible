import Foundation
import Observation

enum ReadingWeekStatus {
    case completed
    case missed
    case today
    case future
}

/// Streak counts reached for a milestone celebration. After a year, every further year counts.
enum StreakMilestone {
    static let fixed = [7, 30, 100, 365]

    /// The largest milestone at or below `streak`, or 0 if none.
    static func reached(by streak: Int) -> Int {
        if streak >= 365 { return (streak / 365) * 365 }
        return fixed.last { $0 <= streak } ?? 0
    }

    /// The next milestone above `streak`.
    static func next(after streak: Int) -> Int {
        if let next = fixed.first(where: { $0 > streak }) { return next }
        return ((streak / 365) + 1) * 365
    }

    static func title(for milestone: Int) -> String {
        if milestone >= 365, milestone % 365 == 0 {
            let years = milestone / 365
            return years == 1 ? "1-year streak" : "\(years)-year streak"
        }
        return "\(milestone)-day streak"
    }
}

/// Streak and daily-goal copy shared by Home, Reading History and the streak reminder.
/// It invites rather than warns: no "keep your streak" or "start a new streak", and a day
/// without the goal is "not reached" rather than "missed".
enum StreakWording {
    /// "4 min to today's goal"
    static func goalRemaining(minutesLeft: Int) -> String {
        "\(max(1, minutesLeft)) min to today's goal"
    }

    /// "Today's goal reached · 12 min"
    static func goalReached(minutesRead: Int) -> String {
        "Today's goal reached · \(max(0, minutesRead)) min"
    }

    /// "3 of 5 min today", followed by "· 12 days in a row so far" while a run is going.
    static func goalProgress(minutesRead: Int, goalMinutes: Int, current: Int) -> String {
        let progress = "\(max(0, minutesRead)) of \(max(1, goalMinutes)) min today"
        guard current > 0 else { return progress }
        return "\(progress) · \(daysInARow(current)) so far"
    }

    /// The caption under the streak number while a run is going.
    static let currentRunCaption = "Days in a row"

    /// "day read this week" / "days read this week", beside the number when no run is going.
    static func daysReadThisWeekUnit(_ days: Int) -> String {
        days == 1 ? "day read this week" : "days read this week"
    }

    /// Shown instead of a number when nothing has been read yet this week.
    static let quietWeekHeadline = "Ready when you are"

    /// After a run ends: the run in the past tense and an invitation for today, rather than a 0.
    static func endedRunCaption(lastRun: Int) -> String {
        guard lastRun > 0 else { return "Reach today's goal to begin a streak." }
        let run = lastRun == 1 ? "1 day" : "\(lastRun) days"
        return "Your last run was \(run). Read today to begin again."
    }

    /// "1 day in a row" / "12 days in a row"
    static func daysInARow(_ days: Int) -> String {
        days == 1 ? "1 day in a row" : "\(days) days in a row"
    }

    /// "Next milestone: 30 days", or "Next milestone: 1 year" past a year.
    static func nextMilestone(after current: Int) -> String {
        let next = StreakMilestone.next(after: current)
        if next >= 365, next % 365 == 0 {
            let years = next / 365
            return years == 1 ? "Next milestone: 1 year" : "Next milestone: \(years) years"
        }
        return "Next milestone: \(next) days"
    }

    /// What VoiceOver says about a past or future day's goal, after the date.
    static func dayStatusAccessibility(_ status: ReadingWeekStatus) -> String? {
        switch status {
        case .completed: "daily goal reached"
        case .missed: "goal not reached"
        case .future: "upcoming day"
        case .today: nil
        }
    }

    /// The daily reminder's title and body. Only today's reminder knows the current run and
    /// minutes left; later days get the general invitation.
    static func reminder(current: Int, minutesLeft: Int?) -> (title: String, body: String) {
        if current > 0, let minutesLeft {
            return (
                String(localized: "A few minutes in the Word"),
                String(localized: "\(max(1, minutesLeft)) min reaches today's reading goal. \(daysInARow(current)) so far.")
            )
        }
        return (
            String(localized: "Time in the Word"),
            String(localized: "A few minutes of reading today is a good place to start.")
        )
    }
}

@MainActor
@Observable
final class StreaksViewModel {
    private var calendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 1
        return calendar
    }

    /// Bumped when reading stats change; the card reads it so it redraws.
    private(set) var revision = 0

    init() {
        NotificationCenter.observe(.bibleStatsExternallyUpdated, for: self) { model in
            model.revision &+= 1
        }
    }

    func currentWeekDates(relativeTo date: Date = Date()) -> [Date] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else {
            return []
        }

        return (0..<7).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: interval.start)
        }
    }

    /// Days this week with any reading, up to today.
    func daysRead(in dates: [Date], summary: StreakSummary, relativeTo today: Date = Date()) -> Int {
        Self.daysRead(in: dates, dailyTotals: summary.dailyTotals, calendar: calendar, today: today)
    }

    static func daysRead(in dates: [Date], dailyTotals: [String: Int], calendar: Calendar, today: Date = Date()) -> Int {
        let endOfToday = calendar.startOfDay(for: today)
        return dates.filter { date in
            calendar.startOfDay(for: date) <= endOfToday
                && dailyTotals[BibleStatsStore.isoDateString(date, calendar: calendar), default: 0] > 0
        }.count
    }

    /// Status for a day in the week row, using an already computed summary so no
    /// history is reloaded per day.
    func weekStatus(
        for date: Date,
        summary: StreakSummary,
        relativeTo today: Date = Date()
    ) -> ReadingWeekStatus {
        Self.status(for: date, summary: summary, calendar: calendar, today: today)
    }

    static func status(
        for date: Date,
        summary: StreakSummary,
        calendar: Calendar,
        today: Date = Date()
    ) -> ReadingWeekStatus {
        let goalMet = StreakTracker.isGoalMet(on: date, dailyTotals: summary.dailyTotals, calendar: calendar)

        if calendar.isDate(date, inSameDayAs: today) {
            return goalMet ? .completed : .today
        }

        if date > today {
            return .future
        }

        return goalMet ? .completed : .missed
    }
}
