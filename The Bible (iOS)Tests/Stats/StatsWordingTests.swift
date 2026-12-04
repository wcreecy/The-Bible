import Foundation
import Testing
@testable import Bible

/// The gentler stats copy: days before minutes, no comparisons that can go down, and
/// streak wording that invites rather than warns.
@MainActor
struct StatsWordingTests {
    /// More than the largest daily goal (240 minutes), so a day always meets it.
    private let goalMetSeconds = 15_000

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }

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
        #expect(WeeklyReadingSummaryCard.headlineDetail(topBook: "John") == "Most of your time was in John.")
        #expect(WeeklyReadingSummaryCard.headlineDetail(topBook: nil) == "Keep reading to discover your most-read book.")
        #expect(WeeklyReadingSummaryCard.daysReadValue(5) == "5")
        #expect(WeeklyReadingSummaryCard.daysReadValue(0) == "—")
    }

    // MARK: - Reading Insights goal days

    @Test
    func goalDaysCountOnlyFromTheFirstDayOfReading() {
        let now = Date()
        // Started 4 days ago; reached the goal on 2 of the 4 past days.
        let totals = [
            day(-4, from: now): goalMetSeconds,
            day(-3, from: now): 10,
            day(-1, from: now): goalMetSeconds
        ]

        let days = ReadingInsightsCalculator.goalDays(
            dailyTotals: totals,
            hasArchivedHistory: false,
            now: now,
            calendar: calendar
        )

        #expect(days.met == 2)
        #expect(days.evaluated == 4)
    }

    @Test
    func todayCountsOnlyOnceItsGoalIsReached() {
        let now = Date()
        let notYet = ReadingInsightsCalculator.goalDays(
            dailyTotals: [day(-1, from: now): goalMetSeconds, day(0, from: now): 0],
            hasArchivedHistory: false,
            now: now,
            calendar: calendar
        )
        #expect(notYet.met == 1)
        #expect(notYet.evaluated == 1)

        let reached = ReadingInsightsCalculator.goalDays(
            dailyTotals: [day(-1, from: now): goalMetSeconds, day(0, from: now): goalMetSeconds],
            hasArchivedHistory: false,
            now: now,
            calendar: calendar
        )
        #expect(reached.met == 2)
        #expect(reached.evaluated == 2)
    }

    @Test
    func goalDaysUseTheWholeWindowForLongerHistories() {
        let now = Date()
        let longAgo = ReadingInsightsCalculator.goalDays(
            dailyTotals: [day(-90, from: now): goalMetSeconds],
            hasArchivedHistory: false,
            now: now,
            calendar: calendar
        )
        #expect(longAgo.evaluated == 29)

        // Archived reading predates the per-day records, so the window isn't shortened.
        let archived = ReadingInsightsCalculator.goalDays(
            dailyTotals: [:],
            hasArchivedHistory: true,
            now: now,
            calendar: calendar
        )
        #expect(archived.met == 0)
        #expect(archived.evaluated == 29)

        let none = ReadingInsightsCalculator.goalDays(
            dailyTotals: [:],
            hasArchivedHistory: false,
            now: now,
            calendar: calendar
        )
        #expect(none.evaluated == 0)
    }

    @Test
    func goalDaysTextShowsCountsRatherThanAPercent() {
        #expect(ReadingInsights.goalDaysText(met: 13, evaluated: 18) == "13 of 18 days")
        #expect(ReadingInsights.goalDaysText(met: 1, evaluated: 1) == "1 of 1 day")
        #expect(ReadingInsights.goalDaysText(met: 0, evaluated: 0) == "—")
    }

    // MARK: - Streaks and the daily goal

    @Test
    func goalLineInvitesRatherThanWarns() {
        #expect(StreakWording.goalRemaining(minutesLeft: 4) == "4 min to today's goal")
        #expect(StreakWording.goalRemaining(minutesLeft: 0) == "1 min to today's goal")
        #expect(StreakWording.goalReached(minutesRead: 12) == "Today's goal reached · 12 min")
        #expect(StreakWording.goalProgress(minutesRead: 3, goalMinutes: 5, current: 12) == "3 of 5 min today · 12 days in a row so far")
        #expect(StreakWording.goalProgress(minutesRead: 3, goalMinutes: 5, current: 1) == "3 of 5 min today · 1 day in a row so far")
        #expect(StreakWording.goalProgress(minutesRead: 3, goalMinutes: 5, current: 0) == "3 of 5 min today")
    }

    @Test
    func nextMilestoneNamesTheTargetWithoutACountdown() {
        #expect(StreakWording.nextMilestone(after: 3) == "Next milestone: 7 days")
        #expect(StreakWording.nextMilestone(after: 27) == "Next milestone: 30 days")
        #expect(StreakWording.nextMilestone(after: 200) == "Next milestone: 1 year")
        #expect(StreakWording.nextMilestone(after: 400) == "Next milestone: 2 years")
    }

    @Test
    func dayWithoutTheGoalIsNotCalledMissed() {
        #expect(StreakWording.dayStatusAccessibility(.missed) == "goal not reached")
        #expect(StreakWording.dayStatusAccessibility(.completed) == "daily goal reached")
        #expect(StreakWording.dayStatusAccessibility(.future) == "upcoming day")
        #expect(StreakWording.dayStatusAccessibility(.today) == nil)
    }

    @Test
    func reminderNeverPromisesAStreakThatIsNotThere() {
        let running = StreakWording.reminder(current: 12, minutesLeft: 4)
        #expect(running.title == "A few minutes in the Word")
        #expect(running.body == "4 min reaches today's reading goal. 12 days in a row so far.")

        for general in [StreakWording.reminder(current: 0, minutesLeft: 4), StreakWording.reminder(current: 5, minutesLeft: nil)] {
            #expect(general.title == "Time in the Word")
            #expect(general.body == "A few minutes of reading today is a good place to start.")
        }
    }

    // MARK: - Prayer & Study and games

    @Test
    func everyPrayerAndStudySourceSaysHowItIsCounted() {
        for source in PrayerStatsCardSource.allCases {
            #expect(!source.countingNote.isEmpty)
        }
        #expect(PrayerStatsCardSource.prayer.countingNote.contains("overlap with reading"))
    }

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

        // A run carried in from the archive still counts as the last run once it ends.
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
        #expect(StreakWording.endedRunCaption(lastRun: 0) == "Reach today's goal to begin a streak.")
        #expect(StreakWording.daysReadThisWeekUnit(1) == "day read this week")
        #expect(StreakWording.daysReadThisWeekUnit(2) == "days read this week")
    }

    @Test
    func daysReadThisWeekCountsAnyReadingUpToToday() {
        let now = Date()
        let dates = (-3...3).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now)) }
        let totals = [
            day(-3, from: now): 30,
            day(-1, from: now): goalMetSeconds,
            day(0, from: now): 0,
            // Future days can't have reading, but shouldn't count if they somehow do.
            day(2, from: now): 600
        ]
        #expect(StreaksViewModel.daysRead(in: dates, dailyTotals: totals, calendar: calendar, today: now) == 2)
    }

    @Test
    func yourWeekMentionsPrayerInDaysOnly() {
        #expect(WeeklyReadingSummaryCard.prayerLine(days: 3) == "You prayed on 3 of the last 7 days.")
        #expect(WeeklyReadingSummaryCard.prayerLine(days: 12) == "You prayed on 7 of the last 7 days.")
    }

    @Test
    func prayerDaysNeedAMinuteLikeTheStreak() {
        let now = Date()
        let totals = [
            day(0, from: now): 60,
            day(-2, from: now): 59,
            day(-6, from: now): 600,
            day(-7, from: now): 600
        ]
        #expect(PrayerStatsSummary.activeDays(inLast: 7, dailyTotals: totals, now: now, calendar: calendar) == 2)

        var summary = PrayerStatsSummary()
        summary.week = [(now, 120), (now, 30), (now, 0), (now, 60)]
        #expect(summary.daysThisWeek == 2)
    }

    @Test
    func prayerAndStudyCardLeadsWithDaysAndKeepsStreaksForPrayerOnly() {
        #expect(PrayerStatsCardSource.daysText(3) == "3 of 7")
        #expect(PrayerStatsCardSource.dayCount(1) == "1 day")
        #expect(PrayerStatsCardSource.dayCount(21) == "21 days")
        #expect(PrayerStatsCardSource.allCases.filter(\.showsStreak) == [.prayer])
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
