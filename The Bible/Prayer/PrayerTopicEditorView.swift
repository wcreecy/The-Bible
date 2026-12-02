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
