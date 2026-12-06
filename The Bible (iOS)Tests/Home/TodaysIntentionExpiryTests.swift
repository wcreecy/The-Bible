import Foundation
import Testing
@testable import Bible

/// Today's Intention lasts until the end of the day it was saved.
struct TodaysIntentionExpiryTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        return calendar
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    @Test
    func anIntentionLastsThroughTheDayItWasSaved() {
        #expect(!FocusViewModel.isExpired(savedAt: date(5, 6), now: date(5, 23, 59), calendar: calendar))
    }

    @Test
    func anIntentionEndsAtMidnight() {
        #expect(FocusViewModel.isExpired(savedAt: date(5, 23, 50), now: date(6, 0, 1), calendar: calendar))
        #expect(FocusViewModel.isExpired(savedAt: date(1, 9), now: date(5, 9), calendar: calendar))
    }

    @Test
    func nothingSavedNeverExpires() {
        #expect(!FocusViewModel.isExpired(savedAt: nil, now: date(5, 9), calendar: calendar))
    }
}
