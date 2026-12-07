import SwiftData
import SwiftUI

/// One nonempty line is one request. Previewing never writes to the store.
nonisolated enum PrayerBulkEntry {
    static func titles(from text: String) -> [String] {
        text.components(separatedBy: .newlines).compactMap { line in
            let title = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty ? nil : title
        }
    }
}

private struct PrayerImportRequest: Identifiable {
    let id = UUID()
    var title: String
}

struct PrayerBulkEntryView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]

    @State private var text = ""
    @State private var listID: String?
    @State private var requests: [PrayerImportRequest] = []
    @State private var showsPreview = false
    @State private var persistenceFailure: PersistenceFailure?

    var body: some View {
        Form {
            Section("Destination") {
                Picker("List", selection: $listID) {
                    if lists.isEmpty {
                        Text("Personal").tag(String?.none)
                    }
                    ForEach(lists) { list in
                        Text(list.name).tag(Optional(list.identifier))
                    }
                }
            }
            if showsPreview {
                Section {
                    ForEach($requests) { $request in
                        TextField("Request", text: $request.title, axis: .vertical)
                    }
                    .onDelete { requests.remove(atOffsets: $0) }
                } header: {
                    Text("Preview · \(requests.count) requests")
                } footer: {
                    Text("Edit or remove topics before saving. Each one comes up on its own when you pray.")
                }
                Button("Back to Pasted Text") { showsPreview = false }
            } else {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 220)
                        .accessibilityLabel("Requests, one per line")
                } header: {
                    Text("One Topic per Line")
                } footer: {
                    Text("Type or paste your requests, each on its own line. Blank lines are ignored. Nothing is saved until you review the preview and tap Save.")
                }
                Button("Preview Requests") {
                    requests = PrayerBulkEntry.titles(from: text).map { PrayerImportRequest(title: $0) }
                    showsPreview = true
                }
                .disabled(PrayerBulkEntry.titles(from: text).isEmpty)
            }
        }
        .navigationTitle("Add Several Topics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if showsPreview {
                    Button("Save", role: .confirm, action: save)
                        .disabled(requests.isEmpty || requests.contains {
                            $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        })
                }
            }
        }
        .onAppear { listID = listID ?? lists.first?.identifier }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func save() {
        let titles = requests.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !titles.isEmpty, titles.allSatisfy({ !$0.isEmpty }) else { return }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                let list: PrayerList
                if let existing = lists.first(where: { $0.identifier == listID }) ?? lists.first {
                    list = existing
                } else {
                    list = PrayerList(name: "Personal")
                    modelContext.insert(list)
                }
                let start = ((list.topics ?? []).map(\.sortOrder).max() ?? -1) + 1
                for (index, title) in titles.enumerated() {
                    let category = PrayerScriptureCatalog.shared.inferredCategory(for: title) ?? .general
                    let topic = PrayerTopic(title: title, category: category, list: list)
                    topic.sortOrder = start + index
                    modelContext.insert(topic)
                }
                try modelContext.save()
            },
            onSuccess: {
                Haptics.success()
                TodayChallengeStore.shared.recordPrayerTopicSaved()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }
}
