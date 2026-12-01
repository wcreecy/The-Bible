import Foundation
import Testing
import UserNotifications
@testable import Bible

@MainActor
struct PrayerReminderTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    /// Monday, December 7, 2026, at `hour`:`minute` in New York.
    private func monday(hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: hour, minute: minute))!
    }

    private func reminder(hour: Int = 7, weekdays: Set<Int> = Set(1...7)) -> PrayerReminder {
        var reminder = PrayerReminder()
        reminder.hour = hour
        reminder.weekdays = weekdays
        return reminder
    }

    /// A fresh, empty defaults suite, removed when the test ends.
    private func makeDefaults() -> UserDefaults {
        let name = "PrayerReminderTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Planning

    @Test func everyChosenDayRepeatsWeekly() {
        let plan = PrayerReminderPlanner.plan(
            for: reminder(weekdays: [2, 4, 6]), now: monday(hour: 6), calendar: calendar
        )
        #expect(plan.repeatingWeekdays == [2, 4, 6])
        #expect(plan.oneOffDates.isEmpty)
    }

    @Test func prayingDoesNotSuppressALaterReminderOnTheSameDay() {
        let plan = PrayerReminderPlanner.plan(
            for: reminder(hour: 18), now: monday(hour: 9), calendar: calendar
        )
        #expect(plan.repeatingWeekdays == Set(1...7))
        #expect(plan.oneOffDates.isEmpty)
    }

    @Test func offOrDaylessRemindersAreNotScheduled() {
        var off = reminder()
        off.isEnabled = false
        #expect(PrayerReminderPlanner.plan(for: off, now: monday(hour: 6), calendar: calendar).isEmpty)
        #expect(PrayerReminderPlanner.plan(for: reminder(weekdays: []), now: monday(hour: 6), calendar: calendar).isEmpty)
    }

    @Test func monthlyThirdFridayCreatesFutureDatedReminders() {
        var monthly = reminder()
        monthly.frequency = .monthly
        monthly.monthlyOrdinal = 3
        monthly.monthlyWeekday = 6

        let plan = PrayerReminderPlanner.plan(for: monthly, now: monday(hour: 6), calendar: calendar)

        #expect(plan.repeatingWeekdays.isEmpty)
        #expect(plan.oneOffDates.first == calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 7)))
    }

    // MARK: Store

    @Test func theOldDailyReminderCarriesOverAsAGuidedReminder() {
        let defaults = makeDefaults()
        defaults.set(true, forKey: PrayerReminderStore.legacyEnabledKey)
        defaults.set(21, forKey: PrayerReminderStore.legacyHourKey)
        defaults.set(30, forKey: PrayerReminderStore.legacyMinuteKey)

        let store = PrayerReminderStore(defaults: defaults)
        #expect(store.reminders.count == 1)
        let carried = store.reminders[0]
        #expect(carried.kind == .guided && carried.isEnabled)
        #expect(carried.hour == 21 && carried.minute == 30)
        #expect(carried.weekdays == Set(1...7))
        // Saved, so it isn't carried over a second time.
        #expect(defaults.data(forKey: PrayerReminderStore.storageKey) != nil)
    }

    @Test func noOldReminderMeansNoneToStart() {
        #expect(PrayerReminderStore(defaults: makeDefaults()).reminders.isEmpty)
    }

    @Test func remindersAreSavedSortedByTimeAndCappedAtFive() {
        let defaults = makeDefaults()
        let store = PrayerReminderStore(defaults: defaults)
        for hour in [21, 6, 12, 18, 9, 15] {
            store.save(reminder(hour: hour))
        }
        #expect(store.reminders.map(\.hour) == [6, 9, 12, 18, 21])
        #expect(!store.canAddMore)

        // Kept on this device, and read back the same.
        #expect(PrayerReminderStore(defaults: defaults).reminders == store.reminders)
    }

    @Test func editingAndDeletingKeepTheReminderID() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        var morning = reminder(hour: 7)
        store.save(morning)
        morning.kind = .prayer
        morning.minutes = 5
        store.save(morning)
        #expect(store.reminders.count == 1)
        #expect(store.reminder(withID: morning.id)?.kind == .prayer)

        store.setEnabled(false, for: morning.id)
        #expect(store.enabledCount == 0)
        store.delete(morning.id)
        #expect(store.reminders.isEmpty)
    }

    // MARK: Wording

    @Test func theSummaryNamesTheDaysWhatItStartsAndHowLong() {
        var weekday = reminder(weekdays: [2, 3, 4, 5, 6])
        weekday.minutes = 10
        #expect(weekday.summary == "Weekdays · Guided Prayer · 10 min")

        var evening = reminder()
        evening.kind = .prayer
        evening.minutes = 5
        evening.ringsAsAlarm = true
        #expect(evening.summary == "Every day · Prayer Timer · 5 min · Alarm")
    }

    @Test func namedMonthlyReminderHasANaturalSummary() {
        var monthly = reminder()
        monthly.name = "Lunch Prayer"
        monthly.frequency = .monthly
        monthly.monthlyOrdinal = 3
        monthly.monthlyWeekday = 6

        #expect(monthly.displayName == "Lunch Prayer")
        #expect(monthly.summary.hasPrefix("Every Third Friday"))
    }

    @Test func prayerFocusIsSavedWithItsReminder() {
        let defaults = makeDefaults()
        let store = PrayerReminderStore(defaults: defaults)
        var focused = reminder()
        focused.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["family", "work"])

        store.save(focused)

        #expect(PrayerReminderStore(defaults: defaults).reminder(withID: focused.id)?.prayerFocus == focused.prayerFocus)
    }

    @Test func topicAssignmentUsesTheReminderSpecificFocus() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        let morning = reminder()
        store.save(morning)

        store.assign(topicID: "family", to: [morning.id])

        #expect(store.assignedReminderIDs(for: "family") == [morning.id])
        #expect(store.reminder(withID: morning.id)?.prayerFocus?.topicIDs == ["family"])
    }

    @Test func theNotificationNeverNamesATopic() {
        var timer = reminder()
        timer.kind = .prayer
        timer.minutes = 15
        let content = PrayerReminderScheduler.content(for: timer)
        #expect(content.title == "Time to Pray")
        #expect(content.body == "Tap to start a 15-minute prayer timer.")
        #expect(content.categoryIdentifier == PrayerReminderScheduler.categoryIdentifier)
        #expect(content.userInfo[PrayerReminderScheduler.reminderIDKey] as? String == timer.id.uuidString)
    }

    // MARK: Sync

    private func edited(_ reminder: PrayerReminder, at date: Date) -> PrayerReminder {
        var reminder = reminder
        reminder.updatedAt = date
        return reminder
    }

    @Test func theNewestEditOfAReminderWins() {
        let original = edited(reminder(hour: 7), at: monday(hour: 6))
        var renamed = original
        renamed.name = "Morning"
        renamed.updatedAt = monday(hour: 8)

        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [original]),
            PrayerRemindersDocument(reminders: [renamed]),
            now: monday(hour: 9)
        )
        #expect(merged.reminders == [renamed])
        // The same whichever side merges.
        #expect(merged == PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [renamed]),
            PrayerRemindersDocument(reminders: [original]),
            now: monday(hour: 9)
        ))
    }

    @Test func remindersFromBothDevicesAreKept() {
        let morning = edited(reminder(hour: 7), at: monday(hour: 6))
        let evening = edited(reminder(hour: 21), at: monday(hour: 6))
        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [morning]),
            PrayerRemindersDocument(reminders: [evening]),
            now: monday(hour: 9)
        )
        #expect(merged.reminders.map(\.hour) == [7, 21])
    }

    @Test func aDeletionIsNotUndoneByADeviceThatStillHasTheReminder() {
        let morning = edited(reminder(hour: 7), at: monday(hour: 6))
        let deleting = PrayerRemindersDocument(deleted: [morning.id.uuidString: monday(hour: 8)])
        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [morning]), deleting, now: monday(hour: 9)
        )
        #expect(merged.reminders.isEmpty)
        #expect(merged.deleted[morning.id.uuidString] != nil)

        // Editing it after the deletion brings it back.
        let revived = edited(morning, at: monday(hour: 10))
        let after = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [revived]), merged, now: monday(hour: 11)
        )
        #expect(after.reminders.map(\.id) == [morning.id])
        #expect(after.deleted.isEmpty)
    }

    @Test func theSameReminderMadeOnTwoDevicesIsKeptOnce() {
        // As when two devices each carried over the old 7 AM daily reminder.
        let phone = reminder(hour: 7)
        let pad = reminder(hour: 7)
        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [phone]),
            PrayerRemindersDocument(reminders: [pad]),
            now: monday(hour: 9)
        )
        #expect(merged.reminders.count == 1)
        #expect(merged.reminders[0].id.uuidString == min(phone.id.uuidString, pad.id.uuidString))
    }

    @Test func oldDeletionsAreForgotten() {
        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(deleted: [UUID().uuidString: monday(hour: 6).addingTimeInterval(-200 * 86_400)]),
            PrayerRemindersDocument(),
            now: monday(hour: 6)
        )
        #expect(merged.deleted.isEmpty)
    }

    @Test func storeChangesAreStampedAndDeletionsRemembered() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        let morning = reminder(hour: 7)
        store.save(morning)
        #expect(store.reminders[0].updatedAt != nil)

        store.delete(morning.id)
        #expect(store.document.deleted[morning.id.uuidString] != nil)
    }

    @Test func mergingAnotherDevicesRemindersUpdatesTheStore() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        let evening = edited(reminder(hour: 21), at: .now)
        let merged = store.merge(remote: PrayerRemindersDocument(reminders: [evening]))
        #expect(store.reminders == [evening])
        #expect(merged.reminders == [evening])
    }
}
