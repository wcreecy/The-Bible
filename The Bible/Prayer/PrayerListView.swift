import SwiftData
import SwiftUI

/// Unsaved quick-add text by list identifier. Text is kept until `clear(for:)`, which callers
/// use only after a successful save, so opening details, cancelling, or a failed save never
/// loses what was typed.
struct PrayerQuickAddDrafts: Equatable {
    private var texts: [String: String] = [:]

    func text(for listID: String) -> String { texts[listID, default: ""] }

    mutating func setText(_ text: String, for listID: String) { texts[listID] = text }

    mutating func clear(for listID: String) { texts[listID] = nil }

    /// The trimmed draft, or nil when it's blank.
    func title(for listID: String) -> String? {
        let title = text(for: listID).trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }
}

/// Manages prayer lists and their topics, and starts a prayer session.
struct PrayerListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    /// Shown in the prayer session, where the session is already open.
    var showsStartButton = true

    @State private var searchText = ""
    @State private var showsBulkEntry = false
    @State private var showsReminders = false
    @State private var editor: EditorTarget?
    @State private var listNameDraft = ""
    @State private var renamingList: PrayerList?
    @State private var isAddingList = false
    @State private var deletingList: PrayerList?
    @State private var deletingTopic: PrayerTopic?
    /// Quick-add text by list identifier.
    @State private var quickAddDrafts = PrayerQuickAddDrafts()
    @FocusState private var quickAddFocus: String?
    @State private var showsSetup = false
    /// Whether the Prepare to Pray row is on screen; while it's scrolled away, the toolbar's
    /// Pray button takes its place.
    @State private var isStartRowVisible = true
    @State private var showsReorderLists = false
    @State private var reorderingList: PrayerList?
    @State private var persistenceFailure: PersistenceFailure?

    /// The topic editor to show: a new topic (optionally in a list) or an existing one.
    private struct EditorTarget: Identifiable {
        let id = UUID()
        var topic: PrayerTopic?
        var list: PrayerList?
        var title = ""
        var quickAddListID: String?
    }

    private var activeTopics: [PrayerTopic] { topics.filter(\.isActive) }
    private var answeredCount: Int { topics.filter(\.isAnswered).count }
    private var archivedCount: Int { topics.filter { $0.isArchived && !$0.isAnswered }.count }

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
                if showsStartButton {
                    startSection
                }
                if !searchText.isEmpty && matching(activeTopics).isEmpty {
                    ContentUnavailableView.search(text: searchText)
                }
                ForEach(visibleLists) { list in
                    listSection(list)
                }
                if !unlistedTopics.isEmpty {
                    Section("Other Topics") {
                        ForEach(matching(unlistedTopics)) { topicRow($0) }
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
                    if archivedCount > 0 {
                        NavigationLink {
                            ArchivedPrayersView()
                        } label: {
                            LabeledContent {
                                Text("\(archivedCount)")
                            } label: {
                                Label("Archived", systemImage: "archivebox")
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search requests, notes, or lists")
        .prayerPrivacyLock()
        .navigationTitle("Prayer List")
        .toolbar {
            if showsStartButton && !(topics.isEmpty && lists.isEmpty) && !isStartRowVisible {
                ToolbarItem(placement: .primaryAction) {
                    // The bar shows it as an indigo circle with the icon, beside +.
                    Button("Pray", systemImage: "hands.sparkles.fill") {
                        Haptics.selection()
                        showsSetup = true
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.indigo)
                    .accessibilityLabel("Prepare to Pray")
                    .accessibilityIdentifier("prayerListToolbarPrayButton")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Menu("Add", systemImage: "plus") {
                    Button("New Topic", systemImage: "hands.sparkles") {
                        editor = EditorTarget()
                    }
                    Button("Paste Multiple Requests", systemImage: "doc.on.clipboard") {
                        showsBulkEntry = true
                    }
                    Button("New List", systemImage: "list.bullet") {
                        listNameDraft = ""
                        isAddingList = true
                    }
                    Button("Prayer Reminders", systemImage: "bell") {
                        showsReminders = true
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
        .sheet(isPresented: $showsBulkEntry) {
            NavigationStack { PrayerBulkEntryView() }
        }
        .sheet(isPresented: $showsReminders) {
            PrayerRemindersSheet()
        }
        .sheet(isPresented: $showsReorderLists) {
            NavigationStack {
                PrayerListOrderView()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $reorderingList) { list in
            NavigationStack {
                PrayerTopicOrderView(list: list)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $editor, onDismiss: { PrayerSessionPresenter.shared.presentQueued() }) { target in
            NavigationStack {
                PrayerTopicEditorView(
                    topic: target.topic,
                    list: target.list,
                    title: target.title,
                    showsPrayNow: showsStartButton,
                    onSaved: {
                        if let id = target.quickAddListID {
                            quickAddDrafts.clear(for: id)
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showsSetup, onDismiss: { PrayerSessionPresenter.shared.presentQueued() }) {
            PrayerStudyTimerSetupView(fixedMode: .guided) { choice in
                PrayerSessionLauncher.startFromSetup(choice, kind: .prayer, context: modelContext)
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
            Text("Its topics are deleted too. Answered and archived prayers are kept.")
        }
        .confirmationDialog(
            "Delete \u{201C}\(deletingTopic?.title ?? "")\u{201D}?",
            isPresented: Binding(
                get: { deletingTopic != nil },
                set: { if !$0 { deletingTopic = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete Topic", role: .destructive) {
                guard let topic = deletingTopic else { return }
                update { modelContext.delete(topic) }
            }
            Button("Archive Instead") {
                guard let topic = deletingTopic else { return }
                update { topic.archive() }
            }
        } message: {
            Text("Its prayer history is deleted too. Archiving stops it coming up and keeps its history.")
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func matching(_ candidates: [PrayerTopic]) -> [PrayerTopic] {
        guard !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return candidates }
        return candidates.filter {
            $0.title.localizedStandardContains(searchText)
                || $0.notes.localizedStandardContains(searchText)
                || ($0.list?.name.localizedStandardContains(searchText) ?? false)
        }
    }

    private var visibleLists: [PrayerList] {
        searchText.isEmpty ? lists : lists.filter { !matching($0.activeTopics).isEmpty }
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
                Text("Add the people and things you want to pray for. Each time you pray, the app picks a few of your topics so every one gets its turn, and walks you through them one at a time, each with a verse. You can always choose your own.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if showsStartButton {
                    Button("Try a Starter Prayer") { showsSetup = true }
                        .buttonStyle(.bordered)
                }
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

    /// Under Prepare to Pray: how many topics the next session suggests and what setup is
    /// for, or, with lists but no topics yet, the starter prayer that setup will offer.
    private var startCaption: String {
        switch suggestedCount {
        case 0: "Try a starter prayer, or add topics below"
        default: "\(suggestedCount) suggested · choose topics and time"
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
                        Text("Prepare to Pray")
                            .font(.headline)
                        Text(startCaption)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(.white)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("prayerListStartButton")
            // Mostly scrolled away counts as gone, so the toolbar button is there before the
            // row is entirely out of reach.
            .onScrollVisibilityChange(threshold: 0.5) { isVisible in
                withAnimation(.snappy) { isStartRowVisible = isVisible }
            }
            // Indigo, like Home's Guided Prayer card and its Begin button: the app's "pray now".
            // The light-mode shade in both modes; dark mode's lighter indigo is too pale for
            // white text.
            .listRowBackground(Color.indigo.environment(\.colorScheme, .light))
        } footer: {
            if PrayerSessionBuilder.alwaysSuggestedFillsSession(activeTopics) {
                Text("Your suggestions now hold only topics set to Every Time I Pray and lists set to every topic, so no others get a turn. Turn Every Time I Pray off for some to bring the rest back.")
                    .accessibilityIdentifier("prayerListCrowdedNotice")
            }
        }
    }

    private func listSection(_ list: PrayerList) -> some View {
        Section {
            let active = matching(list.activeTopics)
            // The handle shows only where a drag can move something.
            let canReorder = searchText.isEmpty && active.count > 1
            ForEach(active) { topicRow($0, showsDragHandle: canReorder) }
                .onMove { moveTopics(in: list, from: $0, to: $1) }
                .moveDisabled(!searchText.isEmpty)
            if searchText.isEmpty {
                quickAddRow(for: list)
                    .moveDisabled(true)
            }
        } header: {
            HStack {
                Text("\(list.name) (\(list.activeTopics.count))")
                    .accessibilityLabel("\(list.name), \(list.activeTopics.count == 1 ? "1 topic" : "\(list.activeTopics.count) topics")")
                if list.suggestion != .fewEachDay {
                    Image(systemName: list.suggestion.systemImage)
                        .accessibilityLabel(list.suggestion.title)
                }
                Spacer()
                Menu {
                    Button("Add Topic", systemImage: "plus") {
                        editor = EditorTarget(list: list)
                    }
                    Picker(selection: Binding(
                        get: { list.suggestion },
                        set: { newValue in update { list.suggestion = newValue } }
                    )) {
                        ForEach(PrayerListSuggestion.allCases) { suggestion in
                            Label(suggestion.title, systemImage: suggestion.systemImage).tag(suggestion)
                        }
                    } label: {
                        Label("When to Pray", systemImage: "sparkles")
                    }
                    .pickerStyle(.menu)
                    if list.activeTopics.count > 1 {
                        Button("Reorder Topics", systemImage: "arrow.up.arrow.down") {
                            reorderingList = list
                        }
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

    /// - Parameter showsDragHandle: Shows the reorder handle, a hint that the row can be held
    ///   and dragged. The whole row drags; the handle is only the sign of it.
    private func topicRow(_ topic: PrayerTopic, showsDragHandle: Bool = false) -> some View {
        Button {
            editor = EditorTarget(topic: topic)
        } label: {
            HStack(spacing: 12) {
                PrayerTopicRow(topic: topic)
                if showsDragHandle {
                    Image(systemName: "line.3.horizontal")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.tertiary)
                        // VoiceOver reorders with "Reorder Topics" in the list's menu.
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            // The first action is the full swipe; praying now is the safe one to land on.
            if showsStartButton {
                Button("Pray", systemImage: "hands.sparkles") {
                    PrayerSessionLauncher.begin(with: topic)
                }
                .tint(.indigo)
            }
            nextTimeSwipeButton(for: topic)
                .tint(.teal)
            Button("Answered", systemImage: "checkmark") {
                update { topic.markAnswered() }
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing) {
            // Pin comes first so a full swipe can't delete; Delete asks first. No destructive
            // role, which would remove the row before the person confirms.
            Button(topic.isPinned ? "Not Every Time" : "Every Time", systemImage: topic.isPinned ? "pin.slash" : "pin") {
                update { topic.frequency = topic.isPinned ? .rotation : .everySession }
            }
            .tint(.orange)
            Button("Archive", systemImage: "archivebox") {
                update { topic.archive() }
            }
            .tint(.gray)
            Button("Delete", systemImage: "trash") {
                deletingTopic = topic
            }
            .tint(.red)
        }
        .contextMenu {
            if showsStartButton {
                Button("Pray for This Now", systemImage: "hands.sparkles") {
                    PrayerSessionLauncher.begin(with: topic)
                }
            }
            // The same switches as the editor: a checkmark when on, and turning one off goes
            // back to coming up on its own.
            frequencyToggle(.everySession, for: topic)
            frequencyToggle(.nextSession, for: topic)
            frequencyToggle(.once, for: topic)
            Button("Mark Answered", systemImage: "checkmark.seal") {
                update { topic.markAnswered() }
            }
            Button("Archive", systemImage: "archivebox") {
                update { topic.archive() }
            }
            if topic.isSkipped() {
                Button("Include Today", systemImage: "arrow.uturn.backward") {
                    update { topic.skippedUntil = nil }
                }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                deletingTopic = topic
            }
        }
    }

    /// Marks the topic for the next time you pray, or takes the mark off. Topics set to Every
    /// Time I Pray or to archive after praying are in the next time already.
    @ViewBuilder
    private func nextTimeSwipeButton(for topic: PrayerTopic) -> some View {
        if topic.frequency == .rotation || topic.frequency == .nextSession {
            Button(
                topic.isForNextSession ? "Not Next Time" : "Next Time",
                systemImage: topic.isForNextSession ? "bookmark.slash" : "bookmark"
            ) {
                update { topic.frequency = topic.isForNextSession ? .rotation : .nextSession }
            }
        }
    }

    /// A checkmarked menu item for one When to Pray choice. On, it replaces the topic's other
    /// choice; off, the topic comes up on its own again.
    private func frequencyToggle(_ value: PrayerFrequency, for topic: PrayerTopic) -> some View {
        Toggle(value.title, systemImage: value.systemImage, isOn: Binding(
            get: { topic.frequency == value },
            set: { isOn in update { topic.frequency = isOn ? value : .rotation } }
        ))
    }

    /// Type a topic and press Return to add it to `list`; the field stays ready for the next.
    private func quickAddRow(for list: PrayerList) -> some View {
        let draft = Binding(
            get: { quickAddDrafts.text(for: list.identifier) },
            set: { quickAddDrafts.setText($0, for: list.identifier) }
        )
        let hasDraft = quickAddDrafts.title(for: list.identifier) != nil
        return HStack(spacing: 12) {
            Image(systemName: "plus")
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)
            TextField("Add a topic", text: draft)
                .focused($quickAddFocus, equals: list.identifier)
                .submitLabel(.done)
                .onSubmit { quickAdd(to: list) }
                .accessibilityIdentifier("prayerListAddTopic-\(list.name)")
            if hasDraft {
                Button("Add Details", systemImage: "square.and.pencil") {
                    editor = EditorTarget(list: list, title: draft.wrappedValue, quickAddListID: list.identifier)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            } else {
                Button("More Options", systemImage: "ellipsis.circle") {
                    editor = EditorTarget(list: list)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Changes

    private func update(onSuccess: @escaping () -> Void = {}, _ change: @escaping () -> Void) {
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                change()
                try modelContext.save()
            },
            onSuccess: {
                Haptics.selection()
                onSuccess()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Adds the quick-add text as a topic, with the category its words suggest.
    private func quickAdd(to list: PrayerList) {
        guard let title = quickAddDrafts.title(for: list.identifier) else {
            quickAddFocus = nil
            return
        }
        let category = PrayerScriptureCatalog.shared.inferredCategory(for: title) ?? .general
        let sortOrder = ((list.topics ?? []).map(\.sortOrder).max() ?? -1) + 1
        update(onSuccess: {
            quickAddDrafts.clear(for: list.identifier)
            quickAddFocus = list.identifier
        }) {
            let topic = PrayerTopic(title: title, category: category, list: list)
            topic.sortOrder = sortOrder
            modelContext.insert(topic)
        }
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
        for topic in list.topics ?? [] {
            if !topic.isActive {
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
                   let days = PrayerWeekdayPicker.summary(of: topic.prayerWeekdays) {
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
            perform { modelContext.delete(topic) }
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
            perform { modelContext.delete(topic) }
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
