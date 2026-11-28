import SwiftData
import SwiftUI

/// Manages prayer lists and their requests, and starts a prayer session.
struct PrayerListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var requests: [PrayerRequest]

    /// Shown in the prayer session, where the session is already open.
    var showsStartButton = true

    @State private var editor: EditorTarget?
    @State private var listNameDraft = ""
    @State private var renamingList: PrayerList?
    @State private var isAddingList = false
    @State private var deletingList: PrayerList?
    @State private var showsSetup = false
    @State private var persistenceFailure: PersistenceFailure?

    /// The request editor to show: a new request (optionally in a list) or an existing one.
    private struct EditorTarget: Identifiable {
        let id = UUID()
        var request: PrayerRequest?
        var list: PrayerList?
    }

    private var activeRequests: [PrayerRequest] { requests.filter { !$0.isAnswered } }
    private var answeredCount: Int { requests.count - activeRequests.count }

    /// Requests whose list hasn't arrived yet from another device, or was lost.
    private var unlistedRequests: [PrayerRequest] {
        activeRequests.filter { $0.list == nil }.sorted(by: PrayerRequest.listOrder)
    }

    private var suggestedCount: Int {
        PrayerSessionBuilder.suggested(from: activeRequests).count
    }

    var body: some View {
        List {
            if requests.isEmpty && lists.isEmpty {
                emptyState
            } else {
                if showsStartButton && !activeRequests.isEmpty {
                    startSection
                }
                ForEach(lists) { list in
                    listSection(list)
                }
                if !unlistedRequests.isEmpty {
                    Section("Other Requests") {
                        ForEach(unlistedRequests) { requestRow($0) }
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
                    Button("New Request", systemImage: "hands.sparkles") {
                        editor = EditorTarget()
                    }
                    Button("New List", systemImage: "list.bullet") {
                        listNameDraft = ""
                        isAddingList = true
                    }
                }
                .accessibilityIdentifier("prayerListAddMenu")
            }
        }
        .sheet(item: $editor) { target in
            NavigationStack {
                PrayerRequestEditorView(request: target.request, list: target.list)
            }
        }
        .sheet(isPresented: $showsSetup, onDismiss: { PrayerSessionPresenter.shared.presentQueued() }) {
            PrayerStudyTimerSetupView(allowsStudy: false) { minutes in
                if let minutes {
                    PrayerSessionLauncher.startTimer(minutes: minutes, kind: .prayer, context: modelContext, deferred: true)
                } else {
                    PrayerSessionLauncher.begin(context: modelContext, deferred: true)
                }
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
            Button("Delete List and Its Requests", role: .destructive, action: deleteList)
        } message: {
            Text("Its requests, including answered ones, are deleted too.")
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
                Button("Add a Request", systemImage: "plus") {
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
            let active = list.activeRequests
            if active.isEmpty {
                Button("Add a Request", systemImage: "plus") {
                    editor = EditorTarget(list: list)
                }
                .foregroundStyle(.secondary)
            }
            ForEach(active) { requestRow($0) }
                .onMove { moveRequests(in: list, from: $0, to: $1) }
        } header: {
            HStack {
                Text(list.name)
                Spacer()
                Menu {
                    Button("Add Request", systemImage: "plus") {
                        editor = EditorTarget(list: list)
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

    private func requestRow(_ request: PrayerRequest) -> some View {
        Button {
            editor = EditorTarget(request: request)
        } label: {
            PrayerRequestRow(request: request)
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .leading) {
            Button("Answered", systemImage: "checkmark") {
                update { request.markAnswered() }
            }
            .tint(.green)
        }
        .swipeActions(edge: .trailing) {
            Button("Delete", systemImage: "trash", role: .destructive) {
                update { modelContext.delete(request) }
            }
            Button(request.isPinned ? "Unpin" : "Pin", systemImage: request.isPinned ? "pin.slash" : "pin") {
                update { request.isPinned.toggle() }
            }
            .tint(.orange)
        }
        .contextMenu {
            Button("Pray for This Now", systemImage: "hands.sparkles") {
                PrayerSessionLauncher.begin(with: request)
            }
            Button(request.isPinned ? "Unpin" : "Pray for Every Session", systemImage: request.isPinned ? "pin.slash" : "pin") {
                update { request.isPinned.toggle() }
            }
            Button("Mark Answered", systemImage: "checkmark.seal") {
                update { request.markAnswered() }
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
                update { modelContext.delete(request) }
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

    private func moveRequests(in list: PrayerList, from source: IndexSet, to destination: Int) {
        var ordered = list.activeRequests
        ordered.move(fromOffsets: source, toOffset: destination)
        update {
            for (index, request) in ordered.enumerated() {
                request.sortOrder = index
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
        update { modelContext.delete(list) }
    }
}

/// A request's title, notes, and markers (pinned, date, category).
struct PrayerRequestRow: View {
    let request: PrayerRequest

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: request.category.systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(request.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                if !request.notes.isEmpty {
                    Text(request.notes)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let eventDate = request.eventDate {
                    Label(eventDate.formatted(date: .abbreviated, time: .omitted), systemImage: "calendar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            if request.isPinned {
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
        filter: #Predicate<PrayerRequest> { $0.answeredAt != nil },
        sort: [SortDescriptor(\PrayerRequest.answeredAt, order: .reverse)]
    )
    private var answered: [PrayerRequest]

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
            ForEach(answered) { request in
                VStack(alignment: .leading, spacing: 4) {
                    Text(request.title)
                        .font(.headline)
                    if let answeredAt = request.answeredAt {
                        Text("Answered \(answeredAt.formatted(date: .long, time: .omitted))")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    if !request.answerNote.isEmpty {
                        Text(request.answerNote)
                            .font(.subheadline)
                    }
                    if let list = request.list {
                        Text(list.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        perform { modelContext.delete(request) }
                    }
                    Button("Still Praying", systemImage: "arrow.uturn.backward") {
                        perform { request.markUnanswered() }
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
