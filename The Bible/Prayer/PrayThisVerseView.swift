import SwiftData
import SwiftUI

/// Adds a verse to a prayer topic, or starts a new topic with it, from a verse menu.
struct PrayThisVerseView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    let verse: VerseActionReference

    @State private var showsNewTopic = false
    /// The number of topics when the editor opened, to tell whether one was saved.
    @State private var topicCountBeforeNew = 0
    @State private var persistenceFailure: PersistenceFailure?

    private var reference: String {
        "\(verse.bookName) \(verse.chapterNumber):\(verse.verseNumber)"
    }

    private var unlisted: [PrayerTopic] {
        topics.filter { $0.list == nil && $0.isActive }.sorted(by: PrayerTopic.listOrder)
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
                Button("New Topic with This Verse", systemImage: "plus") {
                    topicCountBeforeNew = topics.count
                    showsNewTopic = true
                }
            }

            ForEach(lists) { list in
                let active = list.activeTopics
                if !active.isEmpty {
                    Section(list.name) {
                        ForEach(active) { row($0) }
                    }
                }
            }
            if !unlisted.isEmpty {
                Section("Other Topics") {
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
        .sheet(isPresented: $showsNewTopic, onDismiss: dismissIfAdded) {
            NavigationStack {
                PrayerTopicEditorView(verseReference: reference)
            }
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
        .prayerPrivacyLock()
    }

    private func row(_ topic: PrayerTopic) -> some View {
        let hasVerse = topic.verseReferences.contains(reference)
        return Button {
            attach(to: topic)
        } label: {
            HStack {
                PrayerTopicRow(topic: topic)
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

    private func attach(to topic: PrayerTopic) {
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                topic.verseReferences.append(reference)
                topic.updatedAt = Date()
                try modelContext.save()
            },
            onSuccess: {
                Haptics.success()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Closes once the new topic is saved; stays if it was cancelled.
    private func dismissIfAdded() {
        if topics.count > topicCountBeforeNew {
            dismiss()
        }
    }
}
