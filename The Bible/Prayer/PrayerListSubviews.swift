import SwiftData
import SwiftUI

/// Drag to reorder the prayer lists; the order is the one the Prayer List screen shows.
struct PrayerListOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]

    @State private var persistenceFailure: PersistenceFailure?

    var body: some View {
        List {
            ForEach(Array(lists.enumerated()), id: \.element.persistentModelID) { index, list in
                let count = list.activeTopics.count
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(list.name)
                        Text(count == 1 ? "1 topic" : "\(count) topics")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(index + 1), \(list.name), \(count == 1 ? "1 topic" : "\(count) topics")")
            }
            .onMove(perform: move)
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Reorder Lists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = lists
        ordered.move(fromOffsets: source, toOffset: destination)
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                // Numbering every list also repairs lists that share a position.
                for (index, list) in ordered.enumerated() {
                    list.sortOrder = index
                }
                try modelContext.save()
            },
            onSuccess: { Haptics.selection() },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

/// Drag to reorder one list's topics; prayer sessions pray through them in this order.
struct PrayerTopicOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let list: PrayerList

    @State private var persistenceFailure: PersistenceFailure?

    var body: some View {
        let topics = list.activeTopics
        List {
            ForEach(Array(topics.enumerated()), id: \.element.persistentModelID) { index, topic in
                HStack(spacing: 12) {
                    Text("\(index + 1)")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(minWidth: 24)
                    Text(topic.title)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(index + 1), \(topic.title)")
            }
            .onMove(perform: move)
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Reorder \(list.name)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = list.activeTopics
        ordered.move(fromOffsets: source, toOffset: destination)
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                // Numbering every topic also repairs topics that share a position.
                for (index, topic) in ordered.enumerated() {
                    topic.sortOrder = index
                }
                try modelContext.save()
            },
            onSuccess: { Haptics.selection() },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

/// Deletes a list and its active topics. Answered and archived topics are kept, out of any
/// list, so their history is never lost.
enum PrayerListDeletion {
    static func delete(_ list: PrayerList, in context: ModelContext) {
        var deleted: Set<String> = []
        for topic in list.topics ?? [] {
            if !topic.isActive {
                topic.list = nil
            } else {
                deleted.insert(topic.identifier)
                context.delete(topic)
            }
        }
        PrayerReminderStore.shared.forget(topicIDs: deleted)
        context.delete(list)
    }
}

/// Deletes a topic, and takes it out of any reminders that chose it.
enum PrayerTopicDeletion {
    static func delete(_ topic: PrayerTopic, in context: ModelContext) {
        PrayerReminderStore.shared.forget(topicIDs: [topic.identifier])
        context.delete(topic)
    }
}

/// A topic's title, notes, and markers (pinned, date, category).
struct PrayerTopicRow: View {
    let topic: PrayerTopic

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: topic.category.systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(topic.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if !topic.notes.isEmpty {
                    // One line, with the prayer points run together so it previews more than
                    // the first; the full notes are in the editor.
                    Text(PrayerBulkEntry.titles(from: topic.notes).joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if let eventDate = topic.eventDate {
                    let date = eventDate.formatted(date: .abbreviated, time: .omitted)
                    Label(topic.archivesAfterEventDate ? "\(date), then archive" : date, systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if topic.isSkipped() {
                    Label("Skipped today", systemImage: "moon.zzz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if topic.archivesWhenPrayed && !topic.isPinned {
                    Label("Next time, then archive", systemImage: "1.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.teal)
                } else if topic.isForNextSession && !topic.isPinned {
                    Label("Next time I pray", systemImage: "bookmark.fill")
                        .font(.caption)
                        .foregroundStyle(.teal)
                } else if topic.isOnlyWhenTriggered {
                    Label("Kept out of suggestions", systemImage: "hand.tap")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // Every choice but Every Time I Pray uses its days, kept-out topics included.
                if topic.frequency != .everySession,
                   let days = topic.prayerDaysSummary {
                    Label(days, systemImage: "repeat")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if topic.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Every time you pray")
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Answered prayers, newest first. Tap one to edit it, such as to add to how it was answered.
struct AnsweredPrayersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<PrayerTopic> { $0.answeredAt != nil },
        sort: [SortDescriptor(\PrayerTopic.answeredAt, order: .reverse)]
    )
    private var answered: [PrayerTopic]

    @State private var editing: PrayerTopic?
    @State private var deleting: PrayerTopic?
    @State private var persistenceFailure: PersistenceFailure?

    var body: some View {
        List {
            if answered.isEmpty {
                ContentUnavailableView(
                    "No Answered Prayers Yet",
                    systemImage: "checkmark.seal",
                    description: Text("When God answers a prayer, mark it answered to remember what He has done.")
                )
                .listRowBackground(Color.clear)
            }
            ForEach(answered) { topic in
                Button {
                    editing = topic
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(topic.title)
                            .font(.headline)
                        if let answeredAt = topic.answeredAt {
                            Text("Answered \(answeredAt.formatted(date: .long, time: .omitted))")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                        if !topic.answerNote.isEmpty {
                            Text(topic.answerNote)
                                .font(.subheadline)
                        } else {
                            Text("Add how it was answered")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        if let list = topic.list {
                            Text(list.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Still Praying comes first, so a full swipe can't delete.
                .swipeActions {
                    Button("Still Praying", systemImage: "arrow.uturn.backward") {
                        perform { topic.markUnanswered() }
                    }
                    .tint(.blue)
                    Button("Delete", systemImage: "trash") {
                        deleting = topic
                    }
                    .tint(.red)
                }
            }
        }
        .navigationTitle("Answered Prayers")
        .sheet(item: $editing) { topic in
            NavigationStack {
                PrayerTopicEditorView(topic: topic)
            }
        }
        .confirmDeletingTopic($deleting, message: "It's removed from Answered Prayers for good.") { topic in
            perform { PrayerTopicDeletion.delete(topic, in: modelContext) }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func perform(_ change: @escaping () -> Void) {
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                change()
                try modelContext.save()
            },
            onSuccess: { Haptics.selection() },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

/// Topics the person stopped praying for without marking them answered, newest first.
struct ArchivedPrayersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<PrayerTopic> { $0.archivedAt != nil },
        sort: [SortDescriptor(\PrayerTopic.archivedAt, order: .reverse)]
    )
    private var archivedAndAnswered: [PrayerTopic]

    /// Answering a topic clears its archive date; this also covers one answered on another
    /// device before that change synced.
    private var archived: [PrayerTopic] { archivedAndAnswered.filter { !$0.isAnswered } }

    @State private var editing: PrayerTopic?
    @State private var deleting: PrayerTopic?
    @State private var persistenceFailure: PersistenceFailure?

    var body: some View {
        List {
            if archived.isEmpty {
                ContentUnavailableView(
                    "No Archived Topics",
                    systemImage: "archivebox",
                    description: Text("Archive a topic to stop praying for it while keeping its history.")
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(archived) { topic in
                        row(topic)
                    }
                } footer: {
                    Text("Archived topics don't come up in prayer. Swipe to pray for one again.")
                }
            }
        }
        .navigationTitle("Archived")
        .sheet(item: $editing) { topic in
            NavigationStack {
                PrayerTopicEditorView(topic: topic)
            }
        }
        .confirmDeletingTopic($deleting, message: "Its prayer history is deleted too.") { topic in
            perform { PrayerTopicDeletion.delete(topic, in: modelContext) }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func row(_ topic: PrayerTopic) -> some View {
        Button {
            editing = topic
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                PrayerTopicRow(topic: topic)
                if let archivedAt = topic.archivedAt {
                    Text("Archived \(archivedAt.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        // Lines up with the title, past the row's icon.
                        .padding(.leading, 36)
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button("Pray Again", systemImage: "arrow.uturn.backward") {
                perform { topic.unarchive() }
            }
            .tint(.blue)
            Button("Delete", systemImage: "trash") {
                deleting = topic
            }
            .tint(.red)
        }
    }

    private func perform(_ change: @escaping () -> Void) {
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                change()
                try modelContext.save()
            },
            onSuccess: { Haptics.selection() },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

private extension View {
    /// Asks before deleting `topic`, for swipe and menu deletes that would otherwise be instant.
    func confirmDeletingTopic(
        _ topic: Binding<PrayerTopic?>,
        message: String,
        delete: @escaping (PrayerTopic) -> Void
    ) -> some View {
        confirmationDialog(
            "Delete \u{201C}\(topic.wrappedValue?.title ?? "")\u{201D}?",
            isPresented: Binding(
                get: { topic.wrappedValue != nil },
                set: { if !$0 { topic.wrappedValue = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Topic", role: .destructive) {
                if let target = topic.wrappedValue { delete(target) }
            }
        } message: {
            Text(message)
        }
    }
}
