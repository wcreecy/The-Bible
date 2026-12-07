import Foundation
import Observation

@MainActor
@Observable
final class StatsViewModel {
    // Your Week
    var activeReadingDaysThisWeek: Int = 0
    var chaptersFinishedThisWeek: Int = 0

    /// Chapters with every verse read.
    var chaptersCompleted: Int = 0
    /// Chapters with some verses read but not all of them yet.
    var chaptersInProgress: Int = 0
    var booksCompleted: Int = 0
    var totalBooks: Int = 0
    var totalChapters: Int = 0

    // Verse-level overall progress
    var totalVerses: Int = 0
    var completedVerses: Int = 0

    // Per-book progress: chapters read of the total, and the share of its verses read
    var bookProgress: [String: (read: Int, total: Int, fraction: Double)] = [:]

    var readingInsights = ReadingInsights()

    // MARK: - Refresh scheduling

    /// Reading progress changes often while reading, and each change posts a stats
    /// notification. Rebuilding everything is expensive, so updates are coalesced and only
    /// applied while Stats is on screen; changes made while it's hidden are applied when
    /// it next appears.
    @ObservationIgnored private var observationTask: Task<Void, Never>?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var isVisible = false
    @ObservationIgnored private var isStale = true
    /// The local day of the last refresh. The weekly and 7-day figures count back from today,
    /// so a new day needs a refresh even when no data changed.
    @ObservationIgnored private var lastRefreshDay: Date?
    private static let refreshDelay: Duration = .milliseconds(500)

    /// Call when Stats appears. Refreshes now if anything changed while it was hidden,
    /// and returns whether it did.
    @discardableResult
    func start() -> Bool {
        isVisible = true
        startObservingIfNeeded()
        if lastRefreshDay != Calendar.autoupdatingCurrent.startOfDay(for: Date()) {
            isStale = true
        }
        guard isStale else { return false }
        refreshAll()
        return true
    }

    /// Call when Stats disappears. Later changes wait until it's shown again. Observation
    /// keeps running, so changes made while hidden still mark the data stale; otherwise
    /// returning would show the old numbers until the next change arrived.
    func stop() {
        isVisible = false
        if pendingRefresh != nil {
            pendingRefresh?.cancel()
            pendingRefresh = nil
            isStale = true
        }
    }

    private func startObservingIfNeeded() {
        guard observationTask == nil else { return }
        observationTask = Task { [weak self] in
            await withTaskGroup(of: Void.self) { group in
                // Days read and verses seen both post this notification.
                for name in [Notification.Name.bibleStatsExternallyUpdated, .chapterProgressChanged] {
                    group.addTask { @MainActor [weak self] in
                        for await _ in NotificationCenter.default.notifications(named: name) {
                            self?.statsDidChange()
                        }
                    }
                }
            }
        }
    }

    private func statsDidChange() {
        isStale = true
        guard isVisible, pendingRefresh == nil else { return }
        pendingRefresh = Task { [weak self] in
            try? await Task.sleep(for: Self.refreshDelay)
            guard !Task.isCancelled, let self else { return }
            self.pendingRefresh = nil
            self.refreshAll()
        }
    }

    deinit {
        observationTask?.cancel()
        pendingRefresh?.cancel()
    }

    // MARK: - Public refresh entry point

    func refreshAll() {
        AppPerformance.measure("StatsRefresh") {
            refreshAllImpl()
        }
    }

    private func refreshAllImpl() {
        isStale = false
        let calendar = ActivityDayStore.calendar
        let now = Date()
        lastRefreshDay = calendar.startOfDay(for: now)
        let snapshot = BibleStatsStore.shared.statisticsSnapshot()
        let days = ActivityDayStore.reading.load()

        activeReadingDaysThisWeek = days.days(inLast: 7, now: now, calendar: calendar)
        chaptersFinishedThisWeek = Self.chaptersFinished(
            snapshot.chapterCompletionDates,
            inLast: 7,
            now: now,
            calendar: calendar
        )
        computeBibleProgress(snapshot: snapshot)
        readingInsights = ReadingInsightsCalculator.calculate(days: days, now: now, calendar: calendar)
    }

    /// Chapters finished for the first time in the `count` days ending today.
    static func chaptersFinished(
        _ completionDates: [String: Date],
        inLast count: Int,
        now: Date,
        calendar: Calendar
    ) -> Int {
        guard let start = calendar.date(byAdding: .day, value: -(count - 1), to: calendar.startOfDay(for: now)) else {
            return 0
        }
        return completionDates.values.filter { $0 >= start && $0 <= now }.count
    }

    // MARK: - Books

    /// Every book in canonical order, falling back to the built-in list before the text loads.
    var orderedBookNames: [String] {
        if !BibleData.books.isEmpty {
            return BibleData.books.map { $0.name }
        }
        return BibleCanon.canonicalOrder()
    }

    // MARK: - Compute helpers

    private func computeBibleProgress(snapshot: BibleStatsStore.StatisticsSnapshot) {
        let books = BibleData.books
        totalBooks = books.count
        totalChapters = books.reduce(0) { $0 + $1.chapters.count }

        var completedBooks = 0
        var completedChapters = 0
        var startedChapters = 0
        var verseCount = 0
        var completedVerseCount = 0
        var progress: [String: (read: Int, total: Int, fraction: Double)] = [:]

        for book in books {
            var allChaptersComplete = true
            var completedChaptersInBook = 0
            var versesInBook = 0
            var readVersesInBook = 0
            for chap in book.chapters {
                let chapterVerseCount = chap.verses.count
                let key = "\(book.name):\(chap.number)"
                let seen = snapshot.seenVersesByChapter[key, default: []]
                let validSeenCount = chapterVerseCount > 0
                    ? seen.filter { (1...chapterVerseCount).contains($0) }.count
                    : 0
                let isComplete = chapterVerseCount > 0 && validSeenCount >= chapterVerseCount

                verseCount += chapterVerseCount
                completedVerseCount += min(chapterVerseCount, validSeenCount)
                versesInBook += chapterVerseCount
                readVersesInBook += min(chapterVerseCount, validSeenCount)
                if isComplete {
                    completedChapters += 1
                    completedChaptersInBook += 1
                } else {
                    allChaptersComplete = false
                    if validSeenCount > 0 { startedChapters += 1 }
                }
            }
            if allChaptersComplete { completedBooks += 1 }

            // The ring follows verses, so a book read partway through doesn't show as 0%.
            let chapterCount = max(1, book.chapters.count)
            progress[book.name] = (
                completedChaptersInBook,
                chapterCount,
                versesInBook > 0 ? Double(readVersesInBook) / Double(versesInBook) : 0
            )
        }

        chaptersCompleted = completedChapters
        chaptersInProgress = startedChapters
        booksCompleted = completedBooks

        // Ensure placeholder entries for any missing books
        let orderedAllBooks: [String] = {
            if !BibleData.books.isEmpty { return BibleData.books.map { $0.name } }
            return BibleCanon.canonicalOrder()
        }()
        for name in orderedAllBooks {
            if progress[name] == nil {
                progress[name] = (0, 1, 0.0)
            }
        }
        bookProgress = progress
        totalVerses = verseCount
        completedVerses = completedVerseCount
    }
}
