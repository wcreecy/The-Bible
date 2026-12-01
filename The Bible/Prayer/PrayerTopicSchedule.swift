import Foundation

/// When a prayer topic will next come up, in words, for the Prayer Plan screen. Follows the
/// rules `PrayerSessionBuilder` uses to choose topics, so the line matches what happens.
nonisolated struct PrayerTopicSchedule {
    var frequency: PrayerFrequency
    /// `Calendar` weekday numbers on which a Take Turns topic is in every session.
    var weekdays: Set<Int> = []
    var eventDate: Date?
    /// The suggestion setting of the topic's list; nil for a topic without one.
    var listSuggestion: PrayerListSuggestion?
    /// Upcoming times of the reminders that bring this topic up, in any order.
    var reminderDates: [Date] = []
    /// Whether today's suggested session already includes the topic.
    var isInTodaysSuggestions = false

    /// One line about the next time the topic comes up, and whether it only comes up when
    /// chosen by hand (so the editor can say so).
    struct Next: Equatable {
        let text: String
        let onlyWhenChosen: Bool
    }

    func next(now: Date = .now, calendar: Calendar = .current) -> Next {
        switch frequency {
        case .everySession:
            return Next(text: String(localized: "In every prayer session"), onlyWhenChosen: false)
        case .nextSession:
            return Next(text: String(localized: "Next: your next prayer session"), onlyWhenChosen: false)
        case .once:
            return Next(text: String(localized: "Next: your next prayer session, then archived"), onlyWhenChosen: false)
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
                return Next(text: String(localized: "Every day, with the rest of its list"), onlyWhenChosen: false)
            }
            if isInTodaysSuggestions {
                return Next(text: String(localized: "Next: today’s suggested session"), onlyWhenChosen: false)
            }
            if let earliest {
                return Next(text: Self.describe(earliest, now: now, calendar: calendar), onlyWhenChosen: false)
            }
            return Next(text: String(localized: "Next: when its turn comes in your suggestions"), onlyWhenChosen: false)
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

        // Only Take Turns topics are in every session on their days.
        if frequency == .rotation, !weekdays.isEmpty {
            let day = (0..<7)
                .compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
                .first { weekdays.contains(calendar.component(.weekday, from: $0)) }
            if let day { found.append(Upcoming(date: day, reason: .weekday)) }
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
