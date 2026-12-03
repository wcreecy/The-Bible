import Foundation

struct ReadingInsights: Equatable {
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    var goalDaysMet: Int = 0
    var evaluatedGoalDays: Int = 0
    var consistentTimeLabel: String = "Not enough data"

    /// "13 of 18 days", or "—" before there's a day to count.
    static func goalDaysText(met: Int, evaluated: Int) -> String {
        guard evaluated > 0 else { return "—" }
        let met = min(max(0, met), evaluated)
        return evaluated == 1 ? "\(met) of 1 day" : "\(met) of \(evaluated) days"
    }
}

@MainActor
enum ReadingInsightsCalculator {
    static func calculate(now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> ReadingInsights {
        calculate(
            dailyTotals: BibleStatsStore.shared.loadDailyTotals(),
            sessions: ReadingSessionsStore.shared.allSessions().filter(ReadingSessionsStore.isValid),
            hasArchivedHistory: BibleStatsStore.shared.loadReadingHistoryArchive() != nil,
            now: now,
            calendar: calendar
        )
    }

    /// Days in the goal window: the last 30 days, but none before the first day with any
    /// reading, so someone who started last week isn't measured against days before they
    /// began. Today counts only once its goal is met, since it isn't over yet.
    ///
    /// `hasArchivedHistory` means reading older than the per-day records exists, so the whole
    /// window counts.
    static func goalDays(
        dailyTotals: [String: Int],
        hasArchivedHistory: Bool,
        now: Date,
        calendar cal: Calendar
    ) -> (met: Int, evaluated: Int) {
        let today = cal.startOfDay(for: now)
        guard let windowStart = cal.date(byAdding: .day, value: -29, to: today) else { return (0, 0) }

        var start = windowStart
        if !hasArchivedHistory {
            let firstReadingDay = dailyTotals
                .filter { $0.value > 0 }
                .compactMap { StatsHistoryRetention.date(fromDayKey: $0.key, calendar: cal) }
                .min()
            guard let firstReadingDay else { return (0, 0) }
            start = max(windowStart, cal.startOfDay(for: firstReadingDay))
        }

        var met = 0
        var evaluated = 0
        var cursor = start
        while cursor <= today {
            let goalMet = StreakTracker.isGoalMet(on: cursor, dailyTotals: dailyTotals, calendar: cal)
            if cursor < today || goalMet {
                evaluated += 1
                if goalMet { met += 1 }
            }
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return (met, evaluated)
    }

    static func calculate(
        dailyTotals: [String: Int],
        sessions: [ReadingSessionsStore.Session],
        hasArchivedHistory: Bool = false,
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> ReadingInsights {
        var cal = calendar
        cal.timeZone = TimeZone.autoupdatingCurrent

        let goalDays = goalDays(dailyTotals: dailyTotals, hasArchivedHistory: hasArchivedHistory, now: now, calendar: cal)

        var secondsByHour = Array(repeating: 0, count: 24)
        for session in sessions {
            secondsByHour[cal.component(.hour, from: session.start)] += ReadingSessionsStore.duration(of: session)
        }

        let consistentTimeLabel: String
        if let bestHour = secondsByHour.indices.max(by: { secondsByHour[$0] < secondsByHour[$1] }),
           secondsByHour[bestHour] > 0,
           let date = cal.date(from: DateComponents(hour: bestHour)) {
            consistentTimeLabel = date.formatted(.dateTime.hour())
        } else {
            consistentTimeLabel = "Not enough data"
        }

        return ReadingInsights(
            currentStreak: StreakTracker.currentStreak(dailyTotals: dailyTotals, now: now, calendar: cal),
            bestStreak: StreakTracker.bestStreak(dailyTotals: dailyTotals, now: now, calendar: cal),
            goalDaysMet: goalDays.met,
            evaluatedGoalDays: goalDays.evaluated,
            consistentTimeLabel: consistentTimeLabel
        )
    }
}
