import SwiftData
import SwiftUI

/// Home's Recent Notes card: the notes edited most recently, each opening in its editor, so a
/// note in progress is as easy to return to as a chapter.
///
/// Verse notes count only when they have a title or text; a highlight on its own isn't a note.
struct RecentNotesHomeCard: View {
    /// How many notes the card lists.
    static let noteLimit = 3

    @Query(Self.verseNotesDescriptor) private var verseNotes: [VerseNote]
    @Query(Self.userNotesDescriptor) private var userNotes: [UserNote]

    @State private var editingItem: NotesListItem?
    @State private var isEditing = false
    @State private var isCreatingNote = false

    private static var verseNotesDescriptor: FetchDescriptor<VerseNote> {
        var descriptor = FetchDescriptor<VerseNote>(
            predicate: #Predicate { !$0.content.isEmpty || !$0.title.isEmpty },
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        descriptor.fetchLimit = noteLimit
        return descriptor
    }

    private static var userNotesDescriptor: FetchDescriptor<UserNote> {
        var descriptor = FetchDescriptor<UserNote>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = noteLimit
        return descriptor
    }

    /// Both kinds of note together, newest first.
    private var recentItems: [NotesListItem] {
        let items = verseNotes.map(NotesListItem.scripture) + userNotes.map(NotesListItem.user)
        return Array(
            items
                .sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
                .prefix(Self.noteLimit)
        )
    }

    var body: some View {
        let items = recentItems

        HeroCard(
            title: HomeCardID.recentNotes.title,
            icon: HomeCardID.recentNotes.systemImage,
            tint: .yellow,
            trailingAccessory: {
                if !items.isEmpty {
                    Button("View All", action: openNotes)
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.glass)
                        .accessibilityLabel("View all notes")
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                if items.isEmpty {
                    Text("Write about what you read, a sermon, or anything on your heart. Your latest notes appear here.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        RecentNoteRow(item: item) {
                            Haptics.selection()
                            editingItem = item
                            isEditing = true
                        }
                    }
                }

                Button {
                    Haptics.selection()
                    isCreatingNote = true
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.glass)
                .controlSize(.small)
                .accessibilityIdentifier("homeRecentNotesNewNote")
            }
        }
        .modifier(NoteEditorCover(isPresented: $isEditing, item: editingItem))
        .fullScreenCover(isPresented: $isCreatingNote) {
            NavigationStack {
                UserNoteEditorView(existingNote: nil, defaultCategory: .personal)
            }
        }
    }

    private func openNotes() {
        Haptics.selection()
        AppRouter.shared.open(.notes)
    }
}

/// One note: its title, then its passage or first line, and when it was last edited.
private struct RecentNoteRow: View {
    let item: NotesListItem
    let action: () -> Void

    private var detail: String? {
        if let passage = item.rowPassage { return passage }
        return item.preview.isEmpty ? nil : item.preview
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: item.smartKindSystemImage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 22)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if let updatedAt = item.updatedAt {
                    Text(updatedAt, format: .relative(presentation: .named))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the note to edit")
    }
}

#Preview("Recent notes") {
    let container = try! ModelContainer(
        for: VerseNote.self, UserNote.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    let sermon = UserNote()
    sermon.title = "Sunday: The Good Shepherd"
    sermon.passageReference = "John 10:1-18"
    sermon.categoryRawValue = NoteCategory.sermon.rawValue
    container.mainContext.insert(sermon)
    let verseNote = VerseNote(
        bookName: "Psalms", chapterNumber: 23, verseNumber: 1,
        verseText: "The LORD is my shepherd; I shall not want.",
        content: "He provides before I know I need it."
    )
    verseNote.updatedAt = .now.addingTimeInterval(-86_400)
    container.mainContext.insert(verseNote)

    return ScrollView {
        RecentNotesHomeCard()
            .padding()
    }
    .modelContainer(container)
}

#Preview("No notes yet") {
    ScrollView {
        RecentNotesHomeCard()
            .padding()
    }
    .modelContainer(for: [VerseNote.self, UserNote.self], inMemory: true)
}
