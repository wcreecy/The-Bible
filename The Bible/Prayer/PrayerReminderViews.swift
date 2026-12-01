import SwiftUI
import UIKit

/// Every prayer reminder, with a switch for each and a way to add more. Push it in a
/// navigation stack, or present it with `PrayerRemindersSheet`.
struct PrayerRemindersView: View {
    private var store: PrayerReminderStore { .shared }

    @State private var editing: EditorTarget?
    @State private var showsNotificationPermissionAlert = false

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
                    editing = EditorTarget(reminder: PrayerReminder(), isNew: true)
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
                    Text("\(timeText(reminder)) · \(reminder.summary)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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

/// Adds or edits one reminder: its time, days, what it starts, and whether it rings.
struct PrayerReminderEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    let onSave: (PrayerReminder) -> Void
    let onDelete: () -> Void

    @State private var draft: PrayerReminder
    @State private var showsAlarmPermissionAlert = false
    @State private var isConfirmingDelete = false

    init(
        reminder: PrayerReminder,
        isNew: Bool,
        onSave: @escaping (PrayerReminder) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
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

    /// A guided reminder may pray without a timer; a prayer timer reminder always has one.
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

    private var usesSavedPrayerFocus: Binding<Bool> {
        Binding(
            get: { draft.prayerFocus == nil },
            set: { usesSavedFocus in
                draft.prayerFocus = usesSavedFocus ? nil : PrayThroughSelection()
            }
        )
    }

    private var prayerFocusBinding: Binding<PrayThroughSelection> {
        Binding(
            get: { draft.prayerFocus ?? PrayThroughSelection() },
            set: { draft.prayerFocus = $0 }
        )
    }

    /// "Every Fifth Sunday. In months without one, this reminder doesn't go off."
    private var monthlyFooter: String {
        let rule = MonthlyWeekday(ordinal: draft.monthlyOrdinal ?? 3, weekday: draft.monthlyWeekday ?? 6)
        guard rule.skipsSomeMonths else { return "\(rule.summary())." }
        return String(localized: "\(rule.summary()). In months without one, this reminder doesn’t go off.")
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: nameBinding, prompt: Text(draft.suggestedName))
                DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
            } header: {
                Text("Schedule")
            } footer: {
                Text("Give it a name so schedules such as Morning Prayer and Lunch Prayer are easy to recognize.")
            }

            if draft.kind == .guided {
                Section {
                    Toggle("Use Saved Prayer Focus", isOn: usesSavedPrayerFocus)

                    if draft.prayerFocus != nil {
                        PrayThroughPicker(selection: prayerFocusBinding, allowsTimerOnly: false)
                    }
                } header: {
                    Text("Prayer Focus")
                } footer: {
                    Text(draft.prayerFocus == nil
                         ? "Uses your saved Pray Through choice. Turn this off to choose requests for this reminder only."
                         : "This reminder's private prayer focus is used only after the app is opened and unlocked.")
                }
            }

            Section {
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
            } footer: {
                Text(draft.resolvedFrequency == .monthly
                     ? monthlyFooter
                     : "Choose how often this reminder repeats.")
            }

            Section {
                Picker("Starts", selection: $draft.kind.animation()) {
                    ForEach(PrayerReminder.Kind.allCases) { kind in
                        Text(kind.title).tag(kind)
                    }
                }
                .pickerStyle(.segmented)
                .listRowSeparator(.hidden)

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
            } header: {
                Text("When You Tap the Reminder")
            } footer: {
                Text(draft.kind == .guided
                     ? "Opens straight into your guided prayer, praying through your saved choice. If there's nothing to pray through that day, you can pray without a list."
                     : "Starts a prayer timer straight away.")
            }

            if #available(iOS 26.1, *) {
                Section {
                    Toggle(isOn: alarmBinding) {
                        Label("Ring as an Alarm", systemImage: "alarm")
                    }
                    .accessibilityIdentifier("prayerReminderAlarmToggle")
                } footer: {
                    Text("Rings like an alarm clock, even in silent mode or a Focus, with a Pray button that starts it. Off, it's a notification.")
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
        .prayerPrivacyLock()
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
