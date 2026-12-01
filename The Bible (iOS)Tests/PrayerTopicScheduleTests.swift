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
        #expect(next(PrayerTopicSchedule(frequency: .everySession)).text == "Every time you pray")
        #expect(next(PrayerTopicSchedule(frequency: .nextSession)).text == "Next: the next time you pray")
        #expect(next(PrayerTopicSchedule(frequency: .once)).text == "Next: the next time you pray, then archived")
    }

    @Test func takingTurnsSaysWhenItsTurnComes() {
        #expect(next(PrayerTopicSchedule(frequency: .rotation)).text == "Next: when its turn comes")
        #expect(next(PrayerTopicSchedule(frequency: .rotation, isInTodaysSuggestions: true)).text == "Next: today, when you pray")
        #expect(next(PrayerTopicSchedule(frequency: .rotation, listSuggestion: .everyDay)).text == "Every time you pray, with the rest of its list")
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

    @Test func keptOutTopicsComeUpOnTheirDays() {
        // Monday is weekday 2, Sunday is 1.
        #expect(next(PrayerTopicSchedule(frequency: .onlyWhenTriggered, weekdays: [2])) == .init(text: "Next: today, one of its days", onlyWhenChosen: false))
        #expect(next(PrayerTopicSchedule(frequency: .onlyWhenTriggered, weekdays: [1])).text == "Next: Sunday, one of its days")
        // Every Time I Pray doesn't need days.
        #expect(next(PrayerTopicSchedule(frequency: .everySession, weekdays: [1])).text == "Every time you pray")
    }

    @Test func theRegularEstimateSharesTheDailyPlaces() {
        #expect(PrayerTopicSchedule.regularEstimate(topicCount: 24, picksPerSession: 5)
                == "With 24 topics taking turns, each comes up about every 5 days if you pray daily.")
        #expect(PrayerTopicSchedule.regularEstimate(topicCount: 4, picksPerSession: 5)
                == "With 4 topics taking turns, each comes up about every time you pray.")
        #expect(PrayerTopicSchedule.regularEstimate(topicCount: 1, picksPerSession: 5)?.hasPrefix("It’s the only") == true)
        // With no places left, the editor's other warning explains instead.
        #expect(PrayerTopicSchedule.regularEstimate(topicCount: 10, picksPerSession: 0) == nil)
    }

    @Test func archivingAfterTheDateIsNamedInTheNextLine() {
        let schedule = PrayerTopicSchedule(frequency: .onlyWhenTriggered, eventDate: day(10), archivesAfterDate: true)
        #expect(next(schedule).text == "Next: Dec 14, for its date · archived after Dec 18")
        // Without the setting, nothing is added.
        #expect(next(PrayerTopicSchedule(frequency: .onlyWhenTriggered, eventDate: day(10))).text == "Next: Dec 14, for its date")
    }

    @MainActor
    @Test func aTopicArchivesOnceTheDayAfterItsDateHasPassed() {
        let topic = PrayerTopic(title: "Interview")
        topic.eventDate = day(3)            // Thursday, December 10
        topic.archivesAfterEventDate = true

        #expect(!topic.isPastItsEvent(at: day(3), calendar: calendar))
        #expect(!topic.isPastItsEvent(at: day(4, hour: 23), calendar: calendar)) // the day after
        #expect(topic.isPastItsEvent(at: day(5), calendar: calendar))

        topic.archivesAfterEventDate = false
        #expect(!topic.isPastItsEvent(at: day(30), calendar: calendar))
    }

    @MainActor
    @Test func archivingClearsTheSettingSoAnUnarchivedTopicStays() {
        let topic = PrayerTopic(title: "Interview")
        topic.eventDate = day(-5)
        topic.archivesAfterEventDate = true
        topic.archive(at: monday)
        #expect(!topic.archivesAfterEventDate)

        topic.unarchive()
        #expect(!topic.isPastItsEvent(at: monday, calendar: calendar))
    }
}
