import Foundation

enum VOTDRefreshFrequency: String, CaseIterable, Identifiable {
    case custom
    case hourly
    case daily

    var id: String { rawValue }

    var title: String {
        switch self {
        case .custom:
            return "Twice Daily"
        case .hourly:
            return "Hourly"
        case .daily:
            return "Daily"
        }
    }
}

enum VOTDSchedule {
    // Build a Date for "today at hour:minute" in the user’s current calendar/time zone.
    static func dateForToday(hour: Int, minute: Int, from now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Date? {
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent
        let base = cal.dateComponents([.year, .month, .day], from: now)
        var comps = DateComponents()
        comps.year = base.year
        comps.month = base.month
        comps.day = base.day
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return cal.date(from: comps)
    }

    // Given one or two (hour, minute) pairs, return the next scheduled refresh Date from "now".
    // If both times today have passed, returns tomorrow’s first time.
    static func nextAutoRefreshDate(
        frequency: VOTDRefreshFrequency = .custom,
        first: (hour: Int, minute: Int),
        second: (hour: Int, minute: Int)? = nil,
        from now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> Date {
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent

        if frequency == .hourly {
            let startOfHour = cal.dateInterval(of: .hour, for: now)?.start ?? now
            return cal.date(byAdding: .hour, value: 1, to: startOfHour) ?? now.addingTimeInterval(3600)
        }

        guard let firstToday = dateForToday(hour: first.hour, minute: first.minute, from: now, calendar: cal) else {
            return now
        }

        if frequency == .custom, let second {
            guard let secondToday = dateForToday(hour: second.hour, minute: second.minute, from: now, calendar: cal) else {
                return now
            }
            if now < firstToday { return firstToday }
            if now < secondToday { return secondToday }
        } else if now < firstToday {
            return firstToday
        }

        let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now
        return dateForToday(hour: first.hour, minute: first.minute, from: tomorrow, calendar: cal) ?? now
    }

    /// The most recent scheduled refresh at or before `now`, or nil if none can be built.
    static func previousAutoRefreshDate(
        frequency: VOTDRefreshFrequency = .custom,
        first: (hour: Int, minute: Int),
        second: (hour: Int, minute: Int)? = nil,
        from now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> Date? {
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent

        if frequency == .hourly {
            return cal.dateInterval(of: .hour, for: now)?.start
        }

        var times = [first]
        if frequency == .custom, let second { times.append(second) }
        let yesterday = cal.date(byAdding: .day, value: -1, to: now) ?? now
        return [now, yesterday]
            .flatMap { day in times.compactMap { dateForToday(hour: $0.hour, minute: $0.minute, from: day, calendar: cal) } }
            .filter { $0 <= now }
            .max()
    }

    /// Whether a scheduled refresh has passed since the verse last changed. The in-app timer
    /// only fires while the app is running, so this catches the refreshes it missed.
    static func isRefreshDue(
        lastChangedAt: Date?,
        frequency: VOTDRefreshFrequency = .custom,
        first: (hour: Int, minute: Int),
        second: (hour: Int, minute: Int)? = nil,
        from now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> Bool {
        guard let lastChangedAt else { return true }
        guard let previous = previousAutoRefreshDate(
            frequency: frequency, first: first, second: second, from: now, calendar: calendar
        ) else { return false }
        return lastChangedAt < previous
    }

    // Builds a user-facing description like:
    // "Next auto refresh: Today at 6:00 AM" or "Tomorrow at 6:00 PM" or "Mar 12 at 6:00 AM"
    static func nextAutoRefreshDescription(
        frequency: VOTDRefreshFrequency = .custom,
        first: (hour: Int, minute: Int),
        second: (hour: Int, minute: Int)? = nil,
        from now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = .autoupdatingCurrent
    ) -> String {
        var cal = calendar
        cal.timeZone = .autoupdatingCurrent

        let next = nextAutoRefreshDate(frequency: frequency, first: first, second: second, from: now, calendar: cal)
        let isToday = cal.isDate(now, inSameDayAs: next)
        let isTomorrow = cal.isDate(next, inSameDayAs: cal.date(byAdding: .day, value: 1, to: now) ?? next)

        let dayString: String = {
            if isToday { return "Today" }
            if isTomorrow { return "Tomorrow" }
            // Fallback to a short date for other days
            let df = DateFormatter()
            df.locale = locale
            df.calendar = cal
            df.timeZone = cal.timeZone
            df.setLocalizedDateFormatFromTemplate("MMM d") // e.g., "Mar 12"
            return df.string(from: next)
        }()

        let timeString: String = {
            let tf = DateFormatter()
            tf.locale = locale
            tf.calendar = cal
            tf.timeZone = cal.timeZone
            tf.timeStyle = .short
            tf.dateStyle = .none
            return tf.string(from: next)
        }()

        return "Next auto refresh: \(dayString) at \(timeString)"
    }
}
