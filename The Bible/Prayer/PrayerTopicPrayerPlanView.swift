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
            }

            // No switch for the default: with all of these off, the topic comes up on its own.
            Section {
                Toggle(isOn: switchBinding(for: .everySession)) {
                    Label(PrayerFrequency.everySession.title, systemImage: PrayerFrequency.everySession.systemImage)
                }
                .accessibilityIdentifier("prayerPlanEveryTimeToggle")

                Toggle(isOn: nextTimeBinding) {
                    Label(PrayerFrequency.nextSession.title, systemImage: PrayerFrequency.nextSession.systemImage)
                }
                .accessibilityIdentifier("prayerPlanNextTimeToggle")

                if frequency == .nextSession || frequency == .once {
                    Toggle(isOn: switchBinding(for: .once, offValue: .nextSession)) {
                        Label("Then Archive", systemImage: "archivebox")
                    }
                    .padding(.leading, 28)
                    .accessibilityIdentifier("prayerPlanThenArchiveToggle")
                }

                Toggle(isOn: switchBinding(for: .onlyWhenTriggered)) {
                    Label(PrayerFrequency.onlyWhenTriggered.title, systemImage: PrayerFrequency.onlyWhenTriggered.systemImage)
                }
                .accessibilityIdentifier("prayerPlanKeepOutToggle")

            } header: {
                Text("How Often")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(frequency.explanation)
                    if let regularEstimate {
                        Text(regularEstimate)
                            .accessibilityIdentifier("prayerPlanRegularEstimate")
                    }
                    if fillsSuggestions {
                        Label(
                            "With this one, your suggestions hold only topics set to Every Time I Pray and lists set to every topic, so no others get a turn.",
                            systemImage: "exclamationmark.circle"
                        )
                        .foregroundStyle(.orange)
                    }
                    if next.onlyWhenChosen {
                        Label(
                            frequency == .onlyWhenTriggered
                                ? "This topic won’t come up on its own. Add days, a date, or a reminder below, or choose it when you pray."
                                : "Its list is kept out of suggestions, so this topic won’t come up on its own. Add days, a date, or a reminder below, or choose it when you pray.",
                            systemImage: "exclamationmark.circle"
                        )
                        .foregroundStyle(.orange)
                        .accessibilityIdentifier("prayerPlanOnlyWhenChosenNotice")
                    }
                }
            }

            Section {
                Toggle(isOn: daysBinding) {
                    Label("On Certain Days", systemImage: "repeat")
                }
                .disabled(frequency == .everySession)
                .accessibilityIdentifier("prayerPlanCertainDaysToggle")
                if daysBinding.wrappedValue && frequency != .everySession {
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
                            daysHint: daysHint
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
                Text("Other Times to Pray")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if frequency == .everySession {
                        Text("Days aren’t needed: it’s already part of every time you pray.")
                    } else if let monthly {
                        Text(monthlyHint(monthly))
                    }
                    Text(dateFooter)
                    Text("These change when it comes up as you pray, without a notification. For one, add a reminder below.")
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
                        Text("When a reminder you turn on goes off, this topic is part of that prayer, along with whatever else the reminder prays for. Reminders are shared, so changing one’s time changes it for every topic it includes.")
                    } else {
                        Text("Get a notification at a time you choose, and this topic is part of that prayer. Days and dates above don’t send one.")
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

    /// "Every Third Sunday, and on its own the rest of the month." with a note for a fifth
    /// weekday, which some months don't have.
    private func monthlyHint(_ rule: MonthlyWeekday) -> String {
        let when: String = switch frequency {
        case .onlyWhenTriggered: String(localized: "\(rule.summary()), only on that day, since it’s kept out of suggestions.")
        case .nextSession, .once: String(localized: "After the next time you pray, every time you pray on the \(MonthlyWeekday.ordinalName(rule.ordinal).lowercased()) \(Calendar.current.weekdaySymbols[rule.weekday - 1]).")
        case .rotation, .everySession: String(localized: "\(rule.summary()), and on its own the rest of the month.")
        }
        guard rule.skipsSomeMonths else { return when }
        return when + " " + String(localized: "Months without a fifth \(Calendar.current.weekdaySymbols[rule.weekday - 1]) are skipped.")
    }

    /// What the chosen days do, which depends on the switches above.
    private var daysHint: LocalizedStringKey {
        switch frequency {
        case .onlyWhenTriggered:
            "Only on these days, since it’s kept out of suggestions."
        case .nextSession, .once:
            "After the next time you pray, every time you pray on these days."
        case .rotation, .everySession:
            "Every time you pray on these days, and on its own the rest of the week."
        }
    }

    private var dateFooter: String {
        guard hasEventDate else {
            return String(localized: "Add a date for something happening on a certain day, such as a surgery or an interview.")
        }
        guard archivesAfterDate else {
            return String(localized: "Comes up from a few days before this date until the day after.")
        }
        let lastDay = Calendar.current.date(byAdding: .day, value: 1, to: eventDate) ?? eventDate
        let day = lastDay.formatted(.dateTime.month(.abbreviated).day())
        return String(localized: "Comes up from a few days before this date, then moves to Archived after \(day). Its history is kept.")
    }

    /// A switch that's on while `frequency` is `value`. Turning it on chooses `value`, which
    /// turns the others off; turning it off goes back to `offValue`, the automatic default
    /// unless given.
    private func switchBinding(for value: PrayerFrequency, offValue: PrayerFrequency = .rotation) -> Binding<Bool> {
        Binding(
            get: { frequency == value },
            set: { isOn in
                withAnimation { frequency = isOn ? value : offValue }
            }
        )
    }

    /// Next Time I Pray stays on while Then Archive is on beneath it.
    private var nextTimeBinding: Binding<Bool> {
        Binding(
            get: { frequency == .nextSession || frequency == .once },
            set: { isOn in
                withAnimation { frequency = isOn ? .nextSession : .rotation }
            }
        )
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
