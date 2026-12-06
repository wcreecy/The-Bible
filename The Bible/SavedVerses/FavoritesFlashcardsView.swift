import SwiftData
import SwiftUI

/// Memorize favorite verses as flashcards: choose how to practice, work through a deck, then
/// see how it went. Each verse keeps a schedule (`FlashcardScheduler`), so verses you know
/// come back less often and the ones you miss come back the next day.
struct FavoritesFlashcardsView: View {
    private enum Phase: Equatable {
        case setup
        case practice
        case summary
    }

    @Query(sort: \Favorite.createdAt, order: .reverse) private var favorites: [Favorite]
    @Environment(\.modelContext) private var modelContext

    @AppStorage(AppStorageKey.flashcardsMode) private var mode: FlashcardMode = .verse
    @AppStorage(AppStorageKey.flashcardsWordsHidden) private var wordsHidden: FlashcardWordsHidden = .some
    @AppStorage(AppStorageKey.flashcardsSessionSize) private var sessionSize: FlashcardSessionSize = .twenty
    @AppStorage(AppStorageKey.flashcardsTypesAnswer) private var typesAnswer = false

    @State private var filter: FlashcardDeckFilter = .due
    @State private var hasChosenDefaultFilter = false
    @State private var session: FlashcardSession<PersistentIdentifier>?
    /// Set when a session is ended early, so its summary shows.
    @State private var endedEarly = false
    @State private var memorizedBefore = 0

    private let tint = Color.accentColor

    private var phase: Phase {
        guard let session else { return .setup }
        return session.isFinished || endedEarly ? .summary : .practice
    }

    private var favoritesByID: [PersistentIdentifier: Favorite] {
        Dictionary(favorites.map { ($0.persistentModelID, $0) }, uniquingKeysWith: { first, _ in first })
    }

    var body: some View {
        Group {
            if favorites.isEmpty {
                ContentUnavailableView(
                    "No Saved Verses Yet",
                    systemImage: "heart",
                    description: Text("Favorite some verses to practice them as flashcards.")
                )
            } else {
                switch phase {
                case .setup:
                    FlashcardSetupView(
                        favorites: favorites,
                        mode: $mode,
                        wordsHidden: $wordsHidden,
                        sessionSize: $sessionSize,
                        typesAnswer: $typesAnswer,
                        filter: $filter,
                        tint: tint,
                        onStart: start
                    )
                    .transition(.opacity)
                case .practice:
                    if let session {
                        FlashcardPracticeView(
                            session: session,
                            favoritesByID: favoritesByID,
                            wordsHidden: wordsHidden,
                            typesAnswer: typesAnswer,
                            tint: tint
                        )
                        .transition(.opacity)
                    }
                case .summary:
                    if let session {
                        FlashcardSummaryView(
                            session: session,
                            favoritesByID: favoritesByID,
                            memorizedBefore: memorizedBefore,
                            tint: tint,
                            onPracticeAgain: start,
                            onNewSession: { self.session = nil }
                        )
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                    }
                }
            }
        }
        .animation(.snappy, value: phase)
        .background(AppBackgroundView(tab: .more))
        .navigationTitle("Flashcards")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if phase == .practice {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Undo", systemImage: "arrow.uturn.backward", action: undo)
                        .disabled(!(session?.canUndo ?? false))
                        .keyboardShortcut("z", modifiers: .command)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("End Session", systemImage: "xmark", action: endSession)
                }
            }
        }
        .onAppear(perform: chooseDefaultFilter)
        .onChange(of: favorites.map(\.persistentModelID)) { _, ids in
            let current = Set(ids)
            session?.removeCards(notIn: current)
            if case .book(let name) = filter, !favorites.contains(where: { $0.bookName == name }) {
                filter = .all
            }
        }
    }

    // MARK: - Actions

    /// Starts on Due & New when it has something to practice, otherwise on All Verses.
    private func chooseDefaultFilter() {
        guard !hasChosenDefaultFilter, !favorites.isEmpty else { return }
        hasChosenDefaultFilter = true
        let counts = FlashcardDeck.counts(for: favorites.map(FlashcardDeck.Entry.init))
        filter = counts.due + counts.new > 0 ? .due : .all
    }

    private func start(_ ids: [PersistentIdentifier]) {
        guard !ids.isEmpty else { return }
        memorizedBefore = favorites.filter { FlashcardScheduler.stage(of: $0.memory) == .memorized }.count
        endedEarly = false
        session = FlashcardSession(cards: FlashcardSession.cards(for: ids.shuffled(), mode: mode))
    }

    private func undo() {
        guard let session else { return }
        Haptics.selection()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
            guard let undone = session.undo() else { return }
            if let memory = undone.memory, let favorite = favoritesByID[undone.id] {
                favorite.memory = memory
                modelContext.saveLoggingErrors()
            }
        }
    }

    /// Shows what was practiced so far, or goes back to setup if nothing was.
    private func endSession() {
        guard let session else { return }
        if session.finished.isEmpty {
            self.session = nil
        } else {
            endedEarly = true
        }
    }
}

#Preview {
    let container = try! ModelContainer(for: Favorite.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    container.mainContext.insert(Favorite(bookName: "Psalms", chapterNumber: 23, verseNumber: 1, verseText: "The LORD is my shepherd; I shall not want."))
    container.mainContext.insert(Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life."))
    return NavigationStack {
        FavoritesFlashcardsView()
    }
    .modelContainer(container)
}
