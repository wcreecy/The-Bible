import SwiftData
import SwiftUI
import UIKit
import UserNotifications

/// Every prayer reminder, with a switch for each and a way to add more. Push it in a
/// navigation stack, or present it with `PrayerRemindersSheet`.
struct PrayerRemindersView: View {
    private var store: PrayerReminderStore { .shared }
    @Query private var lists: [PrayerList]
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil })
    private var activeTopics: [PrayerTopic]

    @Environment(\.scenePhase) private var scenePhase
    @State private var editing: EditorTarget?
    @State private var showsNotificationPermissionAlert = false
    /// Notifications were turned off for the app in Settings, so most reminders can't go off.
    @State private var notificationsDenied = false

    private struct EditorTarget: Identifiable {
        let reminder: PrayerReminder
        let isNew: Bool
        var id: UUID { reminder.id }
    }

    var body: some View {
        Form {
            if store.reminders.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("No prayer reminders yet")
                            .font(.headline)
                        Text("Create named schedules for the times you want to pray. Tapping one starts a guided prayer or a prayer timer straight away.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } else {
                if showsNotificationsOffBanner {
                    notificationsOffBanner
                }

                Section {
                    ForEach(store.reminders) { reminder in
                        row(reminder)
                    }
                    .disabled(!store.remindsOnThisDevice)
                } footer: {
                    Text("Each reminder can run at a different time on the same day. Reminders never show what you're praying for.")
                }

                Section {
                    Toggle("Remind on This Device", isOn: Binding(
                        get: { store.remindsOnThisDevice },
                        set: { store.remindsOnThisDevice = $0 }
                    ))
                    .accessibilityIdentifier("prayerRemindersOnThisDeviceToggle")
                } footer: {
                    Text(store.remindsOnThisDevice
                         ? "Your reminders sync with your other devices through iCloud. Turn this off to stop them going off here."
                         : "Reminders won't go off on this device. They still sync, and still go off on your other devices.")
                }
            }

            Section {
                Button("Add Reminder", systemImage: "plus") {
                    editing = EditorTarget(reminder: PrayerReminder(prayerFocus: PrayThroughSelection()), isNew: true)
                }
                .disabled(!store.canAddMore)
                .accessibilityIdentifier("prayerRemindersAddButton")
            } footer: {
                if !store.canAddMore {
                    Text("You can have up to \(PrayerReminderStore.maxCount) prayer reminders.")
                }
            }
        }
        .navigationTitle("Prayer Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { target in
            NavigationStack {
                PrayerReminderEditorView(reminder: target.reminder, isNew: target.isNew) { saved in
                    store.save(saved)
                    ensureNotificationAccess(for: saved)
                } onDelete: {
                    store.delete(target.reminder.id)
                }
            }
        }
        .notificationPermissionAlert(isPresented: $showsNotificationPermissionAlert)
        .task { await refreshNotificationStatus() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, where notifications may have been turned on.
            if phase == .active {
                Task { await refreshNotificationStatus() }
            }
        }
    }

    /// Shown while notifications are off and a reminder that's on needs them: one that
    /// doesn't ring as an alarm, or whose alarm isn't allowed and so falls back to one.
    private var showsNotificationsOffBanner: Bool {
        guard notificationsDenied, store.remindsOnThisDevice else { return false }
        let canRing = PrayerTimerAlarmScheduler.authorizationStatus() == .authorized
        return store.reminders.contains { $0.isEnabled && !($0.ringsAsAlarm && canRing) }
    }

    private var notificationsOffBanner: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("Notifications Are Off", systemImage: "bell.slash.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
                Text("Your reminders won’t go off on this device until you allow notifications for The Bible in Settings.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
            .padding(.vertical, 4)
        }
        .accessibilityIdentifier("prayerRemindersNotificationsOffBanner")
    }

    private func refreshNotificationStatus() async {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        notificationsDenied = status == .denied
    }

    private func row(_ reminder: PrayerReminder) -> some View {
        HStack(spacing: 12) {
            Button {
                editing = EditorTarget(reminder: reminder, isNew: false)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.displayName)
                        .font(.headline)
                        .foregroundStyle(reminder.isEnabled ? .primary : .secondary)
                    Text("\(timeText(reminder)) · \(reminder.scheduleSummary)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(reminder.contentSummary(listNames: listNames, topicTitles: topicTitles))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if reminder.choiceHasNothingLeft(listsWithActiveTopics: listsWithActiveTopics, activeTopicIDs: activeTopicIDs) {
                        Label(nothingLeftText(reminder), systemImage: "exclamationmark.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    } else if reminder.isEnabled, store.remindsOnThisDevice,
                              let next = PrayerTopicSchedule.nextReminderText(for: reminder) {
                        Text(next)
                            .font(.footnote)
                            .foregroundStyle(.tint)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this reminder")

            Toggle("On", isOn: Binding(
                get: { reminder.isEnabled },
                set: { isOn in
                    store.setEnabled(isOn, for: reminder.id)
                    if isOn { ensureNotificationAccess(for: reminder) }
                }
            ))
            .labelsHidden()
            .accessibilityLabel("\(timeText(reminder)) reminder")
        }
        .swipeActions {
            Button("Delete", systemImage: "trash", role: .destructive) {
                store.delete(reminder.id)
            }
        }
    }

    private func timeText(_ reminder: PrayerReminder) -> String {
        let date = Calendar.current.date(bySettingHour: reminder.hour, minute: reminder.minute, second: 0, of: .now) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    private var listNames: [String: String] {
        Dictionary(lists.map { ($0.identifier, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    private var topicTitles: [String: String] {
        Dictionary(activeTopics.map { ($0.identifier, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    private var activeTopicIDs: Set<String> { Set(activeTopics.map(\.identifier)) }

    private var listsWithActiveTopics: Set<String> { Set(activeTopics.compactMap { $0.list?.identifier }) }

    private func nothingLeftText(_ reminder: PrayerReminder) -> String {
        reminder.prayerFocus?.mode == .lists
            ? String(localized: "Its lists have nothing left to pray for, so it uses Up Next. Tap to choose again.")
            : String(localized: "Its topics are all answered, archived, or deleted, so it uses Up Next. Tap to choose again.")
    }

    /// Asks for notifications the first time a reminder is turned on. Alarms don't need them,
    /// but fall back to them, so they're asked for either way.
    private func ensureNotificationAccess(for reminder: PrayerReminder) {
        guard reminder.isEnabled else { return }
        Task {
            let allowed = await VOTDNotificationScheduler.requestAuthorizationIfNeeded()
            if allowed {
                await PrayerReminderScheduler.refresh()
            } else if !reminder.ringsAsAlarm {
                showsNotificationPermissionAlert = true
            }
        }
    }
}

/// `PrayerRemindersView` in a sheet of its own, with Done.
struct PrayerRemindersSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PrayerRemindersView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", role: .confirm) { dismiss() }
                    }
                }
        }
    }
}

/// Settings' row for prayer reminders: how many are on, opening the list.
struct PrayerRemindersLinkRow: View {
    private var store: PrayerReminderStore { .shared }

    var body: some View {
        NavigationLink {
            PrayerRemindersView()
        } label: {
            LabeledContent {
                Text(store.enabledCount == 0 ? String(localized: "Off") : String(localized: "\(store.enabledCount) On"))
            } label: {
                Label("Prayer Reminders", systemImage: "bell")
            }
        }
        .accessibilityIdentifier("prayerRemindersLink")
    }
}

/// Adds or edits one reminder: when it goes off, what it prays for, and its timer and alarm.
struct PrayerReminderEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil })
    private var activeTopics: [PrayerTopic]

    let isNew: Bool
    /// A topic not yet saved that this reminder is being made for, shown among its added
    /// topics. Its page adds it on save.
    let pendingTopicTitle: String?
    let onSave: (PrayerReminder) -> Void
    let onDelete: () -> Void

    @State private var draft: PrayerReminder
    @State private var showsAlarmPermissionAlert = false
    @State private var isConfirmingDelete = false

    init(
        reminder: PrayerReminder,
        isNew: Bool,
        pendingTopicTitle: String? = nil,
        onSave: @escaping (PrayerReminder) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.isNew = isNew
        self.pendingTopicTitle = pendingTopicTitle
        self.onSave = onSave
        self.onDelete = onDelete
        var reminder = reminder
        // A reminder from before each had its own focus shows, and keeps, today's choice.
        if reminder.prayerFocus == nil {
            reminder.prayerFocus = PrayerSessionLauncher.guidedSelection()
        }
        _draft = State(initialValue: reminder)
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: draft.hour, minute: draft.minute, second: 0, of: .now) ?? .now },
            set: { newValue in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                draft.hour = components.hour ?? draft.hour
                draft.minute = components.minute ?? draft.minute
            }
        )
    }

    /// A guided reminder may pray without a timer; a timer-only reminder always has one.
    private var usesTimer: Binding<Bool> {
        Binding(
            get: { draft.minutes != nil },
            set: { draft.minutes = $0 ? (draft.minutes ?? PrayerReminder.defaultMinutes) : nil }
        )
    }

    private var minutesBinding: Binding<Int> {
        Binding(
            get: { draft.timerMinutes },
            set: { draft.minutes = $0 }
        )
    }

    private var nameBinding: Binding<String> {
        Binding(
            get: { draft.name ?? "" },
            set: { draft.name = $0 }
        )
    }

    private var frequencyBinding: Binding<PrayerReminder.Frequency> {
        Binding(
            get: { draft.resolvedFrequency },
            set: { draft.frequency = $0 }
        )
    }

    /// What to pray for, with "Just Timer" standing for a timer-only reminder. The focus
    /// itself never holds Just Timer, so choosing something else again keeps its lists and
    /// topics, and older versions still read it.
    private var prayForBinding: Binding<PrayThroughSelection> {
        Binding(
            get: {
                var selection = draft.prayerFocus ?? PrayThroughSelection()
                if draft.kind == .prayer { selection.mode = .timerOnly }
                return selection
            },
            set: { newValue in
                if newValue.mode == .timerOnly {
                    draft.kind = .prayer
                    draft.minutes = draft.minutes ?? PrayerReminder.defaultMinutes
                } else {
                    draft.kind = .guided
                    draft.prayerFocus = newValue
                }
            }
        )
    }

    /// Topics added from their own pages that are still on the prayer list, beside those
    /// already chosen above.
    private var addedTopics: [PrayerTopic] {
        let ids = Set(draft.addedTopicIDs ?? [])
        let chosen = draft.prayerFocus?.mode == .topics ? Set(draft.prayerFocus?.topicIDs ?? []) : []
        return activeTopics
            .filter { ids.contains($0.identifier) && !chosen.contains($0.identifier) }
            .sorted(by: PrayerTopic.listOrder)
    }

    private var showsAddedTopics: Bool {
        !addedTopics.isEmpty || pendingTopicTitle != nil
    }

    /// "Every Fifth Sunday. In months without one, this reminder doesn't go off."
    private var monthlyFooter: String {
        let rule = MonthlyWeekday(ordinal: draft.monthlyOrdinal ?? 3, weekday: draft.monthlyWeekday ?? 6)
        guard rule.skipsSomeMonths else { return "\(rule.summary())." }
        return String(localized: "\(rule.summary()). In months without one, this reminder doesn’t go off.")
    }

    var body: some View {
        Form {
            whenSection

            Section {
                PrayThroughPicker(selection: prayForBinding.animation(), allowsTimerOnly: true)
            } footer: {
                Text(draft.kind == .guided
                     ? "Tapping the reminder opens the prayer screen with these. If there’s nothing to pray for that day, you can pray without a list."
                     : "Tapping the reminder starts a prayer timer straight away.")
            }

            if showsAddedTopics {
                addedTopicsSection
            }

            Section {
                if draft.kind == .guided {
                    Toggle("Use a Timer", isOn: usesTimer.animation())
                }
                if draft.kind == .prayer || draft.minutes != nil {
                    Picker("Length", selection: minutesBinding) {
                        ForEach(1...120, id: \.self) { minutes in
                            Text("\(minutes) min").tag(minutes)
                        }
                    }
                    .pickerStyle(.menu)
                }
                if #available(iOS 26.1, *) {
                    Toggle(isOn: alarmBinding) {
                        Label("Ring as an Alarm", systemImage: "alarm")
                    }
                    .accessibilityIdentifier("prayerReminderAlarmToggle")
                }
            } header: {
                Text("Timer and Alarm")
            } footer: {
                if #available(iOS 26.1, *) {
                    Text("Ring as an Alarm rings like an alarm clock, even in silent mode or a Focus, with a Pray button that starts it. Off, it’s a notification.")
                }
            }

            if !isNew {
                Section {
                    Button("Delete Reminder", role: .destructive) {
                        isConfirmingDelete = true
                    }
                    // Attached here so it appears beside the button, not under Save.
                    .confirmationDialog("Delete this reminder?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                        Button("Delete Reminder", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
        }
        .navigationTitle(isNew ? "New Reminder" : "Edit Reminder")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", role: .confirm) {
                    // Editing a reminder that was off turns it on, like adding one.
                    var saved = draft
                    saved.isEnabled = true
                    onSave(saved)
                    dismiss()
                }
                .disabled(draft.resolvedFrequency == .weekly && draft.weekdays.isEmpty)
                .accessibilityIdentifier("prayerReminderSaveButton")
            }
        }
        .alert("Alarms Are Off", isPresented: $showsAlarmPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow alarms for this app in Settings to have prayer reminders ring.")
        }
    }

    /// Name, time, and how often it repeats.
    private var whenSection: some View {
        Section {
            TextField("Name", text: nameBinding, prompt: Text(draft.suggestedName))
            DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)

            Picker("Repeats", selection: frequencyBinding) {
                ForEach(PrayerReminder.Frequency.allCases) { frequency in
                    Text(frequency.title).tag(frequency)
                }
            }

            if draft.resolvedFrequency == .weekly {
                PrayerWeekdayPicker(
                    weekdays: $draft.weekdays,
                    title: "On these days",
                    noDaysHint: "Choose at least one day.",
                    daysHint: nil
                )
            }

            if draft.resolvedFrequency == .monthly {
                Picker("Which", selection: Binding(
                    get: { draft.monthlyOrdinal ?? 3 },
                    set: { draft.monthlyOrdinal = $0 }
                )) {
                    ForEach(MonthlyWeekday.ordinals, id: \.self) { ordinal in
                        Text(MonthlyWeekday.ordinalName(ordinal)).tag(ordinal)
                    }
                }
                Picker("Day", selection: Binding(
                    get: { draft.monthlyWeekday ?? 6 },
                    set: { draft.monthlyWeekday = $0 }
                )) {
                    ForEach(1...7, id: \.self) { weekday in
                        Text(Calendar.current.weekdaySymbols[weekday - 1]).tag(weekday)
                    }
                }
            }
        } header: {
            Text("When")
        } footer: {
            Text(draft.resolvedFrequency == .monthly
                 ? monthlyFooter
                 : "Give it a name so schedules such as Morning Prayer and Lunch Prayer are easy to recognize.")
        }
    }

    /// Topics chosen for this reminder on their own pages, which come up along with what's
    /// chosen above.
    private var addedTopicsSection: some View {
        Section {
            if let pendingTopicTitle {
                Label(pendingTopicTitle, systemImage: "plus.circle")
            }
            ForEach(addedTopics) { topic in
                Label(topic.title, systemImage: "plus.circle")
                    .swipeActions {
                        Button("Remove", systemImage: "minus.circle", role: .destructive) {
                            draft.addedTopicIDs?.removeAll { $0 == topic.identifier }
                        }
                    }
            }
        } header: {
            Text("Also Prays For")
        } footer: {
            Text(draft.kind == .guided
                 ? "Added from each topic’s When to Pray. These come up every time, along with what’s chosen above."
                 : "Added from each topic’s When to Pray. They’re left out while this reminder starts just a timer.")
        }
        .foregroundStyle(draft.kind == .guided ? .primary : .secondary)
    }

    /// Turning the alarm on asks for AlarmKit access first, and stays off without it.
    private var alarmBinding: Binding<Bool> {
        Binding(
            get: { draft.ringsAsAlarm },
            set: { isOn in
                guard isOn else {
                    draft.ringsAsAlarm = false
                    return
                }
                Task {
                    let status = await PrayerTimerAlarmScheduler.requestAuthorization()
                    if status == .authorized {
                        draft.ringsAsAlarm = true
                    } else {
                        showsAlarmPermissionAlert = true
                    }
                }
            }
        )
    }
}

private extension View {
    func notificationPermissionAlert(isPresented: Binding<Bool>) -> some View {
        alert("Notifications Are Off", isPresented: isPresented) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for this app in Settings to get prayer reminders.")
        }
    }
}
