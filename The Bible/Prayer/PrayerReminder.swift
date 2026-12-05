import AppIntents
import Observation
import SwiftData
import SwiftUI
import UserNotifications

#if canImport(AlarmKit)
import AlarmKit
#endif

// Prayer reminders: when to be reminded, what tapping the reminder starts (a guided prayer
// or a plain prayer timer), and whether it rings as an alarm. Reminders never name a
// prayer topic, since they show on the lock screen.

/// One prayer reminder.
nonisolated struct PrayerReminder: Codable, Identifiable, Equatable, Sendable {
    enum Frequency: String, Codable, CaseIterable, Identifiable, Sendable {
        case daily
        case weekdays
        case weekly
        case monthly

        var id: String { rawValue }

        var title: String {
            switch self {
            case .daily: String(localized: "Every day")
            case .weekdays: String(localized: "Weekdays")
            case .weekly: String(localized: "Selected days")
            case .monthly: String(localized: "Monthly")
            }
        }
    }

    /// What tapping the reminder starts. The editor shows this as the "Just Timer" choice
    /// among what to pray for, rather than as a separate setting.
    enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        /// The prayer screen, praying through `prayerFocus` and `addedTopicIDs`.
        case guided
        /// A plain prayer timer.
        case prayer

        var id: String { rawValue }
    }

    static let defaultMinutes = 10

    var id = UUID()
    var isEnabled = true
    var hour = 7
    var minute = 0
    /// A person-facing name, such as "Morning Prayer". Nil preserves reminders saved before names.
    var name: String?
    /// Nil preserves the previous selected-weekdays behavior for existing reminders.
    var frequency: Frequency?
    /// `1...4` is the numbered weekday; `5` means the last weekday of the month.
    var monthlyOrdinal: Int?
    /// `Calendar` weekday number for a monthly reminder, 1 is Sunday.
    var monthlyWeekday: Int?
    /// What a guided reminder prays through. Never `.timerOnly`; `kind` says that. Nil only
    /// for reminders from before each had its own (they used the last Prepare to Pray choice),
    /// which are given that choice once (`PrayerReminderStore.givingOwnFocus`).
    var prayerFocus: PrayThroughSelection?
    /// Topics added from their own When to Pray page, prayed for along with `prayerFocus`, so
    /// adding one never changes what else the reminder prays for. In `.topics` mode they go
    /// in the focus's own topics instead.
    var addedTopicIDs: [String]?
    /// `Calendar` weekday numbers, 1 is Sunday.
    var weekdays: Set<Int> = Set(1...7)
    var kind: Kind = .guided
    /// The timer's length. A guided reminder without one prays without a timer; a prayer
    /// timer reminder always has one.
    var minutes: Int?
    /// Rings through silent mode and Focus with AlarmKit, instead of a notification.
    var ringsAsAlarm = false
    /// When this reminder was last changed on any device, so the newest edit wins when
    /// devices' copies merge. Nil for reminders saved before reminders synced.
    var updatedAt: Date?

    /// The timer's length, for starting a prayer timer.
    var timerMinutes: Int { minutes ?? Self.defaultMinutes }

    var resolvedFrequency: Frequency { frequency ?? .weekly }

    var displayName: String {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? suggestedName : trimmed
    }

    var suggestedName: String {
        switch hour {
        case 5..<12: String(localized: "Morning Prayer")
        case 12..<17: String(localized: "Afternoon Prayer")
        case 17..<22: String(localized: "Evening Prayer")
        default: String(localized: "Prayer Reminder")
        }
    }

    /// "Family and Church + 2 topics · 10 min · Alarm": what the reminder prays for, then its
    /// timer and alarm, under its schedule in the list. Shown only in the app, never in the
    /// notification. Chosen lists and topics missing from the lookups (deleted, answered, or
    /// archived) are left out.
    func contentSummary(listNames: [String: String], topicTitles: [String: String]) -> String {
        var parts: [String] = []
        if kind == .prayer {
            parts.append(String(localized: "Just Timer"))
        } else {
            let focus = prayerFocus ?? PrayThroughSelection()
            let chosenTopics = focus.mode == .topics ? focus.topicIDs.filter { topicTitles[$0] != nil } : []
            let added = (addedTopicIDs ?? []).filter { topicTitles[$0] != nil && !chosenTopics.contains($0) }
            var what: String
            switch focus.mode {
            case .all:
                what = String(localized: "All Topics")
            case .lists:
                let names = focus.listIDs.compactMap { listNames[$0] }
                what = names.isEmpty ? String(localized: "Up Next") : names.formatted(.list(type: .and))
            case .topics where !chosenTopics.isEmpty:
                what = chosenTopics.count == 1
                    ? (topicTitles[chosenTopics[0]] ?? "")
                    : String(localized: "\(chosenTopics.count) topics")
            case .topics, .suggested, .timerOnly:
                what = String(localized: "Up Next")
            }
            if !added.isEmpty {
                what += added.count == 1 ? String(localized: " + 1 topic") : String(localized: " + \(added.count) topics")
            }
            parts.append(what)
        }
        if kind == .prayer || minutes != nil {
            parts.append(String(localized: "\(timerMinutes) min"))
        }
        if ringsAsAlarm {
            parts.append(String(localized: "Alarm"))
        }
        return parts.joined(separator: " · ")
    }

    /// Whether every active topic in `listID` comes up whenever this reminder goes off,
    /// because it prays through all topics or through that list.
    func includesEveryTopic(inList listID: String?) -> Bool {
        guard kind == .guided, let focus = prayerFocus else { return false }
        switch focus.mode {
        case .all: return true
        case .lists: return listID.map(focus.listIDs.contains) ?? false
        case .suggested, .topics, .timerOnly: return false
        }
    }

    /// Whether a reminder that prays through chosen lists or topics has none of them left to
    /// pray for (all answered, archived, or deleted), so it prays through Up Next instead.
    /// `listsWithActiveTopics` and `activeTopicIDs` describe the prayer list now.
    func choiceHasNothingLeft(listsWithActiveTopics: Set<String>, activeTopicIDs: Set<String>) -> Bool {
        guard kind == .guided, let focus = prayerFocus else { return false }
        switch focus.mode {
        case .lists: return listsWithActiveTopics.isDisjoint(with: focus.listIDs)
        case .topics: return activeTopicIDs.isDisjoint(with: focus.topicIDs)
        case .suggested, .all, .timerOnly: return false
        }
    }

    /// Whether this topic was chosen for this reminder by itself, from either side.
    func hasChosen(topicID: String) -> Bool {
        guard kind == .guided else { return false }
        let inFocus = prayerFocus?.mode == .topics && prayerFocus?.topicIDs.contains(topicID) == true
        return inFocus || addedTopicIDs?.contains(topicID) == true
    }

    var scheduleSummary: String {
        switch resolvedFrequency {
        case .daily: String(localized: "Every day")
        case .weekdays: String(localized: "Weekdays")
        case .weekly: Self.daysSummary(weekdays)
        case .monthly: Self.monthlySummary(ordinal: monthlyOrdinal ?? 3, weekday: monthlyWeekday ?? 6)
        }
    }

    static func monthlySummary(ordinal: Int, weekday: Int, calendar: Calendar = .current) -> String {
        MonthlyWeekday(ordinal: ordinal, weekday: weekday).summary(calendar: calendar)
    }

    /// "Every day", "Weekdays", "Weekends", or the chosen days.
    static func daysSummary(_ weekdays: Set<Int>, calendar: Calendar = .current) -> String {
        switch weekdays {
        case Set(1...7): String(localized: "Every day")
        case [2, 3, 4, 5, 6]: String(localized: "Weekdays")
        case [1, 7]: String(localized: "Weekends")
        default: PrayerWeekdayPicker.summary(of: Array(weekdays), calendar: calendar) ?? String(localized: "No days")
        }
    }

    func fireDate(on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }
}

// MARK: - Store

/// Every prayer reminder and every deletion, as synced between devices through iCloud.
nonisolated struct PrayerRemindersDocument: Codable, Equatable, Sendable {
    var reminders: [PrayerReminder] = []
    /// Deleted reminders' IDs (`UUID.uuidString`) and when they were deleted, so a device that
    /// still has one doesn't bring it back.
    var deleted: [String: Date] = [:]

    /// How long a deletion is remembered.
    static let deletionLifetime: TimeInterval = 180 * 24 * 60 * 60

    /// Both copies combined, the same whichever device merges them:
    /// - For each reminder, the most recent edit wins.
    /// - A deletion wins over edits made before it; an edit after it brings the reminder back.
    /// - The same reminder made separately on two devices (identical apart from its ID) is
    ///   kept once.
    static func merged(_ lhs: Self, _ rhs: Self, now: Date = .now) -> Self {
        var deleted = lhs.deleted.merging(rhs.deleted, uniquingKeysWith: max)

        var byID: [UUID: PrayerReminder] = [:]
        for reminder in lhs.reminders + rhs.reminders {
            byID[reminder.id] = byID[reminder.id].map { newer($0, reminder) } ?? reminder
        }

        var kept: [PrayerReminder] = []
        for reminder in byID.values {
            let key = reminder.id.uuidString
            if let deletedAt = deleted[key] {
                guard (reminder.updatedAt ?? .distantPast) > deletedAt else { continue }
                deleted[key] = nil
            }
            kept.append(reminder)
        }

        // Keep the lowest ID of identical reminders, and delete the rest as of their last edit.
        var byContent: [String: PrayerReminder] = [:]
        for reminder in kept {
            let content = reminder.contentKey
            guard let other = byContent[content] else {
                byContent[content] = reminder
                continue
            }
            let (keep, drop) = other.id.uuidString < reminder.id.uuidString ? (other, reminder) : (reminder, other)
            byContent[content] = keep
            deleted[drop.id.uuidString] = drop.updatedAt ?? .distantPast
        }

        let cutoff = now.addingTimeInterval(-deletionLifetime)
        deleted = deleted.filter { $0.value > cutoff }

        let reminders = byContent.values.sorted {
            ($0.hour, $0.minute, $0.id.uuidString) < ($1.hour, $1.minute, $1.id.uuidString)
        }
        return Self(reminders: reminders, deleted: deleted)
    }

    /// The more recently edited copy of one reminder. Equal times fall back to comparing the
    /// contents, so every device picks the same one.
    private static func newer(_ lhs: PrayerReminder, _ rhs: PrayerReminder) -> PrayerReminder {
        let left = lhs.updatedAt ?? .distantPast
        let right = rhs.updatedAt ?? .distantPast
        if left != right { return left > right ? lhs : rhs }
        return lhs.contentKey >= rhs.contentKey ? lhs : rhs
    }
}

private extension PrayerReminder {
    /// Everything about the reminder except its ID and edit time, in a stable order.
    nonisolated var contentKey: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let focus = prayerFocus.flatMap { try? encoder.encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? ""
        let parts: [String] = [
            "\(hour):\(minute)",
            name ?? "",
            frequency?.rawValue ?? "",
            monthlyOrdinal.map(String.init) ?? "",
            monthlyWeekday.map(String.init) ?? "",
            focus,
            addedTopicIDs?.joined(separator: ",") ?? "",
            weekdays.sorted().map(String.init).joined(separator: ","),
            kind.rawValue,
            minutes.map(String.init) ?? "",
            ringsAsAlarm ? "alarm" : "",
            isEnabled ? "on" : "off"
        ]
        return parts.joined(separator: "|")
    }
}

/// The person's prayer reminders. They sync through iCloud (`syncKey`), so every device
/// has the same reminders; "Remind on This Device" turns a device's reminders off without
/// changing them anywhere else.
@MainActor
@Observable
final class PrayerReminderStore {
    static let shared = PrayerReminderStore()
    static let maxCount = 5

    static let storageKey = "prayerRemindersV1"
    /// The iCloud key-value copy, a `PrayerRemindersDocument`.
    static let syncKey = "prayerRemindersSyncV1"
    /// Deletions not yet forgotten, so they reach other devices.
    static let deletionsKey = "prayerReminderDeletionsV1"
    /// This device only: whether reminders go off here.
    static let remindsOnThisDeviceKey = "prayerRemindersOnThisDevice"
    // The single daily reminder from earlier versions, carried over on first launch.
    static let legacyEnabledKey = "prayerReminderEnabled"
    static let legacyHourKey = "prayerReminderHour"
    static let legacyMinuteKey = "prayerReminderMinute"

    private(set) var reminders: [PrayerReminder] = []
    private(set) var deleted: [String: Date] = [:]
    private let defaults: UserDefaults
    /// Only the app's own store syncs; tests use stores of their own.
    private let syncsWithICloud: Bool

    /// Whether reminders go off on this device. Reminders themselves are the same everywhere.
    var remindsOnThisDevice: Bool {
        didSet {
            defaults.set(remindsOnThisDevice, forKey: Self.remindsOnThisDeviceKey)
            Task { await PrayerReminderScheduler.refresh() }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        syncsWithICloud = defaults === UserDefaults.standard
        remindsOnThisDevice = defaults.object(forKey: Self.remindsOnThisDeviceKey) as? Bool ?? true
        if let data = defaults.data(forKey: Self.deletionsKey),
           let saved = try? JSONDecoder().decode([String: Date].self, from: data) {
            deleted = saved
        }
        if let data = defaults.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode([PrayerReminder].self, from: data) {
            reminders = saved
        } else {
            reminders = Self.migratedLegacyReminders(from: defaults)
            persist()
        }
        // Not pushed here: the next merge finds this copy newer and publishes it.
        if let owned = Self.givingOwnFocus(reminders, saved: Self.savedPrayThrough(in: defaults), now: .now) {
            reminders = owned
            persist()
        }
    }

    /// Guided reminders from before each had its own prayer focus prayed through the last
    /// Prepare to Pray choice, which changed whenever another was made there. Each keeps
    /// today's choice as its own from now on. Nil when none needed one.
    static func givingOwnFocus(
        _ reminders: [PrayerReminder],
        saved: PrayThroughSelection,
        now: Date
    ) -> [PrayerReminder]? {
        guard reminders.contains(where: { $0.kind == .guided && $0.prayerFocus == nil }) else { return nil }
        var focus = saved
        if focus.mode == .timerOnly { focus.mode = .suggested }
        return reminders.map { reminder in
            guard reminder.kind == .guided, reminder.prayerFocus == nil else { return reminder }
            var owned = reminder
            owned.prayerFocus = focus
            owned.updatedAt = now
            return owned
        }
    }

    /// The Prepare to Pray choice saved in `defaults`, as `PrayThroughSelection.saved` reads it.
    private static func savedPrayThrough(in defaults: UserDefaults) -> PrayThroughSelection {
        defaults.data(forKey: AppStorageKey.prayThroughSelection)
            .flatMap { try? JSONDecoder().decode(PrayThroughSelection.self, from: $0) }
            ?? PrayThroughSelection()
    }

    /// What this device publishes to iCloud.
    var document: PrayerRemindersDocument {
        PrayerRemindersDocument(reminders: reminders, deleted: deleted)
    }

    /// Combines another device's reminders with these and reschedules if anything changed.
    /// Returns the combined copy, for the caller to publish when it differs from `remote`.
    @discardableResult
    func merge(remote: PrayerRemindersDocument, now: Date = .now) -> PrayerRemindersDocument {
        let merged = PrayerRemindersDocument.merged(document, remote, now: now)
        if merged.reminders != reminders || merged.deleted != deleted {
            reminders = merged.reminders
            deleted = merged.deleted
            persist()
            Task {
                await PrayerReminderScheduler.refresh()
                await VOTDNotificationScheduler.applySavedSettings()
            }
        }
        return merged
    }

    /// Anyone with the old daily reminder on keeps it, as a guided reminder at the same time.
    static func migratedLegacyReminders(from defaults: UserDefaults) -> [PrayerReminder] {
        guard defaults.bool(forKey: legacyEnabledKey) else { return [] }
        var reminder = PrayerReminder(prayerFocus: savedPrayThrough(in: defaults))
        reminder.hour = defaults.object(forKey: legacyHourKey) as? Int ?? 7
        reminder.minute = defaults.object(forKey: legacyMinuteKey) as? Int ?? 0
        return [reminder]
    }

    var canAddMore: Bool { reminders.count < Self.maxCount }
    var enabledCount: Int { reminders.filter(\.isEnabled).count }

    func reminder(withID id: UUID) -> PrayerReminder? {
        reminders.first { $0.id == id }
    }

    /// Adds `reminder`, or replaces the one with its ID.
    func save(_ reminder: PrayerReminder) {
        var reminder = reminder
        reminder.updatedAt = .now
        if let index = reminders.firstIndex(where: { $0.id == reminder.id }) {
            reminders[index] = reminder
        } else {
            guard canAddMore else { return }
            reminders.append(reminder)
        }
        reminders.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        changed()
    }

    func delete(_ id: UUID) {
        reminders.removeAll { $0.id == id }
        deleted[id.uuidString] = .now
        changed()
    }

    func setEnabled(_ isEnabled: Bool, for id: UUID) {
        guard let index = reminders.firstIndex(where: { $0.id == id }) else { return }
        reminders[index].isEnabled = isEnabled
        reminders[index].updatedAt = .now
        changed()
    }

    /// Saves which reminders a topic was chosen for on its own page. Adding a topic never
    /// changes what else a reminder prays for: it joins the chosen topics of a reminder that
    /// prays through chosen topics, and is added alongside any other. Reminders that already
    /// include its whole list (`includesEveryTopic`) and timer-only reminders are left alone.
    func assign(topicID: String, listID: String?, to reminderIDs: Set<UUID>) {
        var changedReminder = false
        for index in reminders.indices {
            var reminder = reminders[index]
            guard reminder.kind == .guided, !reminder.includesEveryTopic(inList: listID) else { continue }
            let wanted = reminderIDs.contains(reminder.id)
            guard wanted != reminder.hasChosen(topicID: topicID) else { continue }

            if wanted {
                if reminder.prayerFocus?.mode == .topics {
                    reminder.prayerFocus?.topicIDs.append(topicID)
                } else {
                    reminder.addedTopicIDs = (reminder.addedTopicIDs ?? []) + [topicID]
                }
            } else {
                reminder.prayerFocus?.topicIDs.removeAll { $0 == topicID }
                reminder.addedTopicIDs?.removeAll { $0 == topicID }
                if reminder.addedTopicIDs?.isEmpty == true { reminder.addedTopicIDs = nil }
            }
            reminder.updatedAt = .now
            reminders[index] = reminder
            changedReminder = true
        }
        if changedReminder { changed() }
    }

    /// Removes deleted topics from every reminder that chose them, so their IDs don't sync
    /// forever. Called where a topic is deleted, not by comparing with the topics on this
    /// device, which may not have arrived from iCloud yet.
    func forget(topicIDs: Set<String>) {
        guard !topicIDs.isEmpty else { return }
        var changedReminder = false
        for index in reminders.indices {
            var reminder = reminders[index]
            reminder.prayerFocus?.topicIDs.removeAll(where: topicIDs.contains)
            reminder.addedTopicIDs?.removeAll(where: topicIDs.contains)
            if reminder.addedTopicIDs?.isEmpty == true { reminder.addedTopicIDs = nil }
            guard reminder != reminders[index] else { continue }
            reminder.updatedAt = .now
            reminders[index] = reminder
            changedReminder = true
        }
        if changedReminder { changed() }
    }

    /// The reminders a topic was chosen for by itself, which its page can turn off.
    func assignedReminderIDs(for topicID: String) -> Set<UUID> {
        Set(reminders.filter { $0.hasChosen(topicID: topicID) }.map(\.id))
    }

    private func changed() {
        persist()
        if syncsWithICloud {
            iCloudSyncCoordinator.shared.pushKey(Self.syncKey)
        }
        Task {
            await PrayerReminderScheduler.refresh()
            await VOTDNotificationScheduler.applySavedSettings()
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(reminders) {
            defaults.set(data, forKey: Self.storageKey)
        }
        if let data = try? JSONEncoder().encode(deleted) {
            defaults.set(data, forKey: Self.deletionsKey)
        }
    }
}

// MARK: - Planning

/// When a reminder goes off. Each chosen day repeats weekly, so every configured reminder
/// continues to fire even when another prayer reminder has already been completed that day.
nonisolated enum PrayerReminderPlanner {
    struct Plan: Equatable {
        /// Weekdays (1 is Sunday) that repeat every week at the reminder's time.
        var repeatingWeekdays: Set<Int> = []
        /// One-off times reserved for a future scheduling exception.
        var oneOffDates: [Date] = []

        var isEmpty: Bool { repeatingWeekdays.isEmpty && oneOffDates.isEmpty }
    }

    static func plan(
        for reminder: PrayerReminder,
        now: Date,
        calendar: Calendar
    ) -> Plan {
        guard reminder.isEnabled else { return Plan() }
        switch reminder.resolvedFrequency {
        case .daily:
            return Plan(repeatingWeekdays: Set(1...7))
        case .weekdays:
            return Plan(repeatingWeekdays: Set(2...6))
        case .weekly:
            guard !reminder.weekdays.isEmpty else { return Plan() }
            return Plan(repeatingWeekdays: reminder.weekdays)
        case .monthly:
            return Plan(oneOffDates: monthlyDates(for: reminder, now: now, calendar: calendar))
        }
    }

    /// Five upcoming monthly reminders leave room for the app's other repeating notifications.
    /// A fifth weekday comes only in some months; those without one are skipped.
    private static func monthlyDates(for reminder: PrayerReminder, now: Date, calendar: Calendar) -> [Date] {
        let rule = MonthlyWeekday(ordinal: reminder.monthlyOrdinal ?? 3, weekday: reminder.monthlyWeekday ?? 6)
        // One extra day, in case today's has already passed.
        return rule.days(from: now, count: 6, calendar: calendar)
            .compactMap { reminder.fireDate(on: $0, calendar: calendar) }
            .filter { $0 > now }
            .prefix(5)
            .map { $0 }
    }
}

// MARK: - Scheduling

/// Schedules every reminder as notifications, or as AlarmKit alarms for those set to ring.
/// The app calls `refresh()` when reminders change and whenever it becomes active or moves
/// to the background, so new or edited reminders are reflected promptly.
@MainActor
enum PrayerReminderScheduler {
    /// `userInfo["destination"]` for reminders.
    static let destination = "prayerReminder"
    /// Earlier versions' reminder, which opened the Prayer List. One may still be delivered.
    static let legacyDestination = "prayerList"
    static let reminderIDKey = "reminderID"

    static let categoryIdentifier = "prayerReminder"
    static let startGuidedAction = "prayerReminder.startGuided"
    static let startTimerAction = "prayerReminder.startTimer"
    static let snoozeAction = "prayerReminder.snooze"
    static let snoozeMinutes = 15

    private static let identifierPrefix = "prayer-reminder-scheduled-"
    private static let snoozeIdentifierPrefix = "prayer-reminder-snooze-"
    private static let legacyIdentifier = "prayer-list-daily-reminder"
    private static let alarmIDsKey = "prayerReminderAlarmIDs"

    /// The long-press buttons. Call once at launch.
    static func registerCategories() async {
        let startGuided = UNNotificationAction(
            identifier: startGuidedAction,
            title: String(localized: "Start Guided Prayer"),
            options: [.foreground],
            icon: UNNotificationActionIcon(systemImageName: "list.bullet.rectangle")
        )
        let startTimer = UNNotificationAction(
            identifier: startTimerAction,
            title: String(localized: "Start a Prayer Timer"),
            options: [.foreground],
            icon: UNNotificationActionIcon(systemImageName: "timer")
        )
        let snooze = UNNotificationAction(
            identifier: snoozeAction,
            title: String(localized: "Remind Me in \(snoozeMinutes) Minutes"),
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "clock.arrow.circlepath")
        )
        let category = UNNotificationCategory(
            identifier: categoryIdentifier,
            actions: [startGuided, startTimer, snooze],
            intentIdentifiers: []
        )
        // Keeps any other feature's categories.
        let center = UNUserNotificationCenter.current()
        let others = await center.notificationCategories().filter { $0.identifier != categoryIdentifier }
        center.setNotificationCategories(others.union([category]))
    }

    static func refresh(now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [legacyIdentifier])
        let pending = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        cancelAlarms()

        // Turned off on this device: the reminders stay, synced, for the others.
        guard PrayerReminderStore.shared.remindsOnThisDevice else { return }
        let reminders = PrayerReminderStore.shared.reminders.filter(\.isEnabled)
        guard !reminders.isEmpty else { return }

        let calendar = Calendar.autoupdatingCurrent
        let canNotify = await isNotificationAuthorized()
        let canRing = PrayerTimerAlarmScheduler.authorizationStatus() == .authorized

        for reminder in reminders {
            let plan = PrayerReminderPlanner.plan(for: reminder, now: now, calendar: calendar)
            guard !plan.isEmpty else { continue }
            // An alarm that can't be scheduled still reminds, as a notification.
            if reminder.ringsAsAlarm && canRing, await scheduleAlarms(for: reminder, plan: plan) {
                continue
            }
            guard canNotify else { continue }
            await scheduleNotifications(for: reminder, plan: plan, calendar: calendar)
        }
    }

    /// "Remind Me in 15 Minutes": the same reminder again shortly.
    static func snooze(reminderID: UUID, now: Date = .now) async {
        let reminder = PrayerReminderStore.shared.reminder(withID: reminderID) ?? PrayerReminder(id: reminderID)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(snoozeMinutes * 60), repeats: false)
        let request = UNNotificationRequest(
            identifier: snoozeIdentifierPrefix + reminderID.uuidString,
            content: content(for: reminder),
            trigger: trigger
        )
        try? await UNUserNotificationCenter.current().add(request)
    }

    /// What the reminder says. Never a topic: it shows on the lock screen. Its name, such as
    /// "Morning Prayer", only when the person has chosen to show names (`showsName`).
    static func content(
        for reminder: PrayerReminder,
        showsName: Bool = PrayerPrivacy.namesRemindersInNotifications
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = showsName ? reminder.displayName : String(localized: "Time to Pray")
        switch reminder.kind {
        case .guided:
            content.body = String(localized: "Tap to begin your guided prayer.")
        case .prayer:
            content.body = String(localized: "Tap to start a \(reminder.timerMinutes)-minute prayer timer.")
        }
        content.sound = .default
        content.badge = LocalNotificationBadge.count(for: reminder.hour, minute: reminder.minute)
        content.categoryIdentifier = categoryIdentifier
        content.userInfo = ["destination": destination, reminderIDKey: reminder.id.uuidString]
        return content
    }

    private static func isNotificationAuthorized() async -> Bool {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
    }

    private static func scheduleNotifications(for reminder: PrayerReminder, plan: PrayerReminderPlanner.Plan, calendar: Calendar) async {
        let center = UNUserNotificationCenter.current()
        let content = content(for: reminder)
        for weekday in plan.repeatingWeekdays.sorted() {
            var components = DateComponents()
            components.weekday = weekday
            components.hour = reminder.hour
            components.minute = reminder.minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let identifier = identifierPrefix + "\(reminder.id.uuidString)-weekday-\(weekday)"
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
        for (index, date) in plan.oneOffDates.enumerated() {
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = identifierPrefix + "\(reminder.id.uuidString)-once-\(index)"
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    // MARK: Alarms

    /// Schedules the reminder's alarms. False if AlarmKit couldn't, so a notification is used.
    private static func scheduleAlarms(for reminder: PrayerReminder, plan: PrayerReminderPlanner.Plan) async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) {
            var scheduled: [Alarm.ID] = []
            if !plan.repeatingWeekdays.isEmpty {
                let weekdays = plan.repeatingWeekdays.sorted().compactMap(localeWeekday)
                let schedule = Alarm.Schedule.relative(.init(
                    time: .init(hour: reminder.hour, minute: reminder.minute),
                    repeats: .weekly(weekdays)
                ))
                guard let id = await scheduleAlarm(schedule, for: reminder) else { return false }
                scheduled.append(id)
            }
            for date in plan.oneOffDates {
                guard let id = await scheduleAlarm(.fixed(date), for: reminder) else { return false }
                scheduled.append(id)
            }
            rememberAlarmIDs(scheduled)
            return true
        }
        #endif
        return false
    }

    #if canImport(AlarmKit)
    @available(iOS 26.1, *)
    private static func scheduleAlarm(_ schedule: Alarm.Schedule, for reminder: PrayerReminder) async -> Alarm.ID? {
        let title: LocalizedStringResource = PrayerPrivacy.namesRemindersInNotifications
            ? "\(reminder.displayName)"
            : "Time to Pray"
        let alert = AlarmPresentation.Alert(
            title: title,
            secondaryButton: AlarmButton(text: "Pray", textColor: .white, systemImageName: "hands.sparkles.fill"),
            secondaryButtonBehavior: .custom
        )
        let attributes = AlarmAttributes<PrayerReminderAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: PrayerReminderAlarmMetadata(),
            tintColor: .indigo
        )
        let configuration = AlarmManager.AlarmConfiguration.alarm(
            schedule: schedule,
            attributes: attributes,
            secondaryIntent: StartPrayerReminderIntent(reminderID: reminder.id.uuidString)
        )
        let id = UUID()
        do {
            _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
            return id
        } catch {
            return nil
        }
    }

    /// AlarmKit's weekday for a `Calendar` weekday number (1 is Sunday).
    private static func localeWeekday(_ weekday: Int) -> Locale.Weekday? {
        switch weekday {
        case 1: .sunday
        case 2: .monday
        case 3: .tuesday
        case 4: .wednesday
        case 5: .thursday
        case 6: .friday
        case 7: .saturday
        default: nil
        }
    }
    #endif

    private static func rememberAlarmIDs(_ ids: [UUID]) {
        let saved = UserDefaults.standard.stringArray(forKey: alarmIDsKey) ?? []
        UserDefaults.standard.set(saved + ids.map(\.uuidString), forKey: alarmIDsKey)
    }

    /// Cancels every reminder alarm, leaving the prayer timer's own alarm alone.
    private static func cancelAlarms() {
        let saved = UserDefaults.standard.stringArray(forKey: alarmIDsKey) ?? []
        UserDefaults.standard.removeObject(forKey: alarmIDsKey)
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            for id in saved.compactMap(UUID.init(uuidString:)) {
                try? AlarmManager.shared.cancel(id: id)
            }
        }
        #endif
    }
}

#if canImport(AlarmKit)
@available(iOS 26.1, *)
nonisolated struct PrayerReminderAlarmMetadata: AlarmMetadata {}
#endif

/// The "Pray" button on a reminder alarm: opens the app and starts the reminder.
struct StartPrayerReminderIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start Prayer"
    static let isDiscoverable = false

    @Parameter(title: "Reminder")
    var reminderID: String

    init() {}

    init(reminderID: String) {
        self.reminderID = reminderID
    }

    func perform() async throws -> some IntentResult {
        let id = UUID(uuidString: reminderID)
        await MainActor.run {
            if let id {
                AppRouter.shared.open(.prayerReminder(id: id, kind: nil))
            }
        }
        return .result()
    }
}

// MARK: - Starting

/// Starts what a reminder is for, straight away: the guided prayer or the timer.
@MainActor
enum PrayerReminderLauncher {
    /// - Parameter kind: A long-press button's choice; nil for the reminder's own.
    static func start(reminderID: UUID, kind: PrayerReminder.Kind?, context: ModelContext) {
        let sessions = PrayerSessionPresenter.shared
        let timer = PrayerTimerController.shared

        // Already praying: leave it be, and show where it is.
        guard sessions.activeSession == nil else { return }
        if timer.isRunning {
            if timer.kind == .prayer, sessions.resumableSession != nil {
                sessions.returnToSession()
            } else {
                PrayerTimerBannerState.shared.showsTimer = true
            }
            return
        }

        let reminder = PrayerReminderStore.shared.reminder(withID: reminderID) ?? PrayerReminder(id: reminderID)
        switch kind ?? reminder.kind {
        case .guided:
            let all = (try? context.fetch(FetchDescriptor<PrayerTopic>())) ?? []
            let topics = Self.topics(for: reminder, from: all)
            guard !topics.isEmpty else {
                // Nothing to pray through today: setup, with Pray Without a List offered.
                sessions.requestSetup(minutes: reminder.minutes)
                return
            }
            sessions.discardResumable()
            if let minutes = reminder.minutes {
                timer.start(minutes: minutes, kind: .prayer)
            }
            sessions.present(PrayerSessionPlan(topics: topics))
        case .prayer:
            sessions.discardResumable()
            timer.start(minutes: timerMinutes(for: reminder), kind: .prayer)
            PrayerTimerBannerState.shared.showsTimer = true
        }
    }

    /// What a guided reminder prays through: its focus, plus the topics added from their own
    /// pages that can be prayed for today, in the Prayer List's order.
    static func topics(for reminder: PrayerReminder, from all: [PrayerTopic], now: Date = .now) -> [PrayerTopic] {
        let selection = reminder.prayerFocus.map(PrayerSessionLauncher.guidedSelection(from:))
            ?? PrayerSessionLauncher.guidedSelection()
        let chosen = PrayerSessionBuilder.topics(for: selection, from: all, now: now)
        let chosenIDs = Set(chosen.map(\.identifier))
        let addedIDs = Set(reminder.addedTopicIDs ?? [])
        let added = all.filter {
            addedIDs.contains($0.identifier) && !chosenIDs.contains($0.identifier) && $0.isActive && !$0.isSkipped(at: now)
        }
        return added.isEmpty ? chosen : PrayerSessionBuilder.inListOrder(chosen + added)
    }

    /// A guided reminder started as a timer from its long-press button has no length of its
    /// own, so it uses the last one.
    private static func timerMinutes(for reminder: PrayerReminder) -> Int {
        if let minutes = reminder.minutes { return minutes }
        let last = UserDefaults.standard.integer(forKey: PrayerTimerController.lastMinutesKey)
        return (1...120).contains(last) ? last : PrayerReminder.defaultMinutes
    }
}
