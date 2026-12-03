import Foundation
import Observation

@MainActor
@Observable
final class StatsViewModel {
    // Session-derived scoped datasets
    var perBookAllTimeSessionTotals: [String: Int] = [:] // sessions within retention
    var perBookMonthTotals: [String: Int] = [:]           // sessions in current month
    var perBookLast7Totals: [String: Int] = [:]           // sessions in last 7 days

    // Derived
    var thisWeekSeconds: Int = 0
    var lastWeekSeconds: Int = 0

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

    // Charts datasets and consistency
    var last7Daily: [(date: Date, seconds: Int)] = []
    var dailyAverageSessionsLast7: [(date: Date, seconds: Int)] = []
    var avgSessionSecondsLast7: Int = 0

    var readingInsights = ReadingInsights()

    // MARK: - Card scopes and the series behind them
    //
    // The Totals, Old/New Testament and Genre cards each have their own time scope. Changing a
    // scope, or any refresh of the underlying data, recomputes that card's numbers.

    var timeScopeTotals: StatsTimeScope = .allTime { didSet { recomputeTotalsCard() } }
    var timeScopeGenre: StatsTimeScope = .allTime { didSet { recomputeGenreCard() } }

    // Totals card
    private(set) var totalsDaily: [(date: Date, seconds: Int)] = []
    private(set) var allTimeAggregation: StatsSeriesBuilder.Aggregation = .daily
    private(set) var activeDaysInScope: Int = 0
    private(set) var avgSecondsPerActiveBucketInScope: Int = 0
    private(set) var topBookInScope: String = "—"

    // Old/New Testament card
    private(set) var otSeconds: Int = 0
    private(set) var ntSeconds: Int = 0

    // Genre card
    private(set) var perGenreTotals: [(genre: String, seconds: Int)] = []

    // MARK: - Refresh scheduling

    /// Reading saves its time about every 15 seconds and each save posts a stats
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
                // Session appends and reading-time saves both post this notification.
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
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = TimeZone.autoupdatingCurrent
        let now = Date()
        lastRefreshDay = calendar.startOfDay(for: now)
        let snapshot = BibleStatsStore.shared.statisticsSnapshot()
        let sessions = ReadingSessionsStore.shared.allSessions().filter(ReadingSessionsStore.isValid)

        refreshTotals(snapshot: snapshot, now: now, calendar: calendar)
        refreshChartsAndMonth(snapshot: snapshot, sessions: sessions, now: now, calendar: calendar)
        refreshSessionScopedPerBook(snapshot: snapshot, now: now, calendar: calendar)
        computeBibleProgress(snapshot: snapshot)
        readingInsights = ReadingInsightsCalculator.calculate(
            dailyTotals: snapshot.dailyTotals,
            sessions: sessions,
            now: now,
            calendar: calendar
        )
        recomputeScopedCards()
    }

    // MARK: - Data refresh internals

    private func refreshTotals(
        snapshot: BibleStatsStore.StatisticsSnapshot,
        now: Date,
        calendar: Calendar
    ) {
        let dailyTotals = snapshot.dailyTotals
        let startOfToday = calendar.startOfDay(for: now)

        // This week (rolling 7 local days including today) from synced daily totals
        do {
            var total = 0
            for i in 0..<7 {
                if let d = calendar.date(byAdding: .day, value: -i, to: startOfToday) {
                    let key = BibleStatsStore.isoDateString(d, calendar: calendar)
                    total += max(0, dailyTotals[key, default: 0])
                }
            }
            thisWeekSeconds = total
        }

        // Last week rolling window (7 days immediately prior)
        do {
            var total = 0
            for i in 7..<14 {
                if let d = calendar.date(byAdding: .day, value: -i, to: startOfToday) {
                    let key = BibleStatsStore.isoDateString(d, calendar: calendar)
                    total += max(0, dailyTotals[key, default: 0])
                }
            }
            lastWeekSeconds = total
        }
    }

    private func refreshChartsAndMonth(
        snapshot: BibleStatsStore.StatisticsSnapshot,
        sessions: [ReadingSessionsStore.Session],
        now: Date,
        calendar: Calendar
    ) {
        let dailyTotals = snapshot.dailyTotals
        let startOfToday = calendar.startOfDay(for: now)
        // Last 7 days daily bars from synced daily totals
        do {
            var days: [(Date, Int)] = []
            for i in stride(from: 6, through: 0, by: -1) {
                if let d = calendar.date(byAdding: .day, value: -i, to: startOfToday) {
                    let key = BibleStatsStore.isoDateString(d, calendar: calendar)
                    days.append((d, max(0, dailyTotals[key, default: 0])))
                }
            }
            last7Daily = days
        }

        // Sessions-based cards (keep as session analytics)
        let cutoff = ReadingSessionsStore.startDate(forLastDays: 7, now: now, calendar: calendar)
        let sessionsIn7Days = sessions.filter { $0.end >= cutoff }
            .sorted { $0.end < $1.end }
        avgSessionSecondsLast7 = StatsSeriesBuilder.averageSessionLength(sessions: sessionsIn7Days)
        dailyAverageSessionsLast7 = StatsSeriesBuilder.dailyAverageSessionLengths(
            sessions: sessionsIn7Days,
            days: 7,
            now: now,
            calendar: calendar
        )
    }

    private func refreshSessionScopedPerBook(
        snapshot: BibleStatsStore.StatisticsSnapshot,
        now: Date,
        calendar: Calendar
    ) {
        // REVISED: Build per-book maps from BibleStatsStore daily totals (not sessions)
        let startOfToday = calendar.startOfDay(for: now)

        // Daily per-book map: ["yyyy-MM-dd": [book: seconds]]
        let dailyByBook = snapshot.dailyTotalsByBook

        func sumPerBook(for keys: [String]) -> [String: Int] {
            var map: [String: Int] = [:]
            for k in keys {
                if let perBook = dailyByBook[k] {
                    for (book, sec) in perBook {
                        map[book, default: 0] += max(0, sec)
                    }
                }
            }
            return map
        }

        // All-time per-book derived by summing all dailyByBook entries (ensures seconds + prevents legacy drift),
        // plus reading older than the retention cutoff, which is kept in the archive.
        do {
            var allTimeMap = BibleStatsStore.shared.archivedBookTotals()
            for (_, perBook) in dailyByBook {
                for (book, sec) in perBook {
                    allTimeMap[book, default: 0] += max(0, sec)
                }
            }
            perBookAllTimeSessionTotals = allTimeMap
        }

        // Last 7 days (including today)
        var last7Keys: [String] = []
        for i in 0..<7 {
            if let d = calendar.date(byAdding: .day, value: -i, to: startOfToday) {
                last7Keys.append(BibleStatsStore.isoDateString(d, calendar: calendar))
            }
        }
        perBookLast7Totals = sumPerBook(for: last7Keys)

        // This month
        let monthKeys = BibleStatsStore.isoKeysForMonth(containing: now, calendar: calendar)
        perBookMonthTotals = sumPerBook(for: monthKeys)
    }

    // MARK: - Scoped cards

    /// Every book in canonical order, falling back to the built-in list before the text loads.
    var orderedBookNames: [String] {
        if !BibleData.books.isEmpty {
            return BibleData.books.map { $0.name }
        }
        return BibleCanon.canonicalOrder()
    }

    func perBookTotals(for scope: StatsTimeScope) -> [String: Int] {
        switch scope {
        case .allTime: return perBookAllTimeSessionTotals
        case .thisMonth: return perBookMonthTotals
        case .last7: return perBookLast7Totals
        }
    }

    private var totalsScopedPerBookTotals: [String: Int] { perBookTotals(for: timeScopeTotals) }
    private var genreScopedPerBookTotals: [String: Int] { perBookTotals(for: timeScopeGenre) }

    var totalsScopedTotalSeconds: Int {
        totalsScopedPerBookTotals.values.reduce(0, +)
    }

    /// Every book with its seconds in the Totals scope, in canonical order or most read first.
    func totalsScopedRows(sortedBy sortMode: StatsSortMode) -> [(book: String, seconds: Int)] {
        let canonical = orderedBookNames
        let canonicalPos = Dictionary(uniqueKeysWithValues: canonical.enumerated().map { ($1, $0) })
        let all: [(book: String, seconds: Int)] = canonical.map { name in
            (book: name, seconds: totalsScopedPerBookTotals[name, default: 0])
        }

        switch sortMode {
        case .canonical:
            return all
        case .mostRead:
            return all.sorted { lhs, rhs in
                if lhs.seconds == rhs.seconds {
                    return (canonicalPos[lhs.book] ?? .max) < (canonicalPos[rhs.book] ?? .max)
                }
                return lhs.seconds > rhs.seconds
            }
        }
    }

    /// The books in one genre with their seconds in the Genre scope.
    func genreDetailRows(for genre: BibleBookGroup) -> [(book: String, seconds: Int)] {
        let totals = genreScopedPerBookTotals
        return orderedBookNames
            .filter { BibleBookGroup.containing($0) == genre }
            .map { name in (book: name, seconds: totals[name, default: 0]) }
    }

    var topBookThisWeek: String? {
        guard let topBook = perBookLast7Totals.max(by: { lhs, rhs in
            if lhs.value == rhs.value { return lhs.key > rhs.key }
            return lhs.value < rhs.value
        }), topBook.value > 0 else {
            return nil
        }

        return topBook.key
    }

    var activeReadingDaysThisWeek: Int {
        last7Daily.reduce(into: 0) { count, day in
            if day.seconds > 0 {
                count += 1
            }
        }
    }

    /// Recomputes both scoped cards, after a refresh or when the screen reappears.
    func recomputeScopedCards() {
        recomputeTotalsCard()
        recomputeGenreCard()
    }

    private func recomputeTotalsCard() {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = TimeZone.autoupdatingCurrent
        let chart = StatsTotalsSeries.chart(
            scope: timeScopeTotals,
            dailyTotals: BibleStatsStore.shared.loadDailyTotals(),
            yearlyArchive: BibleStatsStore.shared.loadReadingHistoryArchive()?.years ?? [:],
            now: Date(),
            calendar: calendar
        )
        totalsDaily = chart.points
        allTimeAggregation = chart.aggregation
        activeDaysInScope = StatsTotalsSeries.activeBuckets(in: chart.points)
        avgSecondsPerActiveBucketInScope = StatsTotalsSeries.averageSecondsPerActiveBucket(in: chart.points)
        topBookInScope = StatsTotalsSeries.topBook(in: totalsScopedPerBookTotals)
    }

    /// The Genre card also shows the Old and New Testament split, for the same scope.
    private func recomputeGenreCard() {
        let totals = genreScopedPerBookTotals
        perGenreTotals = StatsSeriesBuilder.computeGenreTotals(from: totals).map { ($0.genre, $0.seconds) }
        let split = BibleStatsStore.shared.splitOTNT(totals: totals)
        otSeconds = split.ot
        ntSeconds = split.nt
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
