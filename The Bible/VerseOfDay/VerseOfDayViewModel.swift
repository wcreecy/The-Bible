import Foundation
import SwiftUI
import Observation
import WidgetKit

@MainActor
@Observable
final class VerseOfDayViewModel {
    // Published UI state
    var verse: HomeVerseRef?
    var paused: Bool = false
    var nextRefreshDescription: String = ""
    private var manualRefreshHistory: [HomeVerseRef] = []
    private static let maxManualRefreshHistory = 20
    /// Taps this soon after a refresh are ignored, so a double tap (or taps queued behind a
    /// slow refresh) advances one verse instead of skipping past one.
    private static let refreshCooldown: TimeInterval = 0.25
    @ObservationIgnored private var lastRefreshFinishedAt: Date?

    /// Every verse of the current scope, scored once so a refresh doesn't rescan the Bible.
    @ObservationIgnored private var selectionPool: VerseOfDaySelector.Pool?
    @ObservationIgnored private var selectionPoolBuildKey: String?
    @ObservationIgnored private var selectionPoolTask: Task<Void, Never>?
    @ObservationIgnored private var favoriteSelections: [VerseOfDaySelector.Selection] = []

    var canUndoManualRefresh: Bool {
        !manualRefreshHistory.isEmpty
    }

    // AppStorage-backed settings/state (same keys as HomeView used)
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayPaused) private var verseOfDayPaused: Bool = false
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayBook) private var storedVerseBook: String = ""
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayChapter) private var storedVerseChapter: Int = 0
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayNumber) private var storedVerseNumber: Int = 0
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayText) private var storedVerseText: String = ""
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayScope) private var verseScopeRaw: String = "whole"
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDaySpecificBook) private var verseSpecificBook: String = ""

    // Refresh schedule (same keys)
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefreshFrequency) private var refreshFrequencyRaw: String = VOTDRefreshFrequency.custom.rawValue
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefresh1Hour) private var votdRefresh1Hour: Int = 6
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefresh1Minute) private var votdRefresh1Minute: Int = 0
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefresh2Hour) private var votdRefresh2Hour: Int = 18
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefresh2Minute) private var votdRefresh2Minute: Int = 0
    @ObservationIgnored @AppStorage(AppStorageKey.verseOfDayRefreshNotificationsEnabled) private var refreshNotificationsEnabled: Bool = false

    // One-shot timer for next auto refresh
    @ObservationIgnored nonisolated(unsafe) private var nextRefreshTimer: Timer?

    // App group mirror
    private var sharedDefaults: UserDefaults? { UserDefaults(suiteName: AppIdentifiers.appGroup) }

    // External readiness hint for UI
    var isBibleStoreReady: Bool { true }

    init() {
        // Initialize from storage
        paused = verseOfDayPaused
        if !storedVerseBook.isEmpty && storedVerseChapter > 0 && storedVerseNumber > 0 && !storedVerseText.isEmpty {
            verse = HomeVerseRef(
                bookName: storedVerseBook,
                chapterNumber: storedVerseChapter,
                verseNumber: storedVerseNumber,
                verseText: storedVerseText
            )
            mirrorVerseToAppGroup(book: storedVerseBook, chapter: storedVerseChapter, verse: storedVerseNumber, text: storedVerseText)
        }
        mirrorScheduleToAppGroup()
        updateNextDescription()
        scheduleNextVerseRefreshTimer()
        updateRefreshNotificationSchedule()
    }

    deinit {
        nextRefreshTimer?.invalidate()
        nextRefreshTimer = nil
        selectionPoolTask?.cancel()
    }

    // MARK: - Public API

    func handleAppear(favorites: [Favorite] = []) {
        updateFavorites(favorites)
        if verse == nil && !paused {
            loadRandomVerse()
        } else {
            refreshIfDue()
        }
        updateNextDescription()
        scheduleNextVerseRefreshTimer()
        warmSelectionPool()
    }

    func handleScenePhaseChange(_ phase: ScenePhase, favorites: [Favorite] = []) {
        updateFavorites(favorites)
        switch phase {
        case .active:
            refreshIfDue()
            updateNextDescription()
            scheduleNextVerseRefreshTimer()
            warmSelectionPool()
        default:
            break
        }
    }

    /// Picks a new verse if a scheduled refresh passed while the app wasn't running. Also called
    /// when the Bible finishes loading, since a pick before then finds no verses.
    func refreshIfDue() {
        guard !paused else { return }
        let changedAt = sharedDefaults?.object(forKey: AppStorageKey.verseOfDayChangedAt) as? Date
        guard VOTDSchedule.isRefreshDue(
            lastChangedAt: changedAt,
            frequency: VOTDRefreshFrequency(rawValue: refreshFrequencyRaw) ?? .custom,
            first: (votdRefresh1Hour, votdRefresh1Minute),
            second: (votdRefresh2Hour, votdRefresh2Minute)
        ) else { return }
        loadRandomVerse(excluding: verse)
    }

    /// Scores the Bible for the current scope in the background. It does nothing until the Bible
    /// has loaded, or when the pool for this scope exists or is already being built, so it can be
    /// called whenever the Bible becomes ready, the app opens, or a refresh finds no pool.
    func warmSelectionPool() {
        guard verseScopeRaw != VerseOfDaySelector.Scope.favorites.rawValue else { return }
        let key = VerseOfDaySelector.poolKey(scopeRaw: verseScopeRaw, specificBook: verseSpecificBook)
        guard selectionPool?.key != key, selectionPoolBuildKey != key else { return }
        let books = BibleData.books
        guard !books.isEmpty else { return }

        let scopeRaw = verseScopeRaw
        let specificBook = verseSpecificBook
        selectionPoolBuildKey = key
        selectionPoolTask?.cancel()
        selectionPoolTask = Task { [weak self] in
            let pool = await Task.detached(priority: .utility) {
                VerseOfDaySelector.makePool(from: books, scopeRaw: scopeRaw, specificBook: specificBook)
            }.value
            guard let self, !Task.isCancelled else { return }
            selectionPool = pool
            if selectionPoolBuildKey == pool.key { selectionPoolBuildKey = nil }
        }
    }

    /// `BibleStore` has rewritten the stored text in the new translation; show it, and
    /// score the new translation's verses for later picks.
    func translationChanged() {
        if let current = verse, !storedVerseText.isEmpty {
            verse = HomeVerseRef(
                bookName: current.bookName,
                chapterNumber: current.chapterNumber,
                verseNumber: current.verseNumber,
                verseText: storedVerseText
            )
        }
        manualRefreshHistory.removeAll()
        selectionPoolTask?.cancel()
        selectionPool = nil
        selectionPoolBuildKey = nil
        warmSelectionPool()
    }

    func refreshNow(favorites: [Favorite] = []) {
        updateFavorites(favorites)
        guard !paused else { return }
        if let lastRefreshFinishedAt, Date().timeIntervalSince(lastRefreshFinishedAt) < Self.refreshCooldown {
            return
        }
        defer { lastRefreshFinishedAt = Date() }

        let previousVerse = verse
        guard loadRandomVerse(excluding: previousVerse) else { return }
        if let previousVerse {
            manualRefreshHistory.append(previousVerse)
            if manualRefreshHistory.count > Self.maxManualRefreshHistory {
                manualRefreshHistory.removeFirst(manualRefreshHistory.count - Self.maxManualRefreshHistory)
            }
        }
        Haptics.selection()
        updateNextDescription()
        scheduleNextVerseRefreshTimer()
    }

    func undoManualRefresh() {
        guard let previousVerse = manualRefreshHistory.popLast() else { return }
        apply(previousVerse)
        updateNextDescription()
        scheduleNextVerseRefreshTimer()
    }

    func clearManualRefreshHistory() {
        manualRefreshHistory.removeAll(keepingCapacity: false)
    }

    func updateFavorites(_ favorites: [Favorite]) {
        favoriteSelections = favorites.map {
            VerseOfDaySelector.Selection(
                bookName: $0.bookName,
                chapterNumber: $0.chapterNumber,
                verseNumber: $0.verseNumber,
                text: $0.verseText
            )
        }
    }

    func togglePaused() {
        let newValue = !paused
        paused = newValue
        verseOfDayPaused = newValue

        if newValue {
            if let v = verse {
                storedVerseBook = v.bookName
                storedVerseChapter = v.chapterNumber
                storedVerseNumber = v.verseNumber
                storedVerseText = v.verseText
                mirrorVerseToAppGroup(book: v.bookName, chapter: v.chapterNumber, verse: v.verseNumber, text: v.verseText)
            }
            nextRefreshTimer?.invalidate()
            nextRefreshTimer = nil
            VOTDNotificationScheduler.cancel()
        } else {
            scheduleNextVerseRefreshTimer()
            updateRefreshNotificationSchedule()
        }
        updateNextDescription()
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
    }

    // MARK: - Internal helpers

    private func mirrorVerseToAppGroup(book: String, chapter: Int, verse: Int, text: String) {
        guard let shared = sharedDefaults else { return }
        shared.set(book, forKey: AppStorageKey.verseOfDayBook)
        shared.set(chapter, forKey: AppStorageKey.verseOfDayChapter)
        shared.set(verse, forKey: AppStorageKey.verseOfDayNumber)
        shared.set(text, forKey: AppStorageKey.verseOfDayText)
        DebouncedWidgetReloader.shared.reload(kind: "VerseWidget")
    }

    private func mirrorScheduleToAppGroup() {
        guard let shared = sharedDefaults else { return }
        shared.set(refreshFrequencyRaw, forKey: AppStorageKey.verseOfDayRefreshFrequency)
        shared.set(votdRefresh1Hour, forKey: AppStorageKey.verseOfDayRefresh1Hour)
        shared.set(votdRefresh1Minute, forKey: AppStorageKey.verseOfDayRefresh1Minute)
        shared.set(votdRefresh2Hour, forKey: AppStorageKey.verseOfDayRefresh2Hour)
        shared.set(votdRefresh2Minute, forKey: AppStorageKey.verseOfDayRefresh2Minute)
    }

    @discardableResult
    private func loadRandomVerse(excluding excludedVerse: HomeVerseRef? = nil) -> Bool {
        guard !paused else { return false }
        guard let selection = chooseVerse(excluding: excludedVerse) else { return false }

        let ref = HomeVerseRef(
            bookName: selection.bookName,
            chapterNumber: selection.chapterNumber,
            verseNumber: selection.verseNumber,
            verseText: selection.text
        )
        apply(ref)
        VerseOfDaySelector.History.record(selection)
        return true
    }

    /// Picks a verse that isn't the current one and wasn't shown recently. The scored pool makes
    /// this instant; until it's ready the Bible is scanned directly, as before.
    private func chooseVerse(excluding current: HomeVerseRef?) -> VerseOfDaySelector.Selection? {
        let history = VerseOfDaySelector.History.recent()

        if verseScopeRaw == VerseOfDaySelector.Scope.favorites.rawValue {
            let selections = favoriteSelections
            let recent = Set(history.suffix(min(VerseOfDaySelector.History.capacity, selections.count / 2)))
            return selections.filter { !$0.matches(current) && !recent.contains($0.historyKey) }.randomElement()
                ?? selections.filter { !$0.matches(current) }.randomElement()
        }

        let key = VerseOfDaySelector.poolKey(scopeRaw: verseScopeRaw, specificBook: verseSpecificBook)

        if let pool = selectionPool, pool.key == key {
            // In a small scope, avoiding 60 recent verses could leave almost nothing to pick.
            let recent = Set(history.suffix(min(VerseOfDaySelector.History.capacity, pool.count / 2)))
            return pool.pick(avoiding: { $0.matches(current) || recent.contains($0.historyKey) })
                ?? pool.pick(avoiding: { $0.matches(current) })
        }

        warmSelectionPool()
        let allBooks = BibleData.books
        guard !allBooks.isEmpty else { return nil }

        let recent = Set(history)
        return VerseOfDaySelector.select(
            from: allBooks,
            scopeRaw: verseScopeRaw,
            specificBook: verseSpecificBook,
            avoiding: { $0.matches(current) || recent.contains($0.historyKey) }
        ) ?? VerseOfDaySelector.select(
            from: allBooks,
            scopeRaw: verseScopeRaw,
            specificBook: verseSpecificBook,
            avoiding: { $0.matches(current) }
        )
    }

    private func apply(_ ref: HomeVerseRef) {
        verse = ref
        storedVerseBook = ref.bookName
        storedVerseChapter = ref.chapterNumber
        storedVerseNumber = ref.verseNumber
        storedVerseText = ref.verseText
        // The widget favors itself in Smart Stacks for a while after a new verse.
        sharedDefaults?.set(Date(), forKey: AppStorageKey.verseOfDayChangedAt)
        mirrorVerseToAppGroup(book: ref.bookName, chapter: ref.chapterNumber, verse: ref.verseNumber, text: ref.verseText)
    }

    // Centralized schedule helpers

    private func nextAutoRefreshDate(from now: Date = Date()) -> Date {
        VOTDSchedule.nextAutoRefreshDate(
            frequency: VOTDRefreshFrequency(rawValue: refreshFrequencyRaw) ?? .custom,
            first: (votdRefresh1Hour, votdRefresh1Minute),
            second: (votdRefresh2Hour, votdRefresh2Minute),
            from: now
        )
    }

    private func updateNextDescription() {
        if paused {
            nextRefreshDescription = "Locked verses do not refresh automatically."
            return
        }
        nextRefreshDescription = VOTDSchedule.nextAutoRefreshDescription(
            frequency: VOTDRefreshFrequency(rawValue: refreshFrequencyRaw) ?? .custom,
            first: (votdRefresh1Hour, votdRefresh1Minute),
            second: (votdRefresh2Hour, votdRefresh2Minute)
        )
    }

    private func scheduleNextVerseRefreshTimer() {
        nextRefreshTimer?.invalidate()
        guard !paused else { return }
        let next = nextAutoRefreshDate()
        let interval = max(1, next.timeIntervalSinceNow)
        nextRefreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.loadRandomVerse()
                self.updateNextDescription()
                self.scheduleNextVerseRefreshTimer()
            }
        }
        if let t = nextRefreshTimer {
            RunLoop.main.add(t, forMode: .common)
        }
    }

    // Expose handlers for setting changes
    func refreshScheduleChanged() {
        mirrorScheduleToAppGroup()
        DebouncedWidgetReloader.shared.reload(kind: "VerseWidget")
        updateNextDescription()
        scheduleNextVerseRefreshTimer()
        updateRefreshNotificationSchedule()
    }

    private func updateRefreshNotificationSchedule() {
        guard refreshNotificationsEnabled, !paused else {
            VOTDNotificationScheduler.cancel()
            return
        }

        Task {
            await VOTDNotificationScheduler.schedule(
                frequency: VOTDRefreshFrequency(rawValue: refreshFrequencyRaw) ?? .custom,
                first: (votdRefresh1Hour, votdRefresh1Minute),
                second: (votdRefresh2Hour, votdRefresh2Minute)
            )
        }
    }
}

private extension VerseOfDaySelector.Selection {
    func matches(_ verse: HomeVerseRef?) -> Bool {
        guard let verse else { return false }
        return bookName == verse.bookName
            && chapterNumber == verse.chapterNumber
            && verseNumber == verse.verseNumber
    }
}
