import Foundation
import Testing
@testable import Bible

/// The in-app timer only fires while the app runs, so a refresh missed while it was closed
/// must be caught when it opens.
struct VOTDScheduleTests {
    private let calendar = Calendar.autoupdatingCurrent

    private func date(day: Int, hour: Int, minute: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour, minute: minute)))
    }

    private func isDue(_ frequency: VOTDRefreshFrequency, changed: Date?, now: Date) -> Bool {
        VOTDSchedule.isRefreshDue(
            lastChangedAt: changed,
            frequency: frequency,
            first: (6, 0),
            second: (18, 0),
            from: now
        )
    }

    @Test func twiceDailyCatchesUpAfterMissedMorningRefresh() throws {
        // Verse picked last night, app opened after the 6 AM refresh.
        #expect(isDue(.custom, changed: try date(day: 9, hour: 19), now: try date(day: 10, hour: 8)))
        // Verse picked after this morning's refresh: nothing to do until 6 PM.
        #expect(!isDue(.custom, changed: try date(day: 10, hour: 7), now: try date(day: 10, hour: 12)))
        #expect(isDue(.custom, changed: try date(day: 10, hour: 7), now: try date(day: 10, hour: 18, minute: 30)))
    }

    @Test func beforeFirstRefreshUsesYesterdaysEveningTime() throws {
        #expect(isDue(.custom, changed: try date(day: 9, hour: 12), now: try date(day: 10, hour: 2)))
        #expect(!isDue(.custom, changed: try date(day: 9, hour: 19), now: try date(day: 10, hour: 2)))
    }

    @Test func dailyIgnoresSecondTime() throws {
        #expect(!isDue(.daily, changed: try date(day: 10, hour: 7), now: try date(day: 10, hour: 20)))
        #expect(isDue(.daily, changed: try date(day: 10, hour: 7), now: try date(day: 11, hour: 6, minute: 5)))
    }

    @Test func hourlyRefreshesOncePerHour() throws {
        #expect(!isDue(.hourly, changed: try date(day: 10, hour: 10, minute: 30), now: try date(day: 10, hour: 10, minute: 50)))
        #expect(isDue(.hourly, changed: try date(day: 10, hour: 10, minute: 30), now: try date(day: 10, hour: 11, minute: 1)))
    }

    @Test func unknownLastChangeIsDue() throws {
        #expect(isDue(.custom, changed: nil, now: try date(day: 10, hour: 12)))
    }
}
