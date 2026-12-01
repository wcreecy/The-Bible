import SwiftData
import SwiftUI
import UIKit

/// Adds or edits a prayer topic: its words, list, category, verses, and date.
struct PrayerTopicEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil })
    private var activeTopics: [PrayerTopic]

    /// The topic being edited; nil to add one.
    let topic: PrayerTopic?
    /// Offers "Pray for This Now". Off inside a prayer session, which is already open.
    let showsPrayNow: Bool
    let onSaved: () -> Void

    @State private var title: String
    @State private var notes: String
    @State private var category: PrayerCategory
    @State private var listID: String?
    @State private var verseReferences: [String]
    @State private var frequency: PrayerFrequency
    @State private var weekdays: Set<Int>
    @State private var monthly: MonthlyWeekday?
    @State private var hasEventDate: Bool
    @State private var eventDate: Date
    @State private var archivesAfterDate: Bool
    @State private var isAnswered: Bool
    @State private var answerNote: String
    @State private var isArchived: Bool
    /// A list made here, added to the store only when the topic is saved with it.
    @State private var newList: PrayerList?
    @State private var newListName = ""
    @State private var isAddingList = false
    @State private var isConfirmingDelete = false
    @State private var persistenceFailure: PersistenceFailure?
    @State private var assignedReminderIDs: Set<UUID>
    /// Reminder drafts wait for this topic to save, so cancelling the topic creates no schedule.
    @State private var pendingNewReminders: [PrayerReminder] = []

    /// - Parameters:
    ///   - topic: The topic to edit, or nil to add one.
    ///   - list: The list a new topic goes in.
    ///   - verseReference: A verse a new topic starts with, such as from "Pray This Verse".
    ///   - showsPrayNow: Offers "Pray for This Now" for an existing topic. The caller presents
    ///     the queued session when this sheet is dismissed.
    init(
        topic: PrayerTopic? = nil,
        list: PrayerList? = nil,
        title: String = "",
        verseReference: String? = nil,
        showsPrayNow: Bool = false,
        onSaved: @escaping () -> Void = {}
    ) {
        self.onSaved = onSaved
        self.topic = topic
        self.showsPrayNow = showsPrayNow
        _title = State(initialValue: topic?.title ?? title)
        _notes = State(initialValue: topic?.notes ?? "")
        _category = State(initialValue: topic?.category ?? .general)
        _listID = State(initialValue: topic?.list?.identifier ?? list?.identifier)
        _verseReferences = State(initialValue: topic?.verseReferences ?? verseReference.map { [$0] } ?? [])
        _frequency = State(initialValue: topic?.frequency ?? .rotation)
        _weekdays = State(initialValue: Set(topic?.prayerWeekdays ?? []))
        _monthly = State(initialValue: topic?.prayerMonthly)
        _hasEventDate = State(initialValue: topic?.eventDate != nil)
        _eventDate = State(initialValue: topic?.eventDate ?? Date())
        _archivesAfterDate = State(initialValue: topic?.archivesAfterEventDate ?? false)
        _isAnswered = State(initialValue: topic?.isAnswered ?? false)
        _answerNote = State(initialValue: topic?.answerNote ?? "")
        _isArchived = State(initialValue: topic?.isArchived ?? false)
        _assignedReminderIDs = State(initialValue: topic.map {
            PrayerReminderStore.shared.assignedReminderIDs(for: $0.identifier)
        } ?? [])
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether choosing Every Session here leaves suggested sessions with nothing taking its
    /// turn. Shown only while the choice is being made, not for topics already set that way.
    private var fillsSuggestions: Bool {
        guard frequency == .everySession, topic?.isPinned != true else { return false }
        let others = PrayerSessionBuilder.alwaysSuggested(activeTopics).filter { $0.identifier != topic?.identifier }
        return PrayerSessionBuilder.pickCount(besides: others.count + 1) == 0
    }

    /// Offered while the category is General and the words suggest another.
    private var suggestedCategory: PrayerCategory? {
        guard category == .general else { return nil }
        return PrayerScriptureCatalog.shared.inferredCategory(for: title + " " + notes)
    }

    /// The plan as a short sentence, such as "Takes turns · Mondays · Dec 14 · Morning Prayer".
    private var prayerPlanSummary: String {
        var parts = [frequency.phrase]
        if frequency != .everySession,
           let daysSummary = monthly?.summary() ?? PrayerWeekdayPicker.summary(of: Array(weekdays)) {
            parts.append(daysSummary)
        }
        if hasEventDate {
            let date = eventDate.formatted(.dateTime.month(.abbreviated).day())
            parts.append(archivesAfterDate ? String(localized: "\(date), then archive") : date)
        }
        parts += assignedReminders.map(\.displayName)
        return parts.joined(separator: " · ")
    }

    /// The reminders this topic is assigned to, saved or still drafts.
    private var assignedReminders: [PrayerReminder] {
        (PrayerReminderStore.shared.reminders + pendingNewReminders)
            .filter { assignedReminderIDs.contains($0.id) }
    }

    /// The suggestion setting of the list chosen above.
    private var chosenListSuggestion: PrayerListSuggestion? {
        if let newList, listID == newList.identifier { return newList.suggestion }
        return lists.first { $0.identifier == listID }?.suggestion
    }

    /// "…each comes up about every 5 days…", for a topic that comes up on its own, in a list that
    /// suggests a few each day. Counts this topic with the others that share the places.
    private var regularEstimate: String? {
        guard frequency == .rotation, (chosenListSuggestion ?? .fewEachDay) == .fewEachDay else { return nil }
        let isOther: (PrayerTopic) -> Bool = { $0.identifier != topic?.identifier }
        let regular = activeTopics.filter {
            isOther($0) && $0.frequency == .rotation && ($0.list?.suggestion ?? .fewEachDay) == .fewEachDay
        }
        let always = PrayerSessionBuilder.alwaysSuggested(activeTopics).filter(isOther)
        return PrayerTopicSchedule.regularEstimate(
            topicCount: regular.count + 1,
            picksPerSession: PrayerSessionBuilder.pickCount(besides: always.count)
        )
    }

    /// Whether today's suggested session already has this topic, as it's saved.
    private var isInTodaysSuggestions: Bool {
        guard let topic, topic.frequency == frequency else { return false }
        return PrayerSessionBuilder.suggested(from: activeTopics).contains { $0.identifier == topic.identifier }
    }

    private var prayerDetailsSummary: String {
        var parts: [String] = []
        if category != .general {
            parts.append(category.title)
        }
        if !verseReferences.isEmpty {
            parts.append(verseReferences.count == 1 ? "1 verse" : "\(verseReferences.count) verses")
        }
        return parts.isEmpty ? "Category and verses" : parts.formatted(.list(type: .and, width: .short))
    }

    var body: some View {
        Form {
            if showsPrayNow, let topic, topic.isActive {
                Section {
                    Button("Pray for This Now", systemImage: "hands.sparkles") {
                        save(thenPray: true)
                    }
                    .disabled(trimmedTitle.isEmpty)
                }
            }

            Section {
                TextField("What would you like to pray for?", text: $title, axis: .vertical)
                    .font(.headline)
                    .accessibilityIdentifier("prayerTopicTitleField")
                TextEditor(text: $notes)
                    .frame(minHeight: 100)
                    .overlay(alignment: .topLeading) {
                        if notes.isEmpty {
                            Text("Prayer points or notes")
                                .foregroundStyle(.placeholder)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Prayer points or notes")
            } footer: {
                Text("Put each prayer point on its own line. For example: “Peace before surgery” and “Wisdom for the doctors.”")
            }

            Section {
                Picker("List", selection: $listID) {
                    if lists.isEmpty && newList == nil {
                        Text("Personal").tag(String?.none)
                    }
                    ForEach(lists) { list in
                        Text(list.name).tag(Optional(list.identifier))
                    }
                    if let newList {
                        Text(newList.name).tag(Optional(newList.identifier))
                    }
                }
                Button("New List…", systemImage: "plus") {
                    newListName = ""
                    isAddingList = true
                }
            }

            Section {
                NavigationLink {
                    PrayerTopicPrayerPlanView(
                        frequency: $frequency,
                        weekdays: $weekdays,
                        monthly: $monthly,
                        hasEventDate: $hasEventDate,
                        eventDate: $eventDate,
                        archivesAfterDate: $archivesAfterDate,
                        assignedReminderIDs: $assignedReminderIDs,
                        pendingNewReminders: $pendingNewReminders,
                        fillsSuggestions: fillsSuggestions,
                        listSuggestion: chosenListSuggestion,
                        isInTodaysSuggestions: isInTodaysSuggestions,
                        regularEstimate: regularEstimate
                    )
                } label: {
                    PrayerTopicEditorNavigationRow(
                        title: "When to Pray",
                        subtitle: prayerPlanSummary,
                        systemImage: "calendar"
                    )
                }

                NavigationLink {
                    PrayerTopicDetailsView(
                        category: $category,
                        verseReferences: $verseReferences,
                        suggestedCategory: suggestedCategory
                    )
                } label: {
                    PrayerTopicEditorNavigationRow(
                        title: "Prayer Details",
                        subtitle: prayerDetailsSummary,
                        systemImage: "text.book.closed"
                    )
                }
            }

            if let topic {
                Section {
                    Toggle(isOn: $isAnswered.animation()) {
                        Label("Answered", systemImage: "checkmark.seal")
                    }
                    if isAnswered {
                        TextField("How was it answered? (optional)", text: $answerNote, axis: .vertical)
                            .lineLimit(2...6)
                    }
                    if !isAnswered {
                        Toggle(isOn: $isArchived) {
                            Label("Archive", systemImage: "archivebox")
                        }
                    }
                } header: {
                    Text("Status")
                } footer: {
                    Text(isAnswered
                         ? "Answered prayers move to Answered Prayers, so you can remember what God has done."
                         : "Archive stops this topic from coming up when you pray, without marking it answered. Its history is kept.")
                }

                PrayerTopicHistoryCard(
                    prayedCount: topic.prayedCount,
                    prayedThisMonthCount: topic.prayedTimes(inMonthOf: .now),
                    lastPrayedAt: topic.lastPrayedAt,
                    createdAt: topic.createdAt
                )

                Section {
                    Button("Delete Topic", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
            }
        }
        .navigationTitle(topic == nil ? "New Topic" : "Edit Topic")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", role: .confirm) { save() }
                    .disabled(trimmedTitle.isEmpty)
                    .accessibilityIdentifier("prayerTopicSaveButton")
            }
        }
        .alert("New List", isPresented: $isAddingList) {
            TextField("Name", text: $newListName)
            Button("Add", action: addList)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this topic?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Topic", role: .destructive, action: delete)
        }
        .onAppear {
            // A new topic starts in the first list unless one was given.
            if listID == nil { listID = lists.first?.identifier }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    // MARK: Saving

    /// Makes a list for this topic. It's kept out of the store until Save, so Cancel leaves
    /// no empty list behind.
    private func addList() {
        let name = newListName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let list = PrayerList(name: name, sortOrder: (lists.map(\.sortOrder).max() ?? -1) + 1)
        newList = list
        listID = list.identifier
    }

    /// Saves, then (with `thenPray`) queues a session for this topic for the caller to present
    /// once this sheet is gone.
    private func save(thenPray: Bool = false) {
        guard !trimmedTitle.isEmpty else { return }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                let target = topic ?? {
                    let created = PrayerTopic(title: trimmedTitle)
                    modelContext.insert(created)
                    return created
                }()
                target.title = trimmedTitle
                target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
                target.category = category
                target.verseReferences = verseReferences
                target.frequency = frequency
                // Monthly or weekly, never both.
                target.prayerWeekdays = monthly == nil ? weekdays.sorted() : []
                target.prayerMonthly = monthly
                target.eventDate = hasEventDate ? eventDate : nil
                target.archivesAfterEventDate = hasEventDate && archivesAfterDate
                target.list = resolvedList()
                if isArchived != target.isArchived {
                    if isArchived {
                        target.archive()
                    } else {
                        target.unarchive()
                    }
                }
                if isAnswered != target.isAnswered || (isAnswered && answerNote != target.answerNote) {
                    if isAnswered {
                        target.markAnswered(at: target.answeredAt ?? Date(), note: answerNote.trimmingCharacters(in: .whitespacesAndNewlines))
                    } else {
                        target.markUnanswered()
                    }
                }
                if topic == nil {
                    target.sortOrder = ((target.list?.topics ?? []).map(\.sortOrder).max() ?? -1) + 1
                }
                target.updatedAt = Date()
                try modelContext.save()
                let reminderStore = PrayerReminderStore.shared
                pendingNewReminders.forEach(reminderStore.save)
                reminderStore.assign(topicID: target.identifier, to: assignedReminderIDs)
            },
            onSuccess: {
                Haptics.success()
                if thenPray, let topic {
                    PrayerSessionPresenter.shared.queue(PrayerSessionPlan(topics: [topic]))
                }
                onSaved()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// The chosen list. Someone with no lists yet gets a "Personal" list for their first topic.
    private func resolvedList() -> PrayerList? {
        if let newList, listID == newList.identifier {
            modelContext.insert(newList)
            return newList
        }
        if let listID, let list = lists.first(where: { $0.identifier == listID }) {
            return list
        }
        if let first = lists.first { return first }
        let personal = PrayerList(name: "Personal")
        modelContext.insert(personal)
        return personal
    }

    private func delete() {
        guard let topic else { return }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                modelContext.delete(topic)
                try modelContext.save()
            },
            onSuccess: {
                Haptics.selection()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

/// Summarizes a nested topic setting without adding another full section to the editor.
private struct PrayerTopicEditorNavigationRow: View {
    let title: LocalizedStringKey
    let subtitle: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
        }
    }
}

/// When a topic comes up: the next time, in words; when to pray for it; and a date or
/// reminders that also bring it up.
private struct PrayerTopicPrayerPlanView: View {
    @Binding var frequency: PrayerFrequency
    @Binding var weekdays: Set<Int>
    @Binding var monthly: MonthlyWeekday?
    @Binding var hasEventDate: Bool
    @Binding var eventDate: Date
    @Binding var archivesAfterDate: Bool
    @Binding var assignedReminderIDs: Set<UUID>
    @Binding var pendingNewReminders: [PrayerReminder]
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
        let reminders = (reminderStore.reminders + pendingNewReminders).filter { assignedReminderIDs.contains($0.id) }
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
                }
            }

            // Reminders act on their own and are shared between topics, so they get a
            // section of their own rather than sitting among the switches above.
            Section {
                if hasReminders {
                    PrayerTopicReminderAssignments(selectedIDs: $assignedReminderIDs)
                    PrayerTopicDraftReminderAssignments(
                        reminders: pendingNewReminders,
                        selectedIDs: $assignedReminderIDs
                    ) { reminder in
                        editingDraftReminder = reminder
                    }

                    Button("New Reminder for This Topic…", systemImage: "plus") {
                        editingDraftReminder = PrayerReminder()
                    }
                    .disabled(!canCreateReminder)

                    if !reminderStore.reminders.isEmpty {
                        Button("Manage Reminders", systemImage: "slider.horizontal.3") {
                            showsReminderManager = true
                        }
                    }
                } else {
                    Button("Remind Me to Pray for This…", systemImage: "bell.badge") {
                        editingDraftReminder = PrayerReminder()
                    }
                    .accessibilityIdentifier("prayerPlanFirstReminderButton")
                }
            } header: {
                Text("Reminders")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if hasReminders {
                        Text("When a reminder you turn on goes off, this topic is part of that prayer. Reminders are shared, so changing one’s time changes it for every topic it covers.")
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
                PrayerReminderEditorView(reminder: reminder, isNew: true) { saved in
                    if let index = pendingNewReminders.firstIndex(where: { $0.id == saved.id }) {
                        pendingNewReminders[index] = saved
                    } else {
                        pendingNewReminders.append(saved)
                    }
                    assignedReminderIDs.insert(saved.id)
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

/// Holds the optional category and verses that enrich a topic's prayer session.
private struct PrayerTopicDetailsView: View {
    @Binding var category: PrayerCategory
    @Binding var verseReferences: [String]
    let suggestedCategory: PrayerCategory?
    @State private var showsVersePicker = false

    var body: some View {
        Form {
            Section {
                Picker("Category", selection: $category) {
                    ForEach(PrayerCategory.allCases) { category in
                        Label(category.title, systemImage: category.systemImage).tag(category)
                    }
                }
                if let suggestedCategory {
                    Button {
                        category = suggestedCategory
                    } label: {
                        Label("Use \(suggestedCategory.title)", systemImage: "sparkles")
                    }
                }
            } footer: {
                Text("The category chooses the verses shown with this topic when you haven't added any.")
            }

            Section {
                ForEach(verseReferences, id: \.self) { reference in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(reference)
                            .font(.subheadline.weight(.semibold))
                        if let passage = PrayerPassageText.passage(for: reference, in: BibleData.books) {
                            Text(passage.text)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                        }
                    }
                }
                .onDelete { verseReferences.remove(atOffsets: $0) }

                Button("Find a Verse…", systemImage: "magnifyingglass") {
                    showsVersePicker = true
                }
                .accessibilityIdentifier("prayerTopicFindVerseButton")
            } header: {
                Text("Verses")
            } footer: {
                Text(verseReferences.isEmpty
                     ? "Without verses of your own, the prayer screen shows a verse for the category."
                     : "The prayer screen shows one of these each time, in turn.")
            }
        }
        .navigationTitle("Prayer Details")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showsVersePicker) {
            NavigationStack {
                PrayerVersePickerView(references: $verseReferences)
            }
        }
    }
}

/// Keeps the topic's activity details available without competing with editing controls.
private struct PrayerTopicHistoryCard: View {
    let prayedCount: Int
    let prayedThisMonthCount: Int
    let lastPrayedAt: Date?
    let createdAt: Date?
    @State private var isExpanded = false

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $isExpanded) {
                LabeledContent(
                    "Prayed For",
                    value: prayedCount == 1 ? "1 time" : "\(prayedCount) times"
                )
                LabeledContent(
                    "This Month",
                    value: prayedThisMonthCount == 1 ? "1 time" : "\(prayedThisMonthCount) times"
                )
                if let lastPrayedAt {
                    LabeledContent(
                        "Last Prayed",
                        value: lastPrayedAt.formatted(date: .abbreviated, time: .omitted)
                    )
                }
                if let createdAt {
                    LabeledContent(
                        "Added",
                        value: createdAt.formatted(date: .abbreviated, time: .omitted)
                    )
                }
            } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
        }
    }
}

/// Shows newly created reminder drafts before their topic is saved to the shared reminder store.
private struct PrayerTopicDraftReminderAssignments: View {
    let reminders: [PrayerReminder]
    @Binding var selectedIDs: Set<UUID>
    let onEdit: (PrayerReminder) -> Void

    var body: some View {
        ForEach(reminders) { reminder in
            HStack {
                Toggle(isOn: Binding(
                    get: { selectedIDs.contains(reminder.id) },
                    set: { isSelected in
                        if isSelected {
                            selectedIDs.insert(reminder.id)
                        } else {
                            selectedIDs.remove(reminder.id)
                        }
                    }
                )) {
                    PrayerTopicReminderRowLabel(reminder: reminder)
                }

                Button("Edit", systemImage: "pencil") {
                    onEdit(reminder)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Selects the reminder schedules that should include this one prayer topic.
private struct PrayerTopicReminderAssignments: View {
    @State private var store = PrayerReminderStore.shared
    @Binding var selectedIDs: Set<UUID>

    var body: some View {
        ForEach(store.reminders) { reminder in
            Toggle(isOn: Binding(
                get: { selectedIDs.contains(reminder.id) },
                set: { isSelected in
                    if isSelected {
                        selectedIDs.insert(reminder.id)
                    } else {
                        selectedIDs.remove(reminder.id)
                    }
                }
            )) {
                PrayerTopicReminderRowLabel(reminder: reminder)
            }
        }
    }
}

/// A reminder in the topic's list: a bell, its name, and when it goes off. One that's
/// turned off everywhere says so, since assigning a topic to it does nothing until it's on.
private struct PrayerTopicReminderRowLabel: View {
    let reminder: PrayerReminder

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.displayName)
                    .foregroundStyle(reminder.isEnabled ? .primary : .secondary)
                Text(reminder.isEnabled
                     ? reminderTriggerSummary(reminder)
                     : String(localized: "Off · \(reminderTriggerSummary(reminder))"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } icon: {
            Image(systemName: reminder.isEnabled ? "bell.fill" : "bell.slash")
                .foregroundStyle(reminder.isEnabled ? Color.accentColor : .secondary)
        }
    }
}

/// Formats a compact, glanceable summary for reminder assignment rows.
private func reminderTriggerSummary(_ reminder: PrayerReminder) -> String {
    let date = Calendar.current.date(
        bySettingHour: reminder.hour,
        minute: reminder.minute,
        second: 0,
        of: .now
    ) ?? .now

    return "\(date.formatted(date: .omitted, time: .shortened)) · \(reminder.scheduleSummary)"
}

/// The week's days as toggles, starting on the locale's first weekday.
struct PrayerWeekdayPicker: View {
    @Binding var weekdays: Set<Int>
    var title: LocalizedStringKey? = "On these days"
    var noDaysHint: LocalizedStringKey? = "No days chosen: it comes up on its own."
    var daysHint: LocalizedStringKey? = "Every time you pray on these days, and on its own the rest of the week."
    private let calendar = Calendar.current

    /// `Calendar` weekday numbers in display order.
    private var orderedDays: [Int] { Self.orderedDays(in: calendar) }

    nonisolated private static func orderedDays(in calendar: Calendar) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// "Sundays", "Mon, Wed, Fri", or "Every day"; nil for no days.
    nonisolated static func summary(of weekdays: [Int], calendar: Calendar = .current) -> String? {
        let days = Set(weekdays)
        switch days.count {
        case 0:
            return nil
        case 7:
            return String(localized: "Every day")
        case 1:
            guard let day = days.first, (1...7).contains(day) else { return nil }
            return String(localized: "\(calendar.weekdaySymbols[day - 1])s")
        default:
            return orderedDays(in: calendar)
                .filter(days.contains)
                .map { calendar.shortWeekdaySymbols[$0 - 1] }
                .formatted(.list(type: .and, width: .narrow))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(orderedDays, id: \.self) { day in
                    let isOn = weekdays.contains(day)
                    Button {
                        if isOn { weekdays.remove(day) } else { weekdays.insert(day) }
                        Haptics.selection()
                    } label: {
                        Text(calendar.veryShortWeekdaySymbols[day - 1])
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(isOn ? Color.accentColor : Color(.tertiarySystemFill), in: .circle)
                            .foregroundStyle(isOn ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if let hint = weekdays.isEmpty ? noDaysHint : daysHint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
