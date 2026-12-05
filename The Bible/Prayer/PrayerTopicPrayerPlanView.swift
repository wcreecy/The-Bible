import SwiftData
import SwiftUI
import UIKit

/// When a topic comes up: the next time, in words; when to pray for it; and a date or
/// reminders that also bring it up.
struct PrayerTopicPrayerPlanView: View {
    @Binding var frequency: PrayerFrequency
    @Binding var weekdays: Set<Int>
    @Binding var monthly: MonthlyWeekday?
    @Binding var hasEventDate: Bool
    @Binding var eventDate: Date
    @Binding var archivesAfterDate: Bool
    @Binding var assignedReminderIDs: Set<UUID>
    @Binding var pendingNewReminders: [PrayerReminder]
    /// The topic's title and list as edited so far, for its reminder drafts and for which
    /// reminders already pray for its whole list.
    let topicTitle: String
    let listID: String?
    let fillsSuggestions: Bool
    let listSuggestion: PrayerListSuggestion?
    let isInTodaysSuggestions: Bool
    /// How often a topic that comes up on its own does, such as "…about every 5 days…".
    let regularEstimate: String?
    @State private var reminderStore = PrayerReminderStore.shared
    @State private var editingDraftReminder: PrayerReminder?
    @State private var showsReminderManager = false
    @State private var showsNotificationPermissionAlert = false
    /// The day chips are open with none chosen yet.
    @State private var showsDays = false

    private var next: PrayerTopicSchedule.Next {
        let reminders = (reminderStore.reminders + pendingNewReminders).filter {
            assignedReminderIDs.contains($0.id) || $0.includesEveryTopic(inList: listID)
        }
        return PrayerTopicSchedule(
            frequency: frequency,
            weekdays: weekdays,
            monthly: monthly,
            eventDate: hasEventDate ? eventDate : nil,
            listSuggestion: listSuggestion,
            reminderDates: PrayerTopicSchedule.upcomingDates(for: reminders),
            isInTodaysSuggestions: isInTodaysSuggestions,
            archivesAfterDate: hasEventDate && archivesAfterDate
        ).next()
    }

    var body: some View {
        Form {
            Section {
                Label(next.text, systemImage: next.onlyWhenChosen ? "hand.tap" : "clock")
                    .foregroundStyle(next.onlyWhenChosen ? .secondary : .primary)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("prayerPlanNextLine")
                // Chosen here, the option says so itself; from its list, it needs saying.
                if next.onlyWhenChosen && frequency != .onlyWhenTriggered {
                    Label(
                        "Its list is kept out of suggestions, so it comes up only on its days or date, with a reminder, or when you choose it.",
                        systemImage: "exclamationmark.circle"
                    )
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("prayerPlanOnlyWhenChosenNotice")
                }
            }

            // One choice, so it's shown as one: picking an option replaces the last.
            Section {
                option(.rotation, detail: regularEstimate ?? String(localized: "Takes turns with your other topics, so each gets its turn."))
                option(.everySession, detail: String(localized: "Part of every prayer, whatever you pray through."))
                option(.nextSession, detail: frequency == .once
                       ? String(localized: "Part of your next prayer, then moved to Archived.")
                       : String(localized: "Part of your next prayer, then back to taking turns."))
                if frequency == .nextSession || frequency == .once {
                    Toggle(isOn: Binding(
                        get: { frequency == .once },
                        set: { isOn in withAnimation { frequency = isOn ? .once : .nextSession } }
                    )) {
                        Label("Then Archive It", systemImage: "archivebox")
                    }
                    .padding(.leading, 40)
                    .accessibilityIdentifier("prayerPlanThenArchiveToggle")
                }
                option(.onlyWhenTriggered, detail: String(localized: "Comes up only on its days or date, with a reminder, or when you choose it."))
            } header: {
                Text("How Often")
            } footer: {
                if fillsSuggestions {
                    Label(
                        "Your Every Time I Pray topics already fill each prayer, so topics that take turns won’t get one.",
                        systemImage: "exclamationmark.circle"
                    )
                    .foregroundStyle(.orange)
                }
            }

            // Every Time I Pray is already part of every prayer, so days and dates add nothing.
            if frequency != .everySession {
                Section {
                    Toggle(isOn: daysBinding) {
                        Label("On Certain Days", systemImage: "repeat")
                    }
                    .accessibilityIdentifier("prayerPlanCertainDaysToggle")
                    if daysBinding.wrappedValue {
                        Picker("Repeats", selection: repeatsMonthlyBinding) {
                            Text("Weekly").tag(false)
                            Text("Monthly").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("prayerPlanRepeatsPicker")

                        if let monthlyRule = monthly {
                            Picker("Which", selection: Binding(
                                get: { monthlyRule.ordinal },
                                set: { monthly?.ordinal = $0 }
                            )) {
                                ForEach(MonthlyWeekday.ordinals, id: \.self) { ordinal in
                                    Text(MonthlyWeekday.ordinalName(ordinal)).tag(ordinal)
                                }
                            }
                            Picker("Day", selection: Binding(
                                get: { monthlyRule.weekday },
                                set: { monthly?.weekday = $0 }
                            )) {
                                ForEach(1...7, id: \.self) { weekday in
                                    Text(Calendar.current.weekdaySymbols[weekday - 1]).tag(weekday)
                                }
                            }
                        } else {
                            PrayerWeekdayPicker(
                                weekdays: $weekdays,
                                title: nil,
                                noDaysHint: "Choose the days to pray for it.",
                                daysHint: nil
                            )
                            HStack(spacing: 8) {
                                Button("Weekdays") { withAnimation { weekdays = Set(2...6) } }
                                Button("Weekends") { withAnimation { weekdays = [1, 7] } }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    Toggle(isOn: $hasEventDate.animation()) {
                        Label("On a Date", systemImage: "calendar")
                    }
                    if hasEventDate {
                        DatePicker("Date", selection: $eventDate, displayedComponents: .date)
                        Toggle(isOn: $archivesAfterDate.animation()) {
                            Label("Archive After This Date", systemImage: "archivebox")
                        }
                        .accessibilityIdentifier("prayerPlanArchiveAfterDateToggle")
                    }
                } header: {
                    Text("Also")
                } footer: {
                    Text(alsoFooter)
                }
            }

            // Reminders act on their own and are shared between topics, so they get a
            // section of their own rather than sitting among the switches above.
            Section {
                if hasReminders {
                    PrayerTopicReminderAssignments(listID: listID, selectedIDs: $assignedReminderIDs)
                    PrayerTopicDraftReminderAssignments(
                        reminders: pendingNewReminders,
                        listID: listID,
                        selectedIDs: $assignedReminderIDs
                    ) { reminder in
                        editingDraftReminder = reminder
                    }

                    Button("New Reminder for This Topic…", systemImage: "plus") {
                        editingDraftReminder = PrayerReminder(prayerFocus: PrayThroughSelection())
                    }
                    .disabled(!canCreateReminder)

                    if !reminderStore.reminders.isEmpty {
                        Button("Manage Reminders", systemImage: "slider.horizontal.3") {
                            showsReminderManager = true
                        }
                    }
                } else {
                    Button("Remind Me to Pray for This…", systemImage: "bell.badge") {
                        editingDraftReminder = PrayerReminder(prayerFocus: PrayThroughSelection())
                    }
                    .accessibilityIdentifier("prayerPlanFirstReminderButton")
                }
            } header: {
                Text("Reminders")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if hasReminders {
                        Text("When one of these goes off, this topic is part of that prayer. Reminders are shared, so changing one changes it for every topic it includes.")
                    } else {
                        Text("Get a notification at a time you choose, and this topic is part of that prayer.")
                    }
                    if !canCreateReminder {
                        Text("You can have up to \(PrayerReminderStore.maxCount) reminders.")
                    }
                    if hasReminders && !reminderStore.remindsOnThisDevice {
                        Label("Reminders are turned off on this device. Turn them on in Manage Reminders.", systemImage: "bell.slash")
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
        .navigationTitle("When to Pray")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingDraftReminder) { reminder in
            NavigationStack {
                PrayerReminderEditorView(
                    reminder: reminder,
                    isNew: true,
                    pendingTopicTitle: topicTitle.isEmpty ? String(localized: "This topic") : topicTitle
                ) { saved in
                    if let index = pendingNewReminders.firstIndex(where: { $0.id == saved.id }) {
                        pendingNewReminders[index] = saved
                    } else {
                        pendingNewReminders.append(saved)
                    }
                    // A timer-only reminder has no prayer screen to show the topic on.
                    if saved.kind == .guided {
                        assignedReminderIDs.insert(saved.id)
                    } else {
                        assignedReminderIDs.remove(saved.id)
                    }
                    ensureNotificationAccess(for: saved)
                } onDelete: {}
            }
        }
        .sheet(isPresented: $showsReminderManager) {
            PrayerRemindersSheet()
        }
        .alert("Notifications Are Off", isPresented: $showsNotificationPermissionAlert) {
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

    /// On while days are chosen, or while the chips are open to choose them. Turning it off
    /// clears the days.
    private var daysBinding: Binding<Bool> {
        Binding(
            get: { showsDays || !weekdays.isEmpty || monthly != nil },
            set: { isOn in
                withAnimation {
                    showsDays = isOn
                    if !isOn {
                        weekdays = []
                        monthly = nil
                    }
                }
            }
        )
    }

    /// Weekly chips or one weekday of each month. Switching to monthly starts from today's
    /// place in the month, such as the third Sunday; switching back keeps no monthly day.
    private var repeatsMonthlyBinding: Binding<Bool> {
        Binding(
            get: { monthly != nil },
            set: { isMonthly in
                withAnimation {
                    if isMonthly {
                        let calendar = Calendar.current
                        let today = Date()
                        let nth = (calendar.component(.day, from: today) - 1) / 7 + 1
                        monthly = MonthlyWeekday(
                            ordinal: nth == 5 ? MonthlyWeekday.fifth : nth,
                            weekday: calendar.component(.weekday, from: today)
                        )
                    } else {
                        monthly = nil
                    }
                }
            }
        )
    }

    /// One sentence for days and dates, which mean the same whatever How Often says: on them,
    /// the topic is part of every prayer. Only reminders send a notification.
    private var alsoFooter: String {
        var parts: [String] = []
        if let monthly {
            parts.append(monthly.skipsSomeMonths
                ? String(localized: "\(monthly.summary()). Months without a fifth \(Calendar.current.weekdaySymbols[monthly.weekday - 1]) are skipped.")
                : "\(monthly.summary()).")
        }
        if hasEventDate {
            if archivesAfterDate {
                let lastDay = Calendar.current.date(byAdding: .day, value: 1, to: eventDate) ?? eventDate
                let day = lastDay.formatted(.dateTime.month(.abbreviated).day())
                parts.append(String(localized: "It comes up from a few days before the date, then moves to Archived after \(day)."))
            } else {
                parts.append(String(localized: "It comes up from a few days before the date until the day after."))
            }
        }
        parts.append(String(localized: "On its days and date it’s part of every prayer. These don’t send a notification; a reminder below does."))
        return parts.joined(separator: " ")
    }

    /// A pick-one row for How Often: a checkmark when chosen, and a line saying what it does.
    /// Next Time I Pray stays chosen while Then Archive It is on beneath it.
    private func option(_ value: PrayerFrequency, detail: String) -> some View {
        let isSelected = frequency == value || (value == .nextSession && frequency == .once)
        return Button {
            Haptics.selection()
            withAnimation { frequency = value }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: value.systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(value.title)
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .contentTransition(.opacity)
                }
                Spacer(minLength: 8)
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .opacity(isSelected ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("prayerPlanOption-\(value.rawValue)")
    }

    private var hasReminders: Bool {
        !reminderStore.reminders.isEmpty || !pendingNewReminders.isEmpty
    }

    private var canCreateReminder: Bool {
        reminderStore.reminders.count + pendingNewReminders.count < PrayerReminderStore.maxCount
    }

    private func ensureNotificationAccess(for reminder: PrayerReminder) {
        guard reminder.isEnabled else { return }
        Task {
            let allowed = await VOTDNotificationScheduler.requestAuthorizationIfNeeded()
            if !allowed && !reminder.ringsAsAlarm {
                showsNotificationPermissionAlert = true
            }
        }
    }
}
