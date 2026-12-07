import Foundation
import Testing
@testable import Bible

/// The gentler stats copy: days instead of minutes, no comparisons that can go down, and
/// streak wording that invites rather than warns.
@MainActor
struct StatsWordingTests {
    private var calendar: Calendar { ActivityDayStore.calendar }

    private func day(_ offset: Int, from now: Date) -> String {
        let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))!
        return BibleStatsStore.isoDateString(date, calendar: calendar)
    }

    // MARK: - Your Week

    @Test
    func yourWeekLeadsWithDaysRead() {
        #expect(WeeklyReadingSummaryCard.headline(activeDays: 5) == "You read on 5 of the last 7 days.")
        #expect(WeeklyReadingSummaryCard.headline(activeDays: 1) == "You read on 1 of the last 7 days.")
        #expect(WeeklyReadingSummaryCard.headline(activeDays: 9) == "You read on 7 of the last 7 days.")
        #expect(WeeklyReadingSummaryCard.headlineDetail(chaptersFinished: 3) == "You finished 3 chapters this week.")
        #expect(WeeklyReadingSummaryCard.headlineDetail(chaptersFinished: 1) == "You finished a chapter this week.")
        #expect(WeeklyReadingSummaryCard.headlineDetail(chaptersFinished: 0) == "Every day in the Word counts, whatever you read.")
        #expect(WeeklyReadingSummaryCard.countValue(5) == "5")
        #expect(WeeklyReadingSummaryCard.countValue(0) == "—")
    }

    // MARK: - Reading Insights recent days

    @Test
    func recentDaysCountOnlyFromTheFirstDayOfReading() {
        let now = Date()
        // Started 4 days ago; read on 2 of the 4 past days.
        let days = ActivityDayRecord(days: [day(-4, from: now), day(-1, from: now)])
        let recent = ReadingInsightsCalculator.recentDays(days, now: now, calendar: calendar)
        #expect(recent.read == 2)
        #expect(recent.counted == 4)
    }

    @Test
    func todayCountsOnlyOnceItsRead() {
        let now = Date()
        let notYet = ReadingInsightsCalculator.recentDays(ActivityDayRecord(days: [day(-1, from: now)]), now: now, calendar: calendar)
        #expect(notYet.read == 1)
        #expect(notYet.counted == 1)

        let read = ReadingInsightsCalculator.recentDays(
            ActivityDayRecord(days: [day(-1, from: now), day(0, from: now)]), now: now, calendar: calendar
        )
        #expect(read.read == 2)
        #expect(read.counted == 2)
    }

    @Test
    func recentDaysUseTheWholeWindowForLongerHistories() {
        let now = Date()
        let longAgo = ReadingInsightsCalculator.recentDays(ActivityDayRecord(days: [day(-90, from: now)]), now: now, calendar: calendar)
        #expect(longAgo.counted == 29)

        // Older versions' undated history means reading began before the first date.
        let earlier = ReadingInsightsCalculator.recentDays(
            ActivityDayRecord(days: [day(-2, from: now)], earlierBestStreak: 5), now: now, calendar: calendar
        )
        #expect(earlier.counted == 29)

        let none = ReadingInsightsCalculator.recentDays(ActivityDayRecord(), now: now, calendar: calendar)
        #expect(none.counted == 0)
    }

    @Test
    func recentDaysTextShowsCountsRatherThanAPercent() {
        #expect(ReadingInsights.daysText(read: 13, counted: 18) == "13 of 18 days")
        #expect(ReadingInsights.daysText(read: 1, counted: 1) == "1 of 1 day")
        #expect(ReadingInsights.daysText(read: 0, counted: 0) == "—")
    }

    // MARK: - Streaks

    @Test
    func todayLineInvitesRatherThanWarns() {
        #expect(StreakWording.readToday == "You read today")
        #expect(StreakWording.notYetToday(current: 12) == "Read today and it's 13 days in a row.")
        #expect(StreakWording.notYetToday(current: 0) == "Any reading today counts.")
    }

    @Test
    func nextMilestoneNamesTheTargetWithoutACountdown() {
        #expect(StreakWording.nextMilestone(after: 3) == "Next milestone: 7 days")
        #expect(StreakWording.nextMilestone(after: 27) == "Next milestone: 30 days")
        #expect(StreakWording.nextMilestone(after: 200) == "Next milestone: 1 year")
        #expect(StreakWording.nextMilestone(after: 400) == "Next milestone: 2 years")
    }

    @Test
    func dayWithoutReadingIsNotCalledMissed() {
        #expect(StreakWording.dayStatusAccessibility(.missed) == "no reading")
        #expect(StreakWording.dayStatusAccessibility(.completed) == "read")
        #expect(StreakWording.dayStatusAccessibility(.future) == "upcoming day")
        #expect(StreakWording.dayStatusAccessibility(.today) == "today, not read yet")
    }

    @Test
    func reminderNeverPromisesAStreakThatIsNotThere() {
        let running = StreakWording.reminder(current: 12)
        #expect(running.title == "A few minutes in the Word")
        #expect(running.body == "Read today and it's 13 days in a row.")

        let general = StreakWording.reminder(current: 0)
        #expect(general.title == "Time in the Word")
        #expect(general.body == "A few minutes of reading today is a good place to start.")
    }

    // MARK: - Games

    @Test
    func gameWeekShowsDaysPlayedRatherThanAComparison() {
        #expect(GameWeekSummaryCardView.daysPlayedText(4) == "You played on 4 of the last 7 days.")
        #expect(GameWeekSummaryCardView.daysPlayedText(-1) == "You played on 0 of the last 7 days.")
        #expect(GameInsightsCardView.streakInvitation(current: 5) == "5 days in a row. Play today to add another.")
        #expect(GameInsightsCardView.streakInvitation(current: 1) == "1 day in a row. Play today to add another.")
    }

    // MARK: - Tier B: ended streaks, prayer days, counts without rankings

    @Test
    func runnerRemembersTheRunThatJustEnded() {
        var runner = StreakRunner()
        for met in [true, true, true, false, true, false, false] {
            runner.advance(goalMet: met)
        }
        #expect(runner.run == 0)
        #expect(runner.lastRun == 1)
        #expect(runner.best == 3)

        // A run carried in still counts as the last run once it ends.
        var archived = StreakRunner(run: 12, best: 20)
        archived.advance(goalMet: false)
        #expect(archived.lastRun == 12)

        var fresh = StreakRunner()
        fresh.advance(goalMet: false)
        #expect(fresh.lastRun == 0)
    }

    @Test
    func endedStreakIsDescribedInThePastTenseWithAnInvitation() {
        #expect(StreakWording.endedRunCaption(lastRun: 12) == "Your last run was 12 days. Read today to begin again.")
        #expect(StreakWording.endedRunCaption(lastRun: 1) == "Your last run was 1 day. Read today to begin again.")
        #expect(StreakWording.endedRunCaption(lastRun: 0) == "Read today to begin a streak.")
        #expect(StreakWording.daysReadThisWeekUnit(1) == "day read this week")
        #expect(StreakWording.daysReadThisWeekUnit(2) == "days read this week")
    }

    @Test
    func daysReadThisWeekCountsAnyReadingUpToToday() {
        let now = Date()
        let dates = (-3...3).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        // Future days can't have reading, but shouldn't count if they somehow do.
        let days = ActivityDayRecord(days: [day(-3, from: now), day(-1, from: now), day(2, from: now)])
        let summary = StreakTracker.summary(days: days, now: now, calendar: calendar)
        #expect(StreaksViewModel.daysRead(in: dates, summary: summary, calendar: calendar, today: now) == 2)
    }

    @Test
    func yourWeekMentionsPrayerInDaysOnly() {
        #expect(WeeklyReadingSummaryCard.prayerLine(days: 3) == "You prayed on 3 of the last 7 days.")
        #expect(WeeklyReadingSummaryCard.prayerLine(days: 12) == "You prayed on 7 of the last 7 days.")
    }

    @Test
    func prayerCardShowsDaysAndTheStreak() {
        #expect(PrayerStatsCard.daysText(3) == "3 of 7")
        #expect(PrayerStatsCard.daysText(9) == "7 of 7")
        #expect(PrayerStatsCard.dayCount(1) == "1 day")
        #expect(PrayerStatsCard.dayCount(21) == "21 days")
        #expect(!PrayerStatsCard.countingNote.isEmpty)
    }

    @Test
    func prayerTopicsShowCountsWithoutZeros() {
        var summary = PrayerTopicMonthSummary()
        #expect(PrayerTopicStatsSection.headline(summary) == "Pray through your list to see this month here.")
        summary.prayedTimes = 42
        summary.answered = 3
        #expect(PrayerTopicStatsSection.headline(summary) == "Prayed 42 times · 3 answered")
    }
}
