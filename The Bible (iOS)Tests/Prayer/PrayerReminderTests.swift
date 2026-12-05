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

    /// A reminder as the app makes one now, praying through Up Next.
    private func reminder(hour: Int = 7, weekdays: Set<Int> = Set(1...7)) -> PrayerReminder {
        var reminder = PrayerReminder(prayerFocus: PrayThroughSelection())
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

    @Test func theContentSummarySaysWhatItPraysForAndHowLong() {
        let lists = ["family": "Family", "church": "Church"]
        let topics = ["mom": "Mom", "job": "New job", "trip": "Trip"]

        var upNext = reminder()
        upNext.prayerFocus = PrayThroughSelection()
        upNext.minutes = 10
        #expect(upNext.contentSummary(listNames: lists, topicTitles: topics) == "Up Next · 10 min")

        var byList = reminder()
        byList.prayerFocus = PrayThroughSelection(mode: .lists, listIDs: ["family", "church"])
        byList.addedTopicIDs = ["mom", "job"]
        #expect(byList.contentSummary(listNames: lists, topicTitles: topics) == "Family and Church + 2 topics")

        // A chosen topic is named; an answered one (missing from the lookup) is left out.
        var chosen = reminder()
        chosen.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["trip", "gone"])
        #expect(chosen.contentSummary(listNames: lists, topicTitles: topics) == "Trip")

        var evening = reminder()
        evening.kind = .prayer
        evening.minutes = 5
        evening.ringsAsAlarm = true
        evening.addedTopicIDs = ["mom"]
        #expect(evening.contentSummary(listNames: lists, topicTitles: topics) == "Just Timer · 5 min · Alarm")
    }

    @Test func namedMonthlyReminderHasANaturalSummary() {
        var monthly = reminder()
        monthly.name = "Lunch Prayer"
        monthly.frequency = .monthly
        monthly.monthlyOrdinal = 3
        monthly.monthlyWeekday = 6

        #expect(monthly.displayName == "Lunch Prayer")
        #expect(monthly.scheduleSummary.hasPrefix("Every Third Friday"))
    }

    @Test func prayerFocusIsSavedWithItsReminder() {
        let defaults = makeDefaults()
        let store = PrayerReminderStore(defaults: defaults)
        var focused = reminder()
        focused.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["family", "work"])

        store.save(focused)

        #expect(PrayerReminderStore(defaults: defaults).reminder(withID: focused.id)?.prayerFocus == focused.prayerFocus)
    }

    @Test func addingATopicFromItsPageKeepsWhatTheReminderPraysFor() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        var morning = reminder()
        morning.prayerFocus = PrayThroughSelection(mode: .lists, listIDs: ["church"])
        store.save(morning)

        store.assign(topicID: "mom", listID: "family", to: [morning.id])

        let saved = store.reminder(withID: morning.id)
        #expect(saved?.prayerFocus == PrayThroughSelection(mode: .lists, listIDs: ["church"]))
        #expect(saved?.addedTopicIDs == ["mom"])
        #expect(store.assignedReminderIDs(for: "mom") == [morning.id])

        // Turning it off again removes only the added topic.
        store.assign(topicID: "mom", listID: "family", to: [])
        #expect(store.reminder(withID: morning.id)?.addedTopicIDs == nil)
        #expect(store.reminder(withID: morning.id)?.prayerFocus?.mode == .lists)
        #expect(store.assignedReminderIDs(for: "mom").isEmpty)
    }

    @Test func aTopicJoinsTheChosenTopicsOfAReminderThatChoosesTopics() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        var morning = reminder()
        morning.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["trip"])
        store.save(morning)

        store.assign(topicID: "mom", listID: nil, to: [morning.id])

        #expect(store.reminder(withID: morning.id)?.prayerFocus?.topicIDs == ["trip", "mom"])
        #expect(store.reminder(withID: morning.id)?.addedTopicIDs == nil)
    }

    @Test func remindersThatCantChangeForATopicAreLeftAlone() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        var everything = reminder(hour: 6)
        everything.prayerFocus = PrayThroughSelection(mode: .all)
        var family = reminder(hour: 7)
        family.prayerFocus = PrayThroughSelection(mode: .lists, listIDs: ["family"])
        var timer = reminder(hour: 8)
        timer.kind = .prayer
        for item in [everything, family, timer] { store.save(item) }
        let before = store.reminders

        store.assign(topicID: "mom", listID: "family", to: [everything.id, family.id, timer.id])

        #expect(store.reminders == before)
        #expect(everything.includesEveryTopic(inList: "family"))
        #expect(family.includesEveryTopic(inList: "family"))
        #expect(!family.includesEveryTopic(inList: "church"))
        #expect(!timer.includesEveryTopic(inList: "family"))
    }

    @Test func remindersWithoutAFocusOfTheirOwnKeepTodaysChoice() {
        let saved = PrayThroughSelection(mode: .lists, listIDs: ["family"])
        var old = reminder()
        old.prayerFocus = nil
        old.updatedAt = monday(hour: 6)
        var timer = reminder(hour: 8)
        timer.kind = .prayer

        let owned = PrayerReminderStore.givingOwnFocus([old, timer], saved: saved, now: monday(hour: 9))

        #expect(owned?[0].prayerFocus == saved)
        // Stamped, so this copy wins when devices' copies merge.
        #expect(owned?[0].updatedAt == monday(hour: 9))
        #expect(owned?[1] == timer)
        // Just Timer in Prepare to Pray reads as Up Next, since a guided reminder prays.
        let fromTimer = PrayerReminderStore.givingOwnFocus([old], saved: PrayThroughSelection(mode: .timerOnly), now: monday(hour: 9))
        #expect(fromTimer?[0].prayerFocus?.mode == .suggested)
        #expect(PrayerReminderStore.givingOwnFocus(owned ?? [], saved: saved, now: monday(hour: 9)) == nil)
    }

    @Test func deletedTopicsAreForgottenByTheirReminders() {
        let store = PrayerReminderStore(defaults: makeDefaults())
        var chosen = reminder(hour: 6)
        chosen.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["mom", "trip"])
        var added = reminder(hour: 7)
        added.addedTopicIDs = ["mom"]
        let untouched = reminder(hour: 8)
        for item in [chosen, added, untouched] { store.save(item) }
        let untouchedBefore = store.reminder(withID: untouched.id)

        store.forget(topicIDs: ["mom"])

        #expect(store.reminder(withID: chosen.id)?.prayerFocus?.topicIDs == ["trip"])
        #expect(store.reminder(withID: added.id)?.addedTopicIDs == nil)
        #expect(store.reminder(withID: untouched.id) == untouchedBefore)
    }

    @Test func aChoiceWithNothingLeftIsNoticed() {
        var byTopics = reminder()
        byTopics.prayerFocus = PrayThroughSelection(mode: .topics, topicIDs: ["mom"])
        #expect(byTopics.choiceHasNothingLeft(listsWithActiveTopics: [], activeTopicIDs: ["job"]))
        #expect(!byTopics.choiceHasNothingLeft(listsWithActiveTopics: [], activeTopicIDs: ["mom"]))

        var byLists = reminder()
        byLists.prayerFocus = PrayThroughSelection(mode: .lists, listIDs: ["family"])
        #expect(byLists.choiceHasNothingLeft(listsWithActiveTopics: ["church"], activeTopicIDs: []))
        #expect(!byLists.choiceHasNothingLeft(listsWithActiveTopics: ["family"], activeTopicIDs: []))

        // Up Next, all topics, and timers always have something, or nothing to choose.
        #expect(!reminder().choiceHasNothingLeft(listsWithActiveTopics: [], activeTopicIDs: []))
        var timer = byTopics
        timer.kind = .prayer
        #expect(!timer.choiceHasNothingLeft(listsWithActiveTopics: [], activeTopicIDs: []))
    }

    @Test func aReminderSaysItsNameOnlyWhenChosen() {
        var morning = reminder()
        morning.name = "Morning Prayer"
        #expect(PrayerReminderScheduler.content(for: morning, showsName: false).title == "Time to Pray")
        #expect(PrayerReminderScheduler.content(for: morning, showsName: true).title == "Morning Prayer")
    }

    @Test func theNextTimeIsNamed() {
        var weekdays = reminder(hour: 7, weekdays: [2, 3, 4, 5, 6])
        weekdays.frequency = .weekdays
        // Monday at 9 AM: today's has passed, so tomorrow's is next.
        #expect(PrayerTopicSchedule.nextReminderText(for: weekdays, now: monday(hour: 9), calendar: calendar)?
            .hasPrefix("Next: tomorrow at") == true)

        var off = weekdays
        off.isEnabled = false
        #expect(PrayerTopicSchedule.nextReminderText(for: off, now: monday(hour: 9), calendar: calendar) == nil)
    }

    @Test func theNotificationNeverNamesATopic() {
        var timer = reminder()
        timer.kind = .prayer
        timer.minutes = 15
        let content = PrayerReminderScheduler.content(for: timer, showsName: false)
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

    @Test func addedTopicsSyncAndOlderCopiesWithoutThemStillDecode() throws {
        let original = edited(reminder(hour: 7), at: monday(hour: 6))
        var added = original
        added.addedTopicIDs = ["mom"]
        added.updatedAt = monday(hour: 8)

        let merged = PrayerRemindersDocument.merged(
            PrayerRemindersDocument(reminders: [original]),
            PrayerRemindersDocument(reminders: [added]),
            now: monday(hour: 9)
        )
        #expect(merged.reminders == [added])

        // A copy written by a version without added topics.
        let encoded = try JSONEncoder().encode(original)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["addedTopicIDs"] = nil
        let older = try JSONDecoder().decode(PrayerReminder.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(older.addedTopicIDs == nil)
        #expect(older.id == original.id)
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
