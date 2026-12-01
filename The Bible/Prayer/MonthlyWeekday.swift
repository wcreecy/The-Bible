import Foundation

/// One weekday in each month, such as the third Sunday, the fifth Monday, or the last Friday.
/// Used by monthly prayer reminders and by topics prayed for on certain days.
nonisolated struct MonthlyWeekday: Codable, Hashable, Sendable {
    /// `1...4` for the first through fourth; `last` and `fifth` below. Reminders have always
    /// saved 5 for the last weekday, so it keeps that value and the fifth is 6.
    var ordinal: Int
    /// `Calendar` weekday number, 1 is Sunday.
    var weekday: Int

    static let last = 5
    static let fifth = 6

    /// The choices in the order shown: First through Fifth, then Last.
    static let ordinals: [Int] = [1, 2, 3, 4, fifth, last]

    static func ordinalName(_ ordinal: Int) -> String {
        switch ordinal {
        case 1: String(localized: "First")
        case 2: String(localized: "Second")
        case 3: String(localized: "Third")
        case 4: String(localized: "Fourth")
        case fifth: String(localized: "Fifth")
        default: String(localized: "Last")
        }
    }

    /// Whether some months don't have this day, as with any fifth weekday.
    var skipsSomeMonths: Bool { ordinal == Self.fifth }

    /// "Every Third Sunday"
    func summary(calendar: Calendar = .current) -> String {
        let weekdayName = calendar.weekdaySymbols[max(1, min(7, weekday)) - 1]
        return String(localized: "Every \(Self.ordinalName(ordinal)) \(weekdayName)")
    }

    /// Whether `date` falls on this weekday of its month.
    func matches(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard calendar.component(.weekday, from: date) == weekday else { return false }
        let day = calendar.component(.day, from: date)
        if ordinal == Self.last {
            guard let days = calendar.range(of: .day, in: .month, for: date)?.count else { return false }
            return day + 7 > days
        }
        // The nth weekday of a month falls on days 7(n-1)+1 through 7n.
        let nth = ordinal == Self.fifth ? 5 : ordinal
        return (day - 1) / 7 + 1 == nth
    }

    /// The days this falls on from `start`'s day onward, soonest first. A fifth weekday
    /// can skip a few months, so this looks up to `limit` days ahead.
    func days(from start: Date, count: Int, limit: Int = 400, calendar: Calendar = .current) -> [Date] {
        let first = calendar.startOfDay(for: start)
        var found: [Date] = []
        for offset in 0..<limit {
            guard found.count < count,
                  let day = calendar.date(byAdding: .day, value: offset, to: first) else { break }
            if matches(day, calendar: calendar) {
                found.append(day)
            }
        }
        return found
    }
}
