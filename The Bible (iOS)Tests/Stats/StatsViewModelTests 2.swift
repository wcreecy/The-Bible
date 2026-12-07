import Foundation
import Testing
@testable import Bible

@MainActor
struct StatsViewModelTests {
    @Test
    func changesMadeWhileHiddenRefreshWhenStatsReturns() async throws {
        let model = StatsViewModel()
        #expect(model.start())
        model.stop()
        // Let the observation task begin listening before the change is posted.
        try await Task.sleep(for: .milliseconds(100))

        NotificationCenter.default.post(name: .bibleStatsExternallyUpdated, object: nil)
        try await Task.sleep(for: .milliseconds(100))

        #expect(model.start())
    }

    @Test
    func yourWeekCountsChaptersFirstFinishedInTheLastSevenDays() throws {
        let calendar = ActivityDayStore.calendar
        let now = Date()
        func daysAgo(_ days: Int) throws -> Date {
            try #require(calendar.date(byAdding: .day, value: -days, to: now))
        }
        let completions = [
            "John:1": now,
            "John:2": try daysAgo(6),
            "John:3": try daysAgo(7),
            "Acts:1": try daysAgo(30)
        ]
        #expect(StatsViewModel.chaptersFinished(completions, inLast: 7, now: now, calendar: calendar) == 2)
        #expect(StatsViewModel.chaptersFinished([:], inLast: 7, now: now, calendar: calendar) == 0)
    }
}
