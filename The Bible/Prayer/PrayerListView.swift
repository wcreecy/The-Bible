import SwiftData
import SwiftUI

/// Manages prayer lists and their topics, and starts a prayer session.
struct PrayerListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    /// Shown in the prayer session, where the session is already open.
    var showsStartButton = true

    @State private var editor: EditorTarget?
    @State private var listNameDraft = ""
    @State private var renamingList: PrayerList?
    @State private var isAddingList = false
    @State private var deletingList: PrayerList?
    @State private var showsSetup = false
    @State private var showsReorderLists = false
    @State private var persistenceFailure: PersistenceFailure?

    /// The topic editor to show: a new topic (optionally in a list) or an existing one.
    private struct EditorTarget: Identifiable {
        let id = UUID()
        var topic: PrayerTopic?
        var list: PrayerList?
    }

    private var activeTopics: [PrayerTopic] { topics.filter { !$0.isAnswered } }
    private var answeredCount: Int { topics.count - activeTopics.count }

    /// Topics whose list hasn't arrived yet from another device, or was lost.
    private var unlistedTopics: [PrayerTopic] {
        activeTopics.filter { $0.list == nil }.sorted(by: PrayerTopic.listOrder)
    }

    private var suggestedCount: Int {
        PrayerSessionBuilder.suggested(from: activeTopics).count
    }

    var body: some View {
        List {
            if topics.isEmpty && lists.isEmpty {
                emptyState
            } else {
                if showsStartButton && !activeTopics.isEmpty {
                    startSection
                }
                ForEach(lists) { list in
                    listSection(list)
                }
                if !unlistedTopics.isEmpty {
                    Section("Other Topics") {
                        ForEach(unlistedTopics) { topicRow($0) }
                    }
                }
                Section {
                    NavigationLink {
                        AnsweredPrayersView()
                    } label: {
                        LabeledContent {
                            Text("\(answeredCount)")
                        } label: {
                            Label("Answered Prayers", systemImage: "checkmark.seal")
                        }
                    }
                }
            }
        }
        .navigationTitle("Prayer List")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("New Topic", systemImage: "hands.sparkles") {
                        editor = EditorTarget()
                    }
                    Button("New List", systemImage: "list.bullet") {
                        listNameDraft = ""
                        isAddingList = true
                    }
                    if lists.count > 1 {
                        Button("Reorder Lists", systemImage: "arrow.up.arrow.down") {
                            showsReorderLists = true
                        }
                    }
                }
                .accessibilityIdentifier("prayerListAddMenu")
            }
        }
        .sheet(isPresented: $showsReorderLists) {
            NavigationStack {
                PrayerListOrderView()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $editor) { target in
            NavigationStack {
                PrayerTopicEditorView(topic: target.topic, list: target.list)
            }
        }
        .sheet(isPresented: $showsSetup, onDismiss: { PrayerSessionPresenter.shared.presentQueued() }) {
            PrayerStudyTimerSetupView(allowsStudy: false) { minutes in
                PrayerSessionLauncher.startFromSetup(minutes: minutes, kind: .prayer, context: modelContext)
            }
            .presentationDetents([.large])
        }
        .alert("New List", isPresented: $isAddingList) {
            TextField("Name", text: $listNameDraft)
            Button("Add", action: addList)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename List", isPresented: Binding(
            get: { renamingList != nil },
            set: { if !$0 { renamingList = nil } }
        )) {
            TextField("Name", text: $listNameDraft)
            Button("Save", action: renameList)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete \u{201C}\(deletingList?.name ?? "")\u{201D}?",
            isPresented: Binding(
                get: { deletingList != nil },
                set: { if !$0 { deletingList = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete List and Its Topics", role: .destructive, action: deleteList)
        } message: {
            Text("Its topics are deleted too. Answered prayers stay in Answered Prayers.")
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    // MARK: Sections

    private var emptyState: some View {
        Section {
            VStack(spacing: 16) {
                Image(systemName: "hands.sparkles")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("Your Prayer List")
                    .font(.title3.bold())
                Text("Add the people and things you want to pray for. When you start a prayer timer, you can pray through them one at a time, each with a verse.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Add a Topic", systemImage: "plus") {
                    editor = EditorTarget()
                }
                .buttonStyle(.borderedProminent)
                Button("Start with Family, Friends, Church, and Personal Lists") {
                    addStarterLists()
                }
                .font(.footnote)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 24)
        }
    }

    private var startSection: some View {
        Section {
            Button {
                Haptics.selection()
                showsSetup = true
            } label: {
                HStack {
                    Image(systemName: "hands.sparkles.fill")
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Start Praying")
                            .font(.headline)
                        Text(suggestedCount == 1 ? "1 suggested for today" : "\(suggestedCount) suggested for today")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("prayerListStartButton")
        }
    }

    private func listSection(_ list: PrayerList) -> some View {
        Section {
            let active = list.activeTopics
            ForEach(active) { topicRow($0) }
                .onMove { moveTopics(in: list, from: $0, to: $1) }
            Button("Add Topic", systemImage: "plus") {
                editor = EditorTarget(list: list)
            }
            .foregroundStyle(.secondary)
            .moveDisabled(true)
            .accessibilityIdentifier("prayerListAddTopic-\(list.name)")
        } header: {
            HStack {
                Text("\(list.name) (\(list.activeTopics.count))")
                    .accessibilityLabel("\(list.name), \(list.activeTopics.count == 1 ? "1 topic" : "\(list.activeTopics.count) topics")")
                Spacer()
                Menu {
                    Button("Add Topic", systemImage: "plus") {
                        editor = EditorTarget(list: list)
                    }
                    if lists.count > 1 {
                        Button("Reorder Lists", systemImage: "arrow.up.arrow.down") {
                            showsReorderLists = true
                        }
                    }
                    Button("Rename", systemImage: "pencil") {
                        listNameDraft = list.name
                        renamingList = list
                    }
                    Button("Delete List", systemImage: "trash", role: .destructive) {
                        deletingList = list
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .imageScale(.large)
                }
                .accessibilityLabel("\(list.name) options")
            }
        }
    }

    private func topicRow(_ topic: PrayerTopic) -> some View {
        Button {
            editor = EditorTarget(topic: topic)
        } label: {
            PrayerTopicRow(topic: topic)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button("Answered", systemImage: "checkmark") {
                update { topic.markAnswered() }
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                update { modelContext.delete(topic) }
            }
            Button(topic.isPinned ? "Unpin" : "Pin", systemImage: topic.isPinned ? "pin.slash" : "pin") {
                update { topic.isPinned.toggle() }
            }
            .tint(.orange)
        }
        .contextMenu {
            if showsStartButton {
                Button("Pray for This Now", systemImage: "hands.sparkles") {
                    PrayerSessionLauncher.begin(with: topic)
                }
            }
            Button(topic.isPinned ? "Unpin" : "Pray for Every Session", systemImage: topic.isPinned ? "pin.slash" : "pin") {
                update { topic.isPinned.toggle() }
            }
            Button("Mark Answered", systemImage: "checkmark.seal") {
                update { topic.markAnswered() }
            }
            if topic.isSkipped() {
                Button("Include Today", systemImage: "arrow.uturn.backward") {
                    update { topic.skippedUntil = nil }
                }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                update { modelContext.delete(topic) }
            }
        }
    }

    // MARK: Changes

    private func update(_ change: @escaping () -> Void) {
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

    private func moveTopics(in list: PrayerList, from source: IndexSet, to destination: Int) {
        var ordered = list.activeTopics
        ordered.move(fromOffsets: source, toOffset: destination)
        update {
            for (index, topic) in ordered.enumerated() {
                topic.sortOrder = index
            }
        }
    }

    private func addList() {
        let name = listNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let sortOrder = (lists.map(\.sortOrder).max() ?? -1) + 1
        update { modelContext.insert(PrayerList(name: name, sortOrder: sortOrder)) }
    }

    private func addStarterLists() {
        update {
            for (index, name) in ["Family", "Friends", "Church", "Personal"].enumerated() {
                modelContext.insert(PrayerList(name: name, sortOrder: index))
            }
        }
    }

    private func renameList() {
        let name = listNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let list = renamingList, !name.isEmpty else { return }
        update { list.name = name }
    }

    private func deleteList() {
        guard let list = deletingList else { return }
        update { PrayerListDeletion.delete(list, in: modelContext) }
    }
}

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

/// Deletes a list and its active topics. Answered topics are kept, out of any list, so the
/// Answered Prayers journal never loses them.
enum PrayerListDeletion {
    static func delete(_ list: PrayerList, in context: ModelContext) {
        for topic in list.topics ?? [] {
            if topic.isAnswered {
                topic.list = nil
            } else {
                context.delete(topic)
            }
        }
        context.delete(list)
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
                    Text(topic.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let eventDate = topic.eventDate {
                    Label(eventDate.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if topic.isSkipped() {
                    Label("Skipped today", systemImage: "moon.zzz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if topic.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Prayed for every session")
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Answered prayers, newest first.
struct AnsweredPrayersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(
        filter: #Predicate<PrayerTopic> { $0.answeredAt != nil },
        sort: [SortDescriptor(\PrayerTopic.answeredAt, order: .reverse)]
    )
    private var answered: [PrayerTopic]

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
                    }
                    if let list = topic.list {
                        Text(list.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        perform { modelContext.delete(topic) }
                    }
                    Button("Still Praying", systemImage: "arrow.uturn.backward") {
                        perform { topic.markUnanswered() }
                    }
                    .tint(.blue)
                }
            }
        }
        .navigationTitle("Answered Prayers")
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
