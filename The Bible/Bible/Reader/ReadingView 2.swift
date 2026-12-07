import SwiftUI
import TipKit
import SwiftData
import UIKit
import WidgetKit

// The verse rows live in ReadingChapterVerseList.swift, the book picker in
// ReaderBookPickerSheet.swift, and the arrows/display popover in ReaderChrome.swift.
@MainActor
struct ReadingView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    let book: Book
    let chapter: Chapter
    let startVerse: Int
    let onSearch: (() -> Void)?
    /// Called with the book currently shown, which can differ from `book` after swiping chapters.
    let onNavigateBack: ((Book) -> Void)?
    let onBookSelected: ((Book) -> Void)?
    /// Opens a typed chapter or verse from the book picker.
    let onReferenceSelected: ((Book, Chapter, Int) -> Void)?

    // View model and stores
    @State var pinnedStore: PinnedVerseStore
    @State var viewModel: ReadingViewModel

    // Reader-specific font size (independent from global app UI font)
    @AppStorage(AppStorageKey.readerFontSize) var readerFontSize: Double = 17
    // Older versions used this key for every status icon; it now controls read progress only.
    @AppStorage(ReaderDisplaySettings.showsReadProgressKey) var showsReadProgress: Bool = false
    /// The verse whose note is open from its note marker.
    @State var noteEditorVerse: Verse?
    @AppStorage(AppStorageKey.focusReadingEnabled) var focusReadingEnabled = false
    /// Verse by Verse shows in place of the reader, inside the Bible tab, so the tab bar stays
    /// within reach.
    @State var isFocusModePresented = false
    /// Tells whoever opened this reader that Focus Mode is now covering it.
    @Environment(\.focusModeDidAppear) var focusModeDidAppear
    /// Tells the iPad split view when Focus Mode shows or hides, so it can give it the full screen.
    @Environment(\.focusModeVisibilityChanged) private var focusModeVisibilityChanged
    // The Focus Reading setting opens Focus Mode once per visit, not every time the
    // reader reappears (for example after Focus Mode is dismissed).
    @State private var didAutoPresentFocusMode = false
    /// The mode chosen for this opening from the chapter grid, overriding the setting once.
    @State private var openingModeOverride: Bool?
    /// True while Focus Mode is showing or about to (the Focus Reading setting opens it on
    /// arrival). The reader shows only its background and no title bar meanwhile, the same
    /// background Focus Mode uses, so opening a verse straight into Focus Mode doesn't flash
    /// the reader first.
    @State var hidesReaderForFocusMode: Bool
    @State var chapterInsightsDismissal = StudySheetDismissal()
    @State var chapterRelatedVerses: [ChapterRelatedVerse] = []
    @State var crossReferenceVerse: Verse?
    @State var seenVerseNumbers: Set<Int> = []
    @State var seenVerseLocation: String = ""

    // Toast state
    @State var showFavoriteToast: Bool = false
    @State var favoriteToastText: String = "Added to Favorites"
    @State var favoriteToastSymbol: String = "heart.fill"
    @State var favoriteToastTint: Color = .pink
    @State var persistenceFailure: PersistenceFailure?
    @State var isBookPickerPresented = false
    @State var bookPickerSearchText = ""
    @State var isDisplayOptionsPresented = false
    @AppStorage(AppStorageKey.readerShowsFullReferences) var showsFullReferences = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// False until the reader has scrolled to the verse it was opened at, so the chapter's first
    /// verses aren't shown for a moment before it jumps there.
    @State var isInitialPositionReady: Bool
    /// Plays the slide-in of a new chapter; the direction follows the swipe.
    @State var chapterSlideTrigger = 0
    @State var chapterSlideDirection: CGFloat = 1
    /// The floating chapter arrows step aside while the text is moving. Only the arrows read
    /// it, so the start and end of each scroll don't redraw the whole reader.
    @State var scrollActivity = ReaderScrollActivity()

    init(
        book: Book,
        chapter: Chapter,
        startVerse: Int,
        highlightsStartVerse: Bool = true,
        opensVerseByVerse: Bool? = nil,
        onSearch: (() -> Void)? = nil,
        onNavigateBack: ((Book) -> Void)? = nil,
        onBookSelected: ((Book) -> Void)? = nil,
        onReferenceSelected: ((Book, Chapter, Int) -> Void)? = nil
    ) {
        self.book = book
        self.chapter = chapter
        self.startVerse = startVerse
        self.onSearch = onSearch
        self.onNavigateBack = onNavigateBack
        self.onBookSelected = onBookSelected
        self.onReferenceSelected = onReferenceSelected

        // Create a single pinned store instance and share it with the view model
        let pinned = PinnedVerseStore.shared
        _pinnedStore = State(initialValue: pinned)
        _isInitialPositionReady = State(initialValue: startVerse <= 1)
        _openingModeOverride = State(initialValue: opensVerseByVerse)
        _hidesReaderForFocusMode = State(
            initialValue: opensVerseByVerse ?? UserDefaults.standard.bool(forKey: AppStorageKey.focusReadingEnabled)
        )
        let viewModel = ReadingViewModel(
            book: book,
            chapter: chapter,
            startVerse: startVerse,
            pinnedStore: pinned
        )
        // A chapter picked from the list opens at its top; only a jump to a verse is marked.
        viewModel.highlightOnAppear = highlightsStartVerse
        _viewModel = State(initialValue: viewModel)
    }

    var currentChapter: Chapter { viewModel.currentChapter }

    var displayOptions: some View {
        ReaderDisplayOptions(
            fontSize: $readerFontSize,
            showsFullReferences: $showsFullReferences
        )
    }

    /// Whether the window is wide enough for every reader control to sit in the toolbar.
    /// Narrower windows (iPhone, and iPad in Split View or a small Stage Manager window)
    /// keep the title uncrowded by putting most controls in the "…" menu.
    var usesFullToolbar: Bool {
        horizontalSizeClass == .regular
    }

    var searchButton: some View {
        Button {
            if let onSearch {
                onSearch()
            } else {
                AppRouter.shared.open(.bibleSearch)
            }
        } label: {
            Image(systemName: "magnifyingglass")
        }
        .accessibilityLabel("Search Bible")
    }

    // The body is built in stages (toolbar, presentations, lifecycle) so each stage is
    // type-checked on its own instead of as one long modifier chain.
    var body: some View {
        readerWithPresentations
            .overlay(alignment: .top) {
                if FeatureSpotlight.shared.ringsVerseByVerseControl && !hidesReaderForFocusMode {
                    verseByVerseShowMeCaption
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: FeatureSpotlight.shared.ringsVerseByVerseControl)
            // The reader's title bar goes too while Focus Mode opens over it. Not the tab bar:
            // it's shared by every tab, so hiding it here hid it in whichever tab came next.
            .toolbarVisibility(hidesReaderForFocusMode ? .hidden : .automatic, for: .navigationBar)
            .onAppear {
                // Back from another tab with Focus Mode still up.
                if isFocusModePresented { focusModeVisibilityChanged?(true) }
                viewModel.onAppear()
                if !autoPresentFocusModeIfNeeded() && !isFocusModePresented {
                    hidesReaderForFocusMode = false
                }
                saveReaderPosition(verseNumber: viewModel.currentVerse)
                refreshSeenVerses()
            }
            .task(id: "\(book.name)-\(chapter.number)-\(startVerse)") {
                // Install the initial target only after the reader receives its final width.
                // Setting a scroll position during the navigation transition can otherwise
                // preserve the transition's temporary horizontal geometry.
                await Task.yield()
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                viewModel.positionInitialVerse()

                await Task.yield()
                guard !Task.isCancelled else { return }
                viewModel.showInitialHighlight()

                // Give the scroll a moment to land before the text is shown.
                try? await Task.sleep(for: .milliseconds(40))
                guard !Task.isCancelled else { return }
                isInitialPositionReady = true
            }
            .onDisappear {
                // Left by Back or for another tab: the split view gets its columns back.
                if isFocusModePresented { focusModeVisibilityChanged?(false) }
                // Verse by Verse records its own place; the reader under it is behind.
                if !isFocusModePresented { saveVisibleReaderPosition() }
                ReadingPositionStore.shared.flush()
                viewModel.onDisappear()
            }
            .onChange(of: startVerse) { _, verseNumber in
                viewModel.show(location: FocusVerseLocation(
                    bookName: book.name,
                    chapterNumber: chapter.number,
                    verseNumber: verseNumber
                ))
            }
            .onChange(of: showsReadProgress) { _, isEnabled in
                if isEnabled {
                    refreshSeenVerses()
                }
            }
            .onChange(of: AppDataChanges.shared.bibleStats) {
                refreshSeenVerses()
            }
            .onChange(of: BibleStore.shared.translation) {
                viewModel.translationChanged()
                ReaderTranslationsTip().complete()
                favoriteToastSymbol = "character.book.closed"
                favoriteToastTint = .accentColor
                favoriteToastText = "Now reading \(BibleStore.shared.translation.abbreviation)"
                withAnimation(.spring()) { showFavoriteToast = true }
            }
            .onChange(of: scenePhase) { _, newPhase in
                viewModel.onScenePhaseChanged(newPhase)

                if newPhase == .inactive || newPhase == .background {
                    if !isFocusModePresented { saveVisibleReaderPosition() }
                    ReadingPositionStore.shared.flush()
                }

                // Fallback nudge on app activation (device B):
                // Ensure latest KVS values are pulled locally, then reload the Last Read widget timeline.
                if newPhase == .active {
                    CloudKeyValueStore.shared.synchronize()
                    DebouncedWidgetReloader.shared.reload(kind: "LastReadWidget")
                }
            }
            // Pause reading tracking when the app is sent to another tab.
            .onChange(of: AppRouter.shared.latest) { _, request in
                if let tab = request?.destination.targetTab {
                    viewModel.onTabChanged(tab)
                }
            }
            // Readings check themselves off as they're read; say so.
            .onChange(of: ReadingPlanStore.shared.latestEvent) { _, event in
                guard let event else { return }
                favoriteToastSymbol = "checkmark.circle.fill"
                favoriteToastTint = .green
                switch event.kind {
                case .readingCompleted(let title):
                    favoriteToastText = "\(title) read"
                case let .dayCompleted(day, planTitle):
                    favoriteToastText = "Day \(day) of \(planTitle) complete"
                case .planFinished(let title):
                    favoriteToastSymbol = "checkmark.seal.fill"
                    favoriteToastText = "You finished \(title)!"
                }
                withAnimation(.spring()) { showFavoriteToast = true }
            }
            .onChange(of: isFocusModePresented) { _, isPresented in
                focusModeVisibilityChanged?(isPresented)
                viewModel.setFocusModeActive(isPresented)
                guard !isPresented else { return }
                // Back in the reader by Full Chapter: mark the verse Focus Mode was on
                // (`setFocusModeActive(false)` above has moved the reader there), once Focus
                // Mode has faded so the mark isn't spent behind it.
                hidesReaderForFocusMode = false
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    viewModel.highlightCurrentVerseBriefly()
                }
            }
            .task(id: "\(viewModel.currentBook.name)-\(viewModel.currentChapter.number)") {
                // Counts toward offering Verse by Verse once someone has read a few chapters.
                await VerseByVerseTip.chapterOpened.donate()
                chapterRelatedVerses = []
                let insights = await ChapterInsightsRepository.shared.insights(
                    forBookNamed: viewModel.currentBook.name,
                    chapterNumber: viewModel.currentChapter.number
                )
                guard !Task.isCancelled else { return }
                chapterRelatedVerses = insights?.relatedVerses ?? []
            }
    }

    // MARK: - Actions

    func open(book: Book) {
        isBookPickerPresented = false
        bookPickerSearchText = ""
        onBookSelected?(book)
    }

    func open(reference: ReaderBookPickerSheet.ResolvedReference) {
        isBookPickerPresented = false
        bookPickerSearchText = ""
        onReferenceSelected?(reference.book, reference.chapter, reference.reference.startVerse)
    }

    /// Moves to the next or previous chapter, sliding the new one in from that side. Nothing
    /// slides when there is no chapter that way (the first or last of the Bible).
    func changeChapter(forward: Bool) {
        let book = viewModel.currentBook.name
        let chapterIndex = viewModel.currentChapterIndex

        if forward {
            viewModel.nextChapter()
        } else {
            viewModel.previousChapter()
        }

        guard viewModel.currentBook.name != book || viewModel.currentChapterIndex != chapterIndex else { return }
        chapterSlideDirection = forward ? 1 : -1
        chapterSlideTrigger += 1
    }

    /// Opens Focus Mode once per visit when the Focus Reading setting is on. Returns whether it
    /// opened.
    @discardableResult
    private func autoPresentFocusModeIfNeeded() -> Bool {
        guard !didAutoPresentFocusMode, !isFocusModePresented else { return false }
        // Decided once per reader, so one opened in the standard view, or left for it with Full
        // Chapter, stays there, tab switches included. The chapter grid can choose it once.
        let opensFocusMode = openingModeOverride ?? focusReadingEnabled
        openingModeOverride = nil
        didAutoPresentFocusMode = true
        guard opensFocusMode else { return false }
        // Without a fade: the empty reader and Focus Mode share a background, so the verse
        // fading in is the only change seen.
        presentFocusMode(animated: false)
        return true
    }

    /// Hands read tracking to Focus Mode before it hides the reader's rows.
    func presentFocusMode(animated: Bool = true) {
        viewModel.setFocusModeActive(true)
        withAnimation(animated ? .easeInOut(duration: 0.25) : nil) {
            hidesReaderForFocusMode = true
            isFocusModePresented = true
        }
    }

    /// Focus Mode's Back: to the chapter grid, as the reader's own Back does, with Focus Mode
    /// leaving along with the reader.
    func leaveFocusModeForChapters() {
        guard let onNavigateBack else {
            withAnimation(.easeInOut(duration: 0.25)) { isFocusModePresented = false }
            return
        }
        // Moves the reader to Focus Mode's place first, so Back lands on the book being read.
        viewModel.setFocusModeActive(false)
        onNavigateBack(viewModel.currentBook)
    }

    var verseLocationKey: String {
        "\(viewModel.currentBook.name):\(viewModel.currentChapter.number)"
    }

    private func saveVisibleReaderPosition() {
        viewModel.saveVisiblePosition()
    }

    private func saveReaderPosition(verseNumber: Int) {
        ReadingPositionStore.shared.record(
            bookName: viewModel.currentBook.name,
            chapter: viewModel.currentChapter.number,
            verse: verseNumber
        )
    }

    func refreshSeenVerses() {
        guard showsReadProgress else { return }
        let bookName = viewModel.currentBook.name
        let chapterNumber = viewModel.currentChapter.number
        seenVerseNumbers = BibleStatsStore.shared.loadSeenVerses(
            bookName: bookName,
            chapter: chapterNumber
        )
        seenVerseLocation = "\(bookName):\(chapterNumber)"
    }

    /// The editor needs the existing note for the selected verse only, so it fetches just this
    /// chapter's notes when the editor opens rather than keeping every note queried.
    func note(for verseNumber: Int) -> VerseNote? {
        let bookName = viewModel.currentBook.name
        let chapterNumber = viewModel.currentChapter.number
        let descriptor = FetchDescriptor<VerseNote>(predicate: #Predicate {
            $0.bookName == bookName && $0.chapterNumber == chapterNumber
        })
        let chapterNotes = (try? modelContext.fetch(descriptor)) ?? []
        return chapterNotes
            .filter { $0.covers(bookName: bookName, chapterNumber: chapterNumber, verseNumber: verseNumber) }
            .sorted {
                ($0.verseNumber == verseNumber ? 0 : 1, $0.lastVerseNumber - $0.verseNumber) <
                    ($1.verseNumber == verseNumber ? 0 : 1, $1.lastVerseNumber - $1.verseNumber)
            }
            .first
    }

    func handleVerseActionFeedback(_ feedback: VerseActionFeedback) {
        favoriteToastSymbol = feedback.toastSymbol
        favoriteToastTint = feedback.toastTint
        favoriteToastText = feedback.toastText

        withAnimation(.spring()) {
            showFavoriteToast = true
            viewModel.menuVerse = nil
        }
        viewModel.markActivity()
    }
}

/// Called when a reader's Focus Mode cover appears, so the iPad split view can keep its
/// columns covered until then when a verse opens straight into Focus Mode.
struct FocusModeDidAppearAction: Equatable {
    /// Everything the handler captures that can change between updates. Two actions with the
    /// same `id` do the same thing, so readers aren't invalidated when only the closure differs.
    let id: AnyHashable?
    fileprivate let handler: () -> Void

    init(id: AnyHashable?, _ handler: @escaping () -> Void) {
        self.id = id
        self.handler = handler
    }

    func callAsFunction() {
        handler()
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}

/// Called with `true` when a reader's Focus Mode shows and `false` when it goes, so the iPad
/// split view can hide the Books column meanwhile.
struct FocusModeVisibilityAction: Equatable {
    fileprivate let handler: (Bool) -> Void

    init(_ handler: @escaping (Bool) -> Void) {
        self.handler = handler
    }

    func callAsFunction(_ isVisible: Bool) {
        handler(isVisible)
    }

    // Always does the same thing, so readers aren't invalidated when only the closure differs.
    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

extension EnvironmentValues {
    @Entry var focusModeDidAppear: FocusModeDidAppearAction? = nil
    @Entry var focusModeVisibilityChanged: FocusModeVisibilityAction? = nil
}
