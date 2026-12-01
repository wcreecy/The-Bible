import Foundation
import Testing
@testable import Bible

struct PrayerTopicScheduleTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    /// Monday, December 7, 2026, at 9 AM in New York.
    private var monday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 9))!
    }

    private func day(_ offset: Int, hour: Int = 9) -> Date {
        calendar.date(byAdding: .day, value: offset, to: monday)!
            .addingTimeInterval(TimeInterval((hour - 9) * 3600))
    }

    private func next(_ schedule: PrayerTopicSchedule) -> PrayerTopicSchedule.Next {
        schedule.next(now: monday, calendar: calendar)
    }

    @Test func oneTimeAndEverySessionChoicesNameTheNextSession() {
        #expect(next(PrayerTopicSchedule(frequency: .everySession)).text == "In every prayer session")
        #expect(next(PrayerTopicSchedule(frequency: .nextSession)).text == "Next: your next prayer session")
        #expect(next(PrayerTopicSchedule(frequency: .once)).text == "Next: your next prayer session, then archived")
    }

    @Test func takingTurnsSaysWhenItsTurnComes() {
        #expect(next(PrayerTopicSchedule(frequency: .rotation)).text == "Next: when its turn comes in your suggestions")
        #expect(next(PrayerTopicSchedule(frequency: .rotation, isInTodaysSuggestions: true)).text == "Next: today’s suggested session")
        #expect(next(PrayerTopicSchedule(frequency: .rotation, listSuggestion: .everyDay)).text == "Every day, with the rest of its list")
    }

    @Test func itsOwnDaysComeFirstWhenSooner() {
        // Monday is weekday 2, Thursday is 5.
        #expect(next(PrayerTopicSchedule(frequency: .rotation, weekdays: [2])).text == "Next: today, one of its days")
        #expect(next(PrayerTopicSchedule(frequency: .rotation, weekdays: [5])).text == "Next: Thursday, one of its days")
    }

    @Test func aDatedTopicComesUpAFewDaysBefore() {
        let onlyChosen = PrayerTopicSchedule(frequency: .onlyWhenTriggered, eventDate: day(10))
        #expect(next(onlyChosen).text == "Next: Dec 14, for its date")

        let soon = PrayerTopicSchedule(frequency: .onlyWhenTriggered, eventDate: day(2))
        #expect(next(soon).text == "Next: today, for its date")

        // Past its window, a date no longer brings it up.
        let past = PrayerTopicSchedule(frequency: .onlyWhenTriggered, eventDate: day(-3))
        #expect(next(past).onlyWhenChosen)
    }

    @Test func aReminderBringsItUp() {
        let schedule = PrayerTopicSchedule(frequency: .onlyWhenTriggered, reminderDates: [day(1, hour: 7)])
        let result = next(schedule)
        #expect(result.text.hasPrefix("Next: tomorrow at 7"))
        #expect(result.text.hasSuffix(", with a reminder"))
        #expect(!result.onlyWhenChosen)
    }

    @Test func onlyWhenChosenWithNothingElseIsFlagged() {
        #expect(next(PrayerTopicSchedule(frequency: .onlyWhenTriggered)) == .init(text: "Only when you choose it", onlyWhenChosen: true))
        // A Take Turns topic in a list set to Only When I Choose is the same.
        #expect(next(PrayerTopicSchedule(frequency: .rotation, listSuggestion: .whenChosen)).onlyWhenChosen)
        // Its own days still bring it up there.
        #expect(!next(PrayerTopicSchedule(frequency: .rotation, weekdays: [5], listSuggestion: .whenChosen)).onlyWhenChosen)
    }

    @Test func onlyWhenChosenTopicsIgnoreWeekdays() {
        #expect(next(PrayerTopicSchedule(frequency: .onlyWhenTriggered, weekdays: [2])).onlyWhenChosen)
    }
}
