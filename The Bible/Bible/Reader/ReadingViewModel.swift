import Foundation
import SwiftUI
import Observation
import SwiftData

@MainActor
@Observable
final class ReadingViewModel {
    // Navigation/state
    var currentBook: Book
    var currentChapterIndex: Int
    var currentVerse: Int

    // Canonical book order
    var orderedBookNames: [String] = []
    var currentBookNameIndex: Int? = nil

    // UI states
    var highlightedVerse: Int? = nil
    var selectedVerse: Int? = nil
    var menuVerse: Int? = nil
    /// The row at the top of the reader. Saved here rather than from the view, so scrolling
    /// past a verse doesn't redraw the whole reader.
    var topVisibleVerseID: String? = nil {
        didSet {
            guard topVisibleVerseID != oldValue else { return }
            saveVisiblePosition()
        }
    }

    // Reading progress
    var highlightOnAppear: Bool = true
    @ObservationIgnored private lazy var verseReadingTracker = VerseReadingTracker { updates in
        BibleStatsStore.shared.markVersesSeen(updates)
    }
    // Focus Mode shows one verse per page, so a shorter dwell is enough to count it as read.
    @ObservationIgnored private lazy var focusVerseTracker = VerseReadingTracker(dwellDuration: 3) { updates in
        BibleStatsStore.shared.markVersesSeen(updates)
    }
    @ObservationIgnored private(set) var isFocusModeActive = false
    /// The latest Focus Mode location, applied to the reader when Focus Mode closes so
    /// the reader hidden behind it does not redraw on every page.
    @ObservationIgnored private var pendingFocusLocation: FocusVerseLocation?

    // Services
    let pinnedStore: PinnedVerseStore
    private let inactivityMonitor: InactivityMonitor
    private let inactivitySeconds: TimeInterval

    // Kept free of side effects: SwiftUI may build and discard extra instances when
    // the reader's parent redraws. Work that should happen once goes in `onAppear()`.
    init(book: Book, chapter: Chapter, startVerse: Int, pinnedStore: PinnedVerseStore, inactivitySeconds: TimeInterval = UserActivityMonitor.idleTimeout) {
        self.currentBook = book
        self.currentChapterIndex = max(0, chapter.number - 1)
        self.currentVerse = startVerse
        self.pinnedStore = pinnedStore
        self.inactivitySeconds = inactivitySeconds
        self.inactivityMonitor = InactivityMonitor(timeout: inactivitySeconds) {
            ReadingTimeTracker.shared.pause()
        }

        loadOrderedBookNames()
    }

    var currentChapter: Chapter {
        if currentBook.chapters.indices.contains(currentChapterIndex) {
            return currentBook.chapters[currentChapterIndex]
        }
        return currentBook.chapters.first ?? Chapter(number: 1, verses: [])
    }

    // MARK: - Lifecycle

    func onAppear() {
        Task { await pinnedStore.load() }

        // Reading time, where Focus Mode is when coming back to it from another tab.
        let bookName = isFocusModeActive ? pendingFocusLocation?.bookName ?? currentBook.name : currentBook.name
        let chapter = isFocusModeActive ? pendingFocusLocation?.chapterNumber ?? currentChapter.number : currentChapter.number
        ReadingTimeTracker.shared.start(bookName: bookName, chapter: chapter)
        ReadingTimeTracker.shared.setCurrentLocation(bookName: bookName, chapter: chapter)

        // Inactivity and reading-progress tracking
        if isFocusModeActive {
            focusVerseTracker.setActive(true)
        } else {
            verseReadingTracker.setActive(true)
        }
        markActivity()
    }

    /// Moves to the navigation target after the reader has received stable layout geometry.
    func positionInitialVerse() {
        topVisibleVerseID = scrollTargetID(for: currentVerse)
    }

    /// Shows the initial navigation target after its row has been laid out.
    func showInitialHighlight() {
        guard highlightOnAppear else { return }
        highlightOnAppear = false
        highlightCurrentVerseBriefly()
    }

    /// Marks the current verse for a few seconds, so the eye finds it in the chapter.
    func highlightCurrentVerseBriefly() {
        highlightedVerse = currentVerse

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            withAnimation {
                self.highlightedVerse = nil
            }
        }
    }

    func onDisappear() {
        inactivityMonitor.cancel()
        verseReadingTracker.stop()
        // Paused rather than stopped: Focus Mode's verse is still on screen when its tab returns.
        focusVerseTracker.setActive(false)
        ReadingTimeTracker.shared.stopAndFlush()
    }

    func onScenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if isFocusModeActive {
                focusVerseTracker.setActive(true)
            } else {
                verseReadingTracker.setActive(true)
            }
            ReadingTimeTracker.shared.resume()
            markActivity()
        case .inactive, .background:
            verseReadingTracker.setActive(false)
            focusVerseTracker.setActive(false)
            ReadingTimeTracker.shared.pause()
            inactivityMonitor.cancel()
        @unknown default:
            break
        }
    }

    func onTabChanged(_ tab: AppTab) {
        if tab == .bible {
            if isFocusModeActive {
                focusVerseTracker.setActive(true)
            } else {
                verseReadingTracker.setActive(true)
            }
            ReadingTimeTracker.shared.resume()
            markActivity()
        } else {
            verseReadingTracker.setActive(false)
            focusVerseTracker.setActive(false)
            ReadingTimeTracker.shared.pause()
            inactivityMonitor.cancel()
        }
    }

    // MARK: - Activity / Inactivity

    func markActivity() {
        ReadingTimeTracker.shared.resume()
        inactivityMonitor.markActivity()
    }

    // MARK: - Focus Mode

    /// Switches read tracking between the reader's verse rows and Focus Mode pages.
    /// While Focus Mode covers the reader, its rows must not count as read.
    func setFocusModeActive(_ active: Bool) {
        guard active != isFocusModeActive else { return }
        isFocusModeActive = active
        if active {
            verseReadingTracker.setActive(false)
            focusVerseTracker.setActive(true)
            ReadingTimeTracker.shared.start(bookName: currentBook.name, chapter: currentChapter.number)
            ReadingTimeTracker.shared.resume()
            markActivity()
        } else {
            focusVerseTracker.stop()
            if let pendingFocusLocation {
                self.pendingFocusLocation = nil
                show(location: pendingFocusLocation)
            }
            verseReadingTracker.setActive(true)
        }
    }

    /// Records where Focus Mode is without updating the hidden reader's published state.
    func noteFocusLocation(_ location: FocusVerseLocation) {
        pendingFocusLocation = location
        ReadingTimeTracker.shared.setCurrentLocation(bookName: location.bookName, chapter: location.chapterNumber)
        markActivity()
    }

    /// Reports the verse currently shown in Focus Mode, or `nil` for a chapter title page.
    func focusVisibleVerseChanged(_ location: FocusVerseLocation?) {
        // Only one verse is on screen at a time; leaving it cancels its pending dwell.
        focusVerseTracker.resetVisibility()
        guard isFocusModeActive,
              let location,
              let book = BibleData.book(named: location.bookName),
              let chapter = book.chapters.first(where: { $0.number == location.chapterNumber }) else { return }

        focusVerseTracker.setActive(true)
        focusVerseTracker.visibilityChanged(
            SeenVerseUpdate(
                bookName: location.bookName,
                chapter: location.chapterNumber,
                verse: location.verseNumber,
                totalVerses: chapter.verses.count
            ),
            isVisible: true
        )
    }

    // MARK: - Verse reading progress

    func verseVisibilityChanged(_ update: SeenVerseUpdate, isVisible: Bool) {
        guard update.bookName == currentBook.name,
              update.chapter == currentChapter.number else { return }
        verseReadingTracker.visibilityChanged(update, isVisible: isVisible)
    }

    func recordDirectEngagement(with update: SeenVerseUpdate) {
        verseReadingTracker.recordDirectEngagement(update)
    }

    // MARK: - Verse interactions

    func handleVerseTap(context: ModelContext, verse: Verse) {
        // Tap should only select/highlight the verse (no bookmarking)
        selectedVerse = verse.number
        currentVerse = verse.number

        // Update tracker location
        ReadingTimeTracker.shared.setCurrentLocation(bookName: currentBook.name, chapter: currentChapter.number)

        recordDirectEngagement(with: SeenVerseUpdate(
            bookName: currentBook.name,
            chapter: currentChapter.number,
            verse: verse.number,
            totalVerses: currentChapter.verses.count
        ))

        // Activity
        markActivity()
    }

    func handleVerseLongPress(verseNumber: Int) {
        menuVerse = verseNumber
        ReaderShortcutsTip().complete()
        ReaderVerseActionsTip().complete()
        ExploreProgress.markTried(.verseActions)
        recordDirectEngagement(with: SeenVerseUpdate(
            bookName: currentBook.name,
            chapter: currentChapter.number,
            verse: verseNumber,
            totalVerses: currentChapter.verses.count
        ))
        markActivity()
    }

    func clearMenuIfNeeded() {
        if menuVerse != nil { menuVerse = nil }
    }

    // MARK: - Pinned verse

    func isPinned(_ verseNumber: Int) -> Bool {
        pinnedStore.isPinned(bookName: currentBook.name, chapter: currentChapter.number, verse: verseNumber)
    }

    func togglePin(verseNumber: Int, verseText: String) async -> Bool {
        if isPinned(verseNumber) {
            await pinnedStore.clear()
            return false
        } else {
            await pinnedStore.set(bookName: currentBook.name, chapter: currentChapter.number, verse: verseNumber, text: verseText)
            return true
        }
    }

    // MARK: - Navigation

    /// The chapter `nextChapter()` opens, for the Continue row at the end of a chapter.
    /// Nil after the last chapter of the last book.
    var nextChapterTitle: String? {
        if currentChapterIndex + 1 < currentBook.chapters.count {
            return "\(currentBook.name) \(currentBook.chapters[currentChapterIndex + 1].number)"
        }
        guard let bookIdx = indexOfCurrentBookInCanonical(),
              orderedBookNames.indices.contains(bookIdx + 1) else { return nil }
        return "\(orderedBookNames[bookIdx + 1]) 1"
    }

    /// The chapter `previousChapter()` opens, for the link at the end of a chapter.
    /// Nil before the first chapter of the first book.
    var previousChapterTitle: String? {
        if currentChapterIndex > 0 {
            return "\(currentBook.name) \(currentBook.chapters[currentChapterIndex - 1].number)"
        }
        guard let bookIdx = indexOfCurrentBookInCanonical(),
              orderedBookNames.indices.contains(bookIdx - 1),
              let previousBook = BibleData.book(named: orderedBookNames[bookIdx - 1]),
              let last = previousBook.chapters.last else { return nil }
        return "\(previousBook.name) \(last.number)"
    }

    func show(location: FocusVerseLocation) {
        guard let book = BibleData.book(named: location.bookName),
              let chapterIndex = book.chapters.firstIndex(where: { $0.number == location.chapterNumber }) else {
            return
        }

        currentBook = book
        currentBookNameIndex = orderedBookNames.firstIndex(of: book.name)
        currentChapterIndex = chapterIndex
        currentVerse = location.verseNumber
        topVisibleVerseID = scrollTargetID(for: location.verseNumber)
        ReadingTimeTracker.shared.setCurrentLocation(bookName: book.name, chapter: location.chapterNumber)
        resetInitialMarkingAfterChapterChange()
        markActivity()
    }

    /// Shows the same passage in the newly active translation. Row IDs are by reference,
    /// so the reader keeps its scroll position.
    func translationChanged() {
        guard let book = BibleData.book(named: currentBook.name) else { return }
        currentBook = book
        menuVerse = nil
        selectedVerse = nil
    }

    func nextChapter() {
        guard let bookIdx = indexOfCurrentBookInCanonical() else { return }
        let chapters = currentBook.chapters
        if currentChapterIndex + 1 < chapters.count {
            currentChapterIndex += 1
            currentVerse = 1
            topVisibleVerseID = chapterTopID
            Haptics.selection()
            ReadingTimeTracker.shared.setCurrentLocation(bookName: currentBook.name, chapter: currentChapter.number)
            resetInitialMarkingAfterChapterChange()
            markActivity()
            return
        }
        // Next book
        let nextBookIdx = bookIdx + 1
        guard orderedBookNames.indices.contains(nextBookIdx) else { return }
        let nextBookName = orderedBookNames[nextBookIdx]
        guard let nextBook = BibleData.book(named: nextBookName) else { return }
        currentBook = nextBook
        currentBookNameIndex = nextBookIdx
        currentChapterIndex = 0
        currentVerse = 1
        topVisibleVerseID = chapterTopID
        ReadingTimeTracker.shared.changeBook(to: currentBook.name, chapter: currentChapter.number)
        resetInitialMarkingAfterChapterChange()
        Haptics.selection()
        markActivity()
    }

    func previousChapter() {
        guard let bookIdx = indexOfCurrentBookInCanonical() else { return }
        if currentChapterIndex - 1 >= 0 {
            currentChapterIndex -= 1
            currentVerse = 1
            topVisibleVerseID = chapterTopID
            Haptics.selection()
            ReadingTimeTracker.shared.setCurrentLocation(bookName: currentBook.name, chapter: currentChapter.number)
            resetInitialMarkingAfterChapterChange()
            markActivity()
            return
        }
        // Previous book
        let prevBookIdx = bookIdx - 1
        guard orderedBookNames.indices.contains(prevBookIdx) else { return }
        let prevBookName = orderedBookNames[prevBookIdx]
        guard let prevBook = BibleData.book(named: prevBookName) else { return }
        currentBook = prevBook
        currentBookNameIndex = prevBookIdx
        currentChapterIndex = max(0, prevBook.chapters.count - 1)
        currentVerse = 1
        topVisibleVerseID = chapterTopID
        ReadingTimeTracker.shared.changeBook(to: currentBook.name, chapter: currentChapter.number)
        resetInitialMarkingAfterChapterChange()
        Haptics.selection()
        markActivity()
    }

    private func resetInitialMarkingAfterChapterChange() {
        verseReadingTracker.resetVisibility()
        menuVerse = nil
        highlightedVerse = nil
        selectedVerse = nil
    }

    private func indexOfCurrentBookInCanonical() -> Int? {
        if let idx = currentBookNameIndex { return idx }
        return orderedBookNames.firstIndex(of: currentBook.name)
    }

    private func loadOrderedBookNames() {
        let names = BibleData.books.map { $0.name }
        orderedBookNames = names
        currentBookNameIndex = names.firstIndex(of: currentBook.name)
    }

    // MARK: - IDs

    func rowID(for verseNumber: Int) -> String {
        "\(currentBook.name)-\(currentChapter.number)-\(verseNumber)"
    }

    /// The very top of the chapter, above any tip or reading-plan pill. Opening a chapter at
    /// its first verse scrolls here, so what sits above verse 1 isn't left under the toolbar.
    var chapterTopID: String {
        "\(currentBook.name)-\(currentChapter.number)-top"
    }

    func scrollTargetID(for verseNumber: Int) -> String {
        verseNumber <= 1 ? chapterTopID : rowID(for: verseNumber)
    }

    /// The verse at the top of the reader, or the current verse when none is known.
    /// `currentVerse` only changes on a tap or a jump, not while scrolling.
    var visibleVerseNumber: Int {
        // Scrolled to the chapter's heading, so the first verse is next.
        if topVisibleVerseID == chapterTopID { return 1 }
        return topVisibleVerseID.flatMap { visibleID in
            currentChapter.verses.first { rowID(for: $0.number) == visibleID }?.number
        } ?? currentVerse
    }

    /// Records the verse at the top of the reader, or the current verse when none is known.
    func saveVisiblePosition() {
        ReadingPositionStore.shared.record(
            bookName: currentBook.name,
            chapter: currentChapter.number,
            verse: visibleVerseNumber
        )
    }
}

@MainActor
final class VerseReadingTracker {
    private let dwellNanoseconds: UInt64
    private let batchNanoseconds: UInt64
    private let commit: (Set<SeenVerseUpdate>) -> Void
    /// Waits the given nanoseconds. Tests pass a manual clock, so they don't depend on timing.
    private let sleep: (UInt64) async throws -> Void

    private var isActive = false
    private var visibleUpdates: Set<SeenVerseUpdate> = []
    private var dwellTasks: [SeenVerseUpdate: Task<Void, Never>] = [:]
    private var recognizedUpdates: Set<SeenVerseUpdate> = []
    private var pendingUpdates: Set<SeenVerseUpdate> = []
    private var batchTask: Task<Void, Never>?

    init(
        dwellDuration: TimeInterval = 5,
        batchDuration: TimeInterval = 1,
        sleep: @escaping (UInt64) async throws -> Void = { try await Task.sleep(nanoseconds: $0) },
        commit: @escaping (Set<SeenVerseUpdate>) -> Void
    ) {
        dwellNanoseconds = Self.nanoseconds(for: dwellDuration)
        batchNanoseconds = Self.nanoseconds(for: batchDuration)
        self.sleep = sleep
        self.commit = commit
    }

    func setActive(_ active: Bool) {
        guard active != isActive else { return }
        isActive = active

        if active {
            for update in visibleUpdates {
                scheduleDwell(for: update)
            }
        } else {
            cancelDwellTasks()
            flush()
        }
    }

    func visibilityChanged(_ update: SeenVerseUpdate, isVisible: Bool) {
        if isVisible {
            visibleUpdates.insert(update)
            scheduleDwell(for: update)
        } else {
            visibleUpdates.remove(update)
            dwellTasks.removeValue(forKey: update)?.cancel()
        }
    }

    func recordDirectEngagement(_ update: SeenVerseUpdate) {
        dwellTasks.removeValue(forKey: update)?.cancel()
        enqueue(update)
    }

    func resetVisibility() {
        visibleUpdates.removeAll()
        cancelDwellTasks()
        flush()
    }

    func stop() {
        isActive = false
        resetVisibility()
    }

    private func scheduleDwell(for update: SeenVerseUpdate) {
        guard isActive,
              visibleUpdates.contains(update),
              recognizedUpdates.contains(update) == false,
              dwellTasks[update] == nil else { return }

        dwellTasks[update] = Task { [weak self] in
            guard let self else { return }
            do {
                try await sleep(dwellNanoseconds)
            } catch {
                return
            }

            guard isActive, visibleUpdates.contains(update) else { return }
            dwellTasks[update] = nil
            enqueue(update)
        }
    }

    private func enqueue(_ update: SeenVerseUpdate) {
        guard recognizedUpdates.insert(update).inserted else { return }
        pendingUpdates.insert(update)
        guard batchTask == nil else { return }

        batchTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await sleep(batchNanoseconds)
            } catch {
                return
            }
            flush()
        }
    }

    private func flush() {
        batchTask?.cancel()
        batchTask = nil
        guard pendingUpdates.isEmpty == false else { return }
        let updates = pendingUpdates
        pendingUpdates.removeAll()
        commit(updates)
    }

    private func cancelDwellTasks() {
        for task in dwellTasks.values {
            task.cancel()
        }
        dwellTasks.removeAll()
    }

    private static func nanoseconds(for duration: TimeInterval) -> UInt64 {
        UInt64(max(0, duration) * 1_000_000_000)
    }
}
