import Foundation

/// What a day can count for. Each kind keeps its own days and streak.
enum ActivityKind: CaseIterable {
    case reading
    case prayer

    /// The synced set of days.
    var daysKey: String {
        switch self {
        case .reading: AppStorageKey.readingDaysV1
        case .prayer: AppStorageKey.prayerDaysV1
        }
    }

    /// This device's time today, until it reaches a minute. Local only.
    var progressKey: String {
        switch self {
        case .reading: AppStorageKey.readingDayProgressV1
        case .prayer: AppStorageKey.prayerDayProgressV1
        }
    }

    /// The reset that clears these days.
    var resetScope: StatsResetScope {
        switch self {
        case .reading: .reading
        case .prayer: .prayer
        }
    }

    init?(daysKey: String) {
        guard let kind = Self.allCases.first(where: { $0.daysKey == daysKey }) else { return nil }
        self = kind
    }
}

/// The days with reading or prayer, as `yyyy-MM-dd` keys.
///
/// Older versions counted minutes. Minutes add up across devices, so each device had to keep
/// its own record and every copy had to be summed without counting anything twice. A day
/// either happened or it didn't, so copies from every device simply combine.
struct ActivityDayRecord: Codable, Equatable {
    var days: Set<String> = []
    /// The longest streak in history older versions kept only as totals, whose dates are
    /// gone. The streak computed from `days` never drops below it.
    var earlierBestStreak: Int = 0

    var isEmpty: Bool { days.isEmpty && earlierBestStreak == 0 }

    init(days: Set<String> = [], earlierBestStreak: Int = 0) {
        self.days = days
        self.earlierBestStreak = earlierBestStreak
    }

    private enum CodingKeys: String, CodingKey {
        case days
        case earlierBestStreak
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        days = Set(try container.decodeIfPresent([String].self, forKey: .days) ?? [])
        earlierBestStreak = try container.decodeIfPresent(Int.self, forKey: .earlierBestStreak) ?? 0
    }

    /// Sorted, so the same days always encode to the same bytes and sync can compare them.
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(days.sorted(), forKey: .days)
        if earlierBestStreak > 0 {
            try container.encode(earlierBestStreak, forKey: .earlierBestStreak)
        }
    }

    /// Every day in either copy, and the longer earlier streak.
    func merged(with other: ActivityDayRecord) -> ActivityDayRecord {
        ActivityDayRecord(
            days: days.union(other.days),
            earlierBestStreak: max(earlierBestStreak, other.earlierBestStreak)
        )
    }

    func contains(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        days.contains(BibleStatsStore.isoDateString(date, calendar: calendar))
    }

    /// Days in a row up to today. Today adds to the run once it has counted; until then the
    /// run goes through yesterday, so an evening reading never breaks it in the morning.
    func streak(now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> ActivityStreak {
        let today = calendar.startOfDay(for: now)
        var runner = StreakRunner(best: earlierBestStreak)
        if let first = days.min(), var cursor = StatsHistoryRetention.date(fromDayKey: first, calendar: calendar) {
            cursor = calendar.startOfDay(for: cursor)
            while cursor < today {
                runner.advance(goalMet: contains(cursor, calendar: calendar))
                guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
                cursor = next
            }
        }
        let countsToday = contains(today, calendar: calendar)
        if countsToday {
            runner.advance(goalMet: true)
        }
        return ActivityStreak(current: runner.run, best: runner.best, lastRun: runner.lastRun, countsToday: countsToday)
    }

    /// How many of the `count` days ending today counted.
    func days(inLast count: Int, now: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Int {
        let today = calendar.startOfDay(for: now)
        return (0..<max(0, count)).filter { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return false }
            return contains(date, calendar: calendar)
        }.count
    }
}

/// A run of days, computed from an `ActivityDayRecord`.
struct ActivityStreak: Equatable {
    var current: Int = 0
    var best: Int = 0
    /// The most recent run that ended, or 0 if none has.
    var lastRun: Int = 0
    /// Whether today has already counted.
    var countsToday: Bool = false
}

/// The days read and prayed on this device, merged with every other device's.
///
/// A day counts once this device has a minute of reading (or prayer) on it, the same rule
/// prayer days always had, so opening the app to the reader doesn't count as reading.
/// The minutes are never synced or shown on Stats. This device keeps only today's time, for
/// the minute and Today's "pray for N minutes" step, and a running total that the Amen
/// screen uses to tell how long a prayer was.
@MainActor
final class ActivityDayStore {
    static let reading = ActivityDayStore(kind: .reading)
    static let prayer = ActivityDayStore(kind: .prayer)

    static func store(for kind: ActivityKind) -> ActivityDayStore {
        kind == .reading ? reading : prayer
    }

    /// A day counts once this much time is recorded on it.
    static let minimumSeconds = 60

    let kind: ActivityKind

    private init(kind: ActivityKind) {
        self.kind = kind
    }

    private var defaults: UserDefaults { SyncStorage.defaults }

    // MARK: - Reading

    /// Read fresh each time: a few hundred dates decode quickly, and nothing can go stale.
    func load() -> ActivityDayRecord {
        defaults.data(forKey: kind.daysKey).flatMap {
            PersistedDecoding.decode(ActivityDayRecord.self, from: $0, key: kind.daysKey, keepingUnreadableIn: defaults)
        } ?? ActivityDayRecord()
    }

    func streak(now: Date = Date()) -> ActivityStreak {
        load().streak(now: now, calendar: Self.calendar)
    }

    func counts(_ date: Date) -> Bool {
        load().contains(date, calendar: Self.calendar)
    }

    /// Weeks start on Sunday, matching the day labels on Home and Stats.
    nonisolated static var calendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 1
        return calendar
    }

    // MARK: - Recording

    /// Adds time between `start` and `end`, split at midnight, toward each day's minute.
    func addTime(from start: Date, to end: Date) {
        for interval in ReadingTimeTracker.splitAtMidnight(from: start, to: end, calendar: Self.calendar) {
            addTime(Int(interval.end.timeIntervalSince(interval.start).rounded()), on: interval.start)
        }
    }

    /// Adds `seconds` to `date`'s time on this device, and counts the day once it has a
    /// minute.
    func addTime(_ seconds: Int, on date: Date) {
        guard seconds > 0 else { return }
        let day = BibleStatsStore.isoDateString(date, calendar: Self.calendar)
        var progress = loadProgress()
        // Only the latest day is kept; earlier days have counted or never will.
        guard progress.day <= day else { return }
        if progress.day != day {
            progress = DayProgress(day: day, seconds: 0, total: progress.total)
        }
        progress.seconds += seconds
        progress.total = (progress.total ?? 0) + seconds
        if let data = try? JSONEncoder().encode(progress) {
            defaults.set(data, forKey: kind.progressKey)
        }
        if progress.seconds >= Self.minimumSeconds {
            record(dayKey: day)
        }
    }

    /// This device's time ever recorded, since the last deletion. Read as a prayer starts
    /// and again as it ends, the difference is how long it was.
    func localTotalSeconds() -> Int {
        loadProgress().total ?? 0
    }

    /// This device's time today, for Today's "pray for N minutes" step and the Amen screen.
    func secondsToday(now: Date = Date()) -> Int {
        let progress = loadProgress()
        return progress.day == BibleStatsStore.isoDateString(now, calendar: Self.calendar) ? progress.seconds : 0
    }

    /// Counts a day, such as one older versions recorded or Developer Tools fills in.
    func record(dayKey: String) {
        var record = load()
        guard record.days.insert(dayKey).inserted else { return }
        save(record)
        iCloudSyncCoordinator.shared.pushKey(kind.daysKey)
    }

    /// Adds days from another copy, such as another device's or history older versions
    /// kept. Returns whether anything was new. The caller publishes the result.
    @discardableResult
    func merge(_ other: ActivityDayRecord) -> Bool {
        let local = load()
        let merged = local.merged(with: other)
        guard merged != local else { return false }
        save(merged)
        return true
    }

    /// Clears this device's copy only. Resets clear every device through their epochs.
    func clearLocal() {
        defaults.removeObject(forKey: kind.daysKey)
        defaults.removeObject(forKey: kind.progressKey)
        notifyChanged()
    }

    private func save(_ record: ActivityDayRecord) {
        if let data = try? BibleStatsStore.encoder.encode(record) {
            defaults.set(data, forKey: kind.daysKey)
        }
        notifyChanged()
    }

    private func notifyChanged() {
        switch kind {
        case .reading: AppDataChanges.shared.bibleStatsChanged()
        case .prayer: AppDataChanges.shared.prayerStatsChanged()
        }
    }

    // MARK: - Today's time

    private struct DayProgress: Codable {
        var day: String
        var seconds: Int
        /// Every second added on this device; absent in copies saved before it was kept.
        var total: Int?
    }

    private func loadProgress() -> DayProgress {
        defaults.data(forKey: kind.progressKey)
            .flatMap { try? JSONDecoder().decode(DayProgress.self, from: $0) }
            ?? DayProgress(day: "", seconds: 0)
    }
}
