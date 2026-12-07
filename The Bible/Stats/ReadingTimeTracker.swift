import Foundation

/// Times reading while a chapter is open, so a day counts as read once it has a minute
/// (`ActivityDayStore.reading`). The time itself isn't kept. Nothing observes this directly;
/// views refresh from `bibleStatsExternallyUpdated` instead.
@MainActor
final class ReadingTimeTracker {
    static let shared = ReadingTimeTracker()

    private let clock = ContinuousClock()
    private let persistInterval: TimeInterval = 15

    private var currentBook: String?
    private var currentChapterNumber: Int?
    private var segmentStartDate: Date?
    private var checkpointDate: Date?
    private var checkpointInstant: ContinuousClock.Instant?
    private var fractionalSeconds: Double = 0
    private var unpersistedSeconds: Int = 0
    private var unpersistedStartDate: Date?
    private var tickerTask: Task<Void, Never>?
    private var lastPersist: Date = .distantPast

    private(set) var isPaused = false

    private init() {}

    func start(bookName: String, chapter: Int? = nil) {
        guard !bookName.isEmpty else { return }

        if currentBook == bookName {
            if let chapter, chapter != currentChapterNumber {
                changeLocation(to: bookName, chapter: chapter)
            }
            return
        }

        closeActiveSegment()
        currentBook = bookName
        currentChapterNumber = chapter
        isPaused = false
        beginActiveSegment()
    }

    func changeBook(to bookName: String, chapter: Int? = nil) {
        guard !bookName.isEmpty else { return }
        changeLocation(to: bookName, chapter: chapter)
    }

    func setCurrentLocation(bookName: String, chapter: Int) {
        guard currentBook != bookName || currentChapterNumber != chapter else { return }
        changeLocation(to: bookName, chapter: chapter)
    }

    func stopAndFlush() {
        closeActiveSegment()
        stopTicker()
        currentBook = nil
        currentChapterNumber = nil
        isPaused = false
    }

    func pause() {
        guard !isPaused else { return }
        closeActiveSegment()
        stopTicker()
        isPaused = true
    }

    func resume() {
        guard isPaused, currentBook != nil else { return }
        isPaused = false
        beginActiveSegment()
    }

    private func changeLocation(to bookName: String, chapter: Int?) {
        let wasActive = !isPaused
        closeActiveSegment()
        currentBook = bookName
        currentChapterNumber = chapter

        if wasActive {
            beginActiveSegment()
        }
    }

    private func beginActiveSegment(at date: Date = Date()) {
        guard currentBook != nil, !isPaused else { return }
        segmentStartDate = date
        checkpointDate = date
        checkpointInstant = clock.now
        fractionalSeconds = 0
        unpersistedSeconds = 0
        unpersistedStartDate = date
        lastPersist = date
        startTickerIfNeeded()
    }

    private func startTickerIfNeeded() {
        guard tickerTask == nil, !isPaused else { return }
        let clock = clock
        tickerTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await clock.sleep(for: .seconds(1))
                } catch {
                    return
                }

                guard let self else { return }
                self.tick()
            }
        }
    }

    private func stopTicker() {
        tickerTask?.cancel()
        tickerTask = nil
    }

    private func tick() {
        recordElapsed()
    }

    private func recordElapsed(nowDate: Date = Date()) {
        guard currentBook != nil,
              checkpointDate != nil,
              let previousInstant = checkpointInstant,
              !isPaused else { return }

        let nowInstant = clock.now
        fractionalSeconds += Self.seconds(in: previousInstant.duration(to: nowInstant))
        let wholeSeconds = Int(fractionalSeconds.rounded(.down))
        fractionalSeconds -= Double(wholeSeconds)
        checkpointDate = nowDate
        checkpointInstant = nowInstant

        guard wholeSeconds > 0 else { return }
        unpersistedSeconds += wholeSeconds

        if nowDate.timeIntervalSince(lastPersist) >= persistInterval {
            persistPending(through: nowDate)
            lastPersist = nowDate
        }
    }

    private func closeActiveSegment() {
        guard currentBook != nil, segmentStartDate != nil else {
            clearSegmentState()
            return
        }

        // The reading position itself is recorded by the reader (ReadingPositionStore),
        // which knows the verse.
        recordElapsed()
        persistPending(through: checkpointDate ?? Date())
        clearSegmentState()
    }

    private func clearSegmentState() {
        segmentStartDate = nil
        checkpointDate = nil
        checkpointInstant = nil
        fractionalSeconds = 0
        unpersistedSeconds = 0
        unpersistedStartDate = nil
    }

    private func persistPending(through end: Date) {
        guard unpersistedSeconds > 0, let start = unpersistedStartDate else { return }
        for allocation in Self.dailyAllocations(seconds: unpersistedSeconds, from: start, to: end) {
            ActivityDayStore.reading.addTime(allocation.seconds, on: allocation.date)
        }
        unpersistedSeconds = 0
        unpersistedStartDate = end
    }

    private static func seconds(in duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }

    static func dailyAllocations(
        seconds: Int,
        from start: Date,
        to end: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [(date: Date, seconds: Int)] {
        guard seconds > 0, end > start else { return [] }
        let intervals = splitAtMidnight(from: start, to: end, calendar: calendar)
        guard intervals.count > 1 else { return [(start, seconds)] }

        let wallDuration = max(end.timeIntervalSince(start), 0.001)
        var remaining = seconds
        return intervals.enumerated().map { index, interval in
            let allocated: Int
            if index == intervals.index(before: intervals.endIndex) {
                allocated = remaining
            } else {
                let fraction = interval.end.timeIntervalSince(interval.start) / wallDuration
                allocated = min(remaining, max(0, Int((Double(seconds) * fraction).rounded())))
            }
            remaining -= allocated
            return (interval.start, allocated)
        }.filter { $0.seconds > 0 }
    }

    static func splitAtMidnight(
        from start: Date,
        to end: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [(start: Date, end: Date)] {
        guard end > start else { return [] }
        let cal = calendar
        var intervals: [(Date, Date)] = []
        var cursor = start

        while let nextDay = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: cursor)), nextDay < end {
            intervals.append((cursor, nextDay))
            cursor = nextDay
        }
        intervals.append((cursor, end))
        return intervals
    }
}
