import SwiftData
import SwiftUI

/// Adds a verse to a prayer request, or starts a new request with it, from a verse menu.
struct PrayThisVerseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var requests: [PrayerRequest]

    let verse: VerseActionReference

    @State private var showsNewRequest = false
    @State private var persistenceFailure: PersistenceFailure?

    private var reference: String {
        "\(verse.bookName) \(verse.chapterNumber):\(verse.verseNumber)"
    }

    private var unlisted: [PrayerRequest] {
        requests.filter { $0.list == nil && !$0.isAnswered }.sorted(by: PrayerRequest.listOrder)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\u{201C}\(verse.verseText)\u{201D}")
                        .font(.callout.italic())
                        .lineLimit(4)
                    Text(reference)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Button("New Request with This Verse", systemImage: "plus") {
                    showsNewRequest = true
                }
            }

            ForEach(lists) { list in
                let active = list.activeRequests
                if !active.isEmpty {
                    Section(list.name) {
                        ForEach(active) { row($0) }
                    }
                }
            }
            if !unlisted.isEmpty {
                Section("Other Requests") {
                    ForEach(unlisted) { row($0) }
                }
            }
        }
        .navigationTitle("Pray This Verse")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
        }
        .sheet(isPresented: $showsNewRequest, onDismiss: dismissIfAdded) {
            NavigationStack {
                PrayerRequestEditorView(verseReference: reference)
            }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
    }

    private func row(_ request: PrayerRequest) -> some View {
        let hasVerse = request.verseReferences.contains(reference)
        return Button {
            attach(to: request)
        } label: {
            HStack {
                PrayerRequestRow(request: request)
                if hasVerse {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel("Already has this verse")
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(hasVerse)
    }

    private func attach(to request: PrayerRequest) {
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                request.verseReferences.append(reference)
                request.updatedAt = Date()
                try modelContext.save()
            },
            onSuccess: {
                Haptics.success()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Closes once the new request is saved; stays if it was cancelled.
    private func dismissIfAdded() {
        if requests.contains(where: { $0.verseReferences.contains(reference) && ($0.createdAt ?? .distantPast) > Date().addingTimeInterval(-600) }) {
            dismiss()
        }
    }
}
