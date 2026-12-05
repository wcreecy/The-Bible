import Foundation

/// When a prayer topic will next come up, in words, for the Prayer Plan screen. Follows the
/// rules `PrayerSessionBuilder` uses to choose topics, so the line matches what happens.
nonisolated struct PrayerTopicSchedule {
    var frequency: PrayerFrequency
    /// `Calendar` weekday numbers on which a Take Turns topic is in every session.
    var weekdays: Set<Int> = []
    /// A weekday of each month, used instead of `weekdays`.
    var monthly: MonthlyWeekday?
    var eventDate: Date?
    /// The suggestion setting of the topic's list; nil for a topic without one.
    var listSuggestion: PrayerListSuggestion?
    /// Upcoming times of the reminders that bring this topic up, in any order.
    var reminderDates: [Date] = []
    /// Whether today's suggested session already includes the topic.
    var isInTodaysSuggestions = false
    /// Moves to Archived once `eventDate` has passed.
    var archivesAfterDate = false

    /// One line about the next time the topic comes up, and whether it only comes up when
    /// chosen by hand (so the editor can say so).
    struct Next: Equatable {
        let text: String
        let onlyWhenChosen: Bool
    }

    func next(now: Date = .now, calendar: Calendar = .current) -> Next {
        let next = nextTime(now: now, calendar: calendar)
        guard archivesAfterDate, let eventDate,
              let lastDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: eventDate)),
              lastDay >= calendar.startOfDay(for: now) else { return next }
        let day = lastDay.formatted(.dateTime.month(.abbreviated).day())
        return Next(text: String(localized: "\(next.text) · archived after \(day)"), onlyWhenChosen: next.onlyWhenChosen)
    }

    private func nextTime(now: Date, calendar: Calendar) -> Next {
        switch frequency {
        case .everySession:
            return Next(text: String(localized: "Every time you pray"), onlyWhenChosen: false)
        case .nextSession:
            return Next(text: String(localized: "Next: the next time you pray"), onlyWhenChosen: false)
        case .once:
            return Next(text: String(localized: "Next: the next time you pray, then archived"), onlyWhenChosen: false)
        case .rotation, .onlyWhenTriggered:
            break
        }

        let earliest = upcoming(now: now, calendar: calendar).min { $0.date < $1.date }
        let today = calendar.startOfDay(for: now)
        // Something today says more than "in turn".
        if let earliest, calendar.isDate(earliest.date, inSameDayAs: today) {
            return Next(text: Self.describe(earliest, now: now, calendar: calendar), onlyWhenChosen: false)
        }

        let takesTurns = frequency == .rotation && listSuggestion != .whenChosen
        if takesTurns {
            if listSuggestion == .everyDay {
                return Next(text: String(localized: "Every time you pray, with the rest of its list"), onlyWhenChosen: false)
            }
            if isInTodaysSuggestions {
                return Next(text: String(localized: "Next: today, when you pray"), onlyWhenChosen: false)
            }
            if let earliest {
                return Next(text: Self.describe(earliest, now: now, calendar: calendar), onlyWhenChosen: false)
            }
            return Next(text: String(localized: "Next: when its turn comes"), onlyWhenChosen: false)
        }

        if let earliest {
            return Next(text: Self.describe(earliest, now: now, calendar: calendar), onlyWhenChosen: false)
        }
        return Next(text: String(localized: "Only when you choose it"), onlyWhenChosen: true)
    }

    // MARK: - Upcoming times

    private enum Reason {
        case weekday
        case date
        case reminder
    }

    private struct Upcoming {
        let date: Date
        let reason: Reason
    }

    /// The next day of its own, the start of its date's window, and the next reminder.
    private func upcoming(now: Date, calendar: Calendar) -> [Upcoming] {
        let today = calendar.startOfDay(for: now)
        var found: [Upcoming] = []

        // Its days bring it up whether it comes up on its own or is kept out of suggestions.
        if frequency == .rotation || frequency == .onlyWhenTriggered {
            if let monthly {
                if let day = monthly.days(from: today, count: 1, calendar: calendar).first {
                    found.append(Upcoming(date: day, reason: .weekday))
                }
            } else if !weekdays.isEmpty {
                let day = (0..<7)
                    .compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
                    .first { weekdays.contains(calendar.component(.weekday, from: $0)) }
                if let day { found.append(Upcoming(date: day, reason: .weekday)) }
            }
        }

        // A dated topic is suggested from a few days before its date to the day after.
        if let eventDate {
            let eventDay = calendar.startOfDay(for: eventDate)
            if let start = calendar.date(byAdding: .day, value: -PrayerSessionBuilder.upcomingDays, to: eventDay),
               let end = calendar.date(byAdding: .day, value: 1, to: eventDay), today <= end {
                found.append(Upcoming(date: max(start, today), reason: .date))
            }
        }

        if let reminder = reminderDates.filter({ $0 > now }).min() {
            found.append(Upcoming(date: reminder, reason: .reminder))
        }
        return found
    }

    /// "Next: today, for its date" or "Next: Thursday at 7:00 AM, with a reminder".
    private static func describe(_ upcoming: Upcoming, now: Date, calendar: Calendar) -> String {
        let day = dayText(upcoming.date, now: now, calendar: calendar)
        switch upcoming.reason {
        case .weekday:
            return String(localized: "Next: \(day), one of its days")
        case .date:
            return String(localized: "Next: \(day), for its date")
        case .reminder:
            let time = upcoming.date.formatted(date: .omitted, time: .shortened)
            return String(localized: "Next: \(day) at \(time), with a reminder")
        }
    }

    /// "Next: tomorrow at 7:00 AM", when a reminder next goes off. Nil while it's off or has
    /// no time in the coming weeks.
    static func nextReminderText(
        for reminder: PrayerReminder,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> String? {
        guard let next = upcomingDates(for: [reminder], after: now, calendar: calendar).first else { return nil }
        let day = dayText(next, now: now, calendar: calendar)
        let time = next.formatted(date: .omitted, time: .shortened)
        return String(localized: "Next: \(day) at \(time)")
    }

    /// "today", "tomorrow", a weekday this week, or a date.
    private static func dayText(_ date: Date, now: Date, calendar: Calendar) -> String {
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case ...0: return String(localized: "today")
        case 1: return String(localized: "tomorrow")
        case 2...6: return date.formatted(.dateTime.weekday(.wide))
        default: return date.formatted(.dateTime.month(.abbreviated).day())
        }
    }

    // MARK: - How often

    /// How often a topic that comes up on its own does, for the editor's footer: `topicCount`
    /// topics share `picksPerSession` places a day, so each waits about their ratio in days.
    /// Nil when no places are left for them (the editor says so separately).
    static func regularEstimate(topicCount: Int, picksPerSession: Int) -> String? {
        guard topicCount > 0, picksPerSession > 0 else { return nil }
        if topicCount == 1 {
            return String(localized: "It’s the only topic taking turns, so it comes up every time you pray.")
        }
        let days = Int((Double(topicCount) / Double(picksPerSession)).rounded(.up))
        if days <= 1 {
            return String(localized: "With \(topicCount) topics taking turns, each comes up about every time you pray.")
        }
        return String(localized: "With \(topicCount) topics taking turns, each comes up about every \(days) days if you pray daily.")
    }

    // MARK: - Reminders

    /// The next times `reminders` go off over the coming weeks, for `reminderDates`.
    static func upcomingDates(
        for reminders: [PrayerReminder],
        after now: Date = .now,
        days: Int = 8,
        calendar: Calendar = .current
    ) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let upcomingDays = (0..<days).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        var dates: [Date] = []
        for reminder in reminders {
            let plan = PrayerReminderPlanner.plan(for: reminder, now: now, calendar: calendar)
            for day in upcomingDays where plan.repeatingWeekdays.contains(calendar.component(.weekday, from: day)) {
                if let date = reminder.fireDate(on: day, calendar: calendar) {
                    dates.append(date)
                }
            }
            dates += plan.oneOffDates
        }
        return dates.filter { $0 > now }.sorted()
    }
}
