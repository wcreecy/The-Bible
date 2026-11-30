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
    @State private var hasEventDate: Bool
    @State private var eventDate: Date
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
        _hasEventDate = State(initialValue: topic?.eventDate != nil)
        _eventDate = State(initialValue: topic?.eventDate ?? Date())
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

    private var prayerPlanSummary: String {
        var parts = [frequency.title]
        if frequency == .rotation,
           let weekdaySummary = PrayerWeekdayPicker.summary(of: Array(weekdays)) {
            parts.append(weekdaySummary)
        }
        if hasEventDate {
            parts.append(eventDate.formatted(date: .abbreviated, time: .omitted))
        }
        if !assignedReminderIDs.isEmpty {
            parts.append(assignedReminderIDs.count == 1 ? "1 reminder" : "\(assignedReminderIDs.count) reminders")
        }
        return parts.formatted(.list(type: .and, width: .short))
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
                        hasEventDate: $hasEventDate,
                        eventDate: $eventDate,
                        assignedReminderIDs: $assignedReminderIDs,
                        pendingNewReminders: $pendingNewReminders,
                        fillsSuggestions: fillsSuggestions
                    )
                } label: {
                    PrayerTopicEditorNavigationRow(
                        title: "Prayer Plan",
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
                         : "Archive stops this topic from appearing in sessions without marking it answered. Its history is kept.")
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
                target.prayerWeekdays = weekdays.sorted()
                target.eventDate = hasEventDate ? eventDate : nil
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

/// Controls when a topic appears in suggested sessions and which reminders can open it.
private struct PrayerTopicPrayerPlanView: View {
    @Binding var frequency: PrayerFrequency
    @Binding var weekdays: Set<Int>
    @Binding var hasEventDate: Bool
    @Binding var eventDate: Date
    @Binding var assignedReminderIDs: Set<UUID>
    @Binding var pendingNewReminders: [PrayerReminder]
    let fillsSuggestions: Bool
    @State private var reminderStore = PrayerReminderStore.shared
    @State private var editingDraftReminder: PrayerReminder?
    @State private var showsReminderManager = false
    @State private var showsNotificationPermissionAlert = false

    var body: some View {
        Form {
            Section {
                Picker(selection: $frequency.animation()) {
                    // Sections draw a divider between the ongoing and one-time choices.
                    ForEach([PrayerFrequency.ongoing, PrayerFrequency.oneTime], id: \.self) { group in
                        Section {
                            ForEach(group) { frequency in
                                Label(frequency.title, systemImage: frequency.systemImage).tag(frequency)
                            }
                        }
                    }
                } label: {
                    Label("Include in Suggested Sessions", systemImage: "hands.sparkles")
                }
                .pickerStyle(.menu)

                // The other choices already decide when it comes up. Days chosen earlier are
                // kept, so a topic can return to them after a next-session choice.
                if frequency == .rotation {
                    PrayerWeekdayPicker(weekdays: $weekdays)
                }
            } header: {
                Text("Suggested Sessions")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(frequency.explanation)
                    if fillsSuggestions {
                        Label(
                            "With this one, suggested sessions include only your Every Session topics and Every Day lists, so no other topics take their turn.",
                            systemImage: "exclamationmark.circle"
                        )
                        .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                Toggle(isOn: $hasEventDate.animation()) {
                    Label("Add a Date", systemImage: "calendar")
                }
                if hasEventDate {
                    DatePicker("Date", selection: $eventDate, displayedComponents: .date)
                }
            } header: {
                Text("Date")
            } footer: {
                Text(hasEventDate
                     ? "This topic is suggested in the days around this date."
                     : "For something happening on a certain day, such as a surgery or an interview.")
            }

            if !reminderStore.reminders.isEmpty || !pendingNewReminders.isEmpty {
                Section {
                    PrayerTopicReminderAssignments(selectedIDs: $assignedReminderIDs)
                    PrayerTopicDraftReminderAssignments(
                        reminders: pendingNewReminders,
                        selectedIDs: $assignedReminderIDs
                    ) { reminder in
                        editingDraftReminder = reminder
                    }
                } header: {
                    Text("Reminders")
                } footer: {
                    Text("Selected reminders open this prayer topic. Assigning one uses its private selected-topic focus.")
                }
            }

            Section {
                Button("New Reminder…", systemImage: "plus") {
                    editingDraftReminder = PrayerReminder()
                }
                .disabled(!canCreateReminder)

                Button("Manage Reminders", systemImage: "slider.horizontal.3") {
                    showsReminderManager = true
                }
            } footer: {
                if !canCreateReminder {
                    Text("You can have up to \(PrayerReminderStore.maxCount) prayer reminders.")
                } else if reminderStore.reminders.isEmpty && pendingNewReminders.isEmpty {
                    Text("Create a reminder here to automatically assign this topic to it.")
                }
            }
        }
        .navigationTitle("Prayer Plan")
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reminder.displayName)
                        Text(reminderTriggerSummary(reminder))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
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
                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.displayName)
                    Text(reminderTriggerSummary(reminder))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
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
    var title: LocalizedStringKey = "Prioritize on these days"
    var noDaysHint: LocalizedStringKey? = "No set days: comes up in turn."
    var daysHint: LocalizedStringKey? = "Included on these days; may also come up in rotation on other days."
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
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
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
