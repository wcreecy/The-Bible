import SwiftUI

/// Prayer timer stats for one moment in time, computed from the per-day totals.
struct PrayerStatsSummary {
    /// Seconds prayed on each day of the current week, Sunday first.
    var week: [(date: Date, seconds: Int)] = []
    var currentStreak: Int = 0
    var bestStreak: Int = 0
    var lastSessionSeconds: Int = 0

    var weekSeconds: Int { week.reduce(0) { $0 + $1.seconds } }
    var hasHistory: Bool { bestStreak > 0 || lastSessionSeconds > 0 }
    /// Days this week with at least a minute, the same rule as the streak and the widget's dots.
    var daysThisWeek: Int { week.filter { $0.seconds >= DailyTimeArchive.minimumStreakSeconds }.count }

    /// Days in the last `count` days, ending today, with at least a minute.
    static func activeDays(
        inLast count: Int,
        dailyTotals: [String: Int],
        now: Date = Date(),
        calendar: Calendar = weekCalendar
    ) -> Int {
        let today = calendar.startOfDay(for: now)
        return (0..<max(0, count)).filter { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: today) else { return false }
            return dailyTotals[BibleStatsStore.isoDateString(date, calendar: calendar), default: 0]
                >= DailyTimeArchive.minimumStreakSeconds
        }.count
    }

    /// Weeks start on Sunday, matching the card's day labels.
    static var weekCalendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 1
        return calendar
    }

    /// Builds the summary from per-day totals. Streaks continue from the archive's saved
    /// run, so days removed by the retention cutoff still count.
    static func make(
        dailyTotals totals: [String: Int],
        archive: DailyTimeArchive?,
        lastSessionSeconds: Int = 0,
        now: Date = Date(),
        calendar cal: Calendar = weekCalendar
    ) -> PrayerStatsSummary {
        let minimum = DailyTimeArchive.minimumStreakSeconds
        let today = cal.startOfDay(for: now)
        var summary = PrayerStatsSummary()
        summary.lastSessionSeconds = lastSessionSeconds

        if let interval = cal.dateInterval(of: .weekOfYear, for: now) {
            summary.week = (0..<7).compactMap { offset in
                guard let date = cal.date(byAdding: .day, value: offset, to: interval.start) else { return nil }
                return (date, totals[BibleStatsStore.isoDateString(date, calendar: cal), default: 0])
            }
        }

        func metMinimum(on date: Date) -> Bool {
            totals[BibleStatsStore.isoDateString(date, calendar: cal), default: 0] >= minimum
        }

        // Walk forward from the archive's cutoff, or from the first recorded day.
        var runner = StreakRunner()
        var cursor = today
        if let archive, let cutoff = StatsHistoryRetention.date(fromDayKey: archive.cutoff, calendar: cal) {
            cursor = cal.startOfDay(for: cutoff)
            runner = StreakRunner(run: archive.streakRunAtCutoff, best: archive.bestStreak)
        } else if let earliest = totals.keys.min(),
                  let earliestDate = StatsHistoryRetention.date(fromDayKey: earliest, calendar: cal) {
            cursor = cal.startOfDay(for: earliestDate)
        }
        while cursor < today {
            runner.advance(goalMet: metMinimum(on: cursor))
            guard let next = cal.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }

        // Today counts once its minimum is met; until then the streak runs through yesterday.
        if metMinimum(on: today) {
            runner.advance(goalMet: true)
        }
        summary.currentStreak = runner.run
        summary.bestStreak = runner.best
        return summary
    }
}

/// What a timer session is for. Each kind keeps its own stats, so study time never
/// counts toward prayer streaks (or the reverse). Only prayer timers start now; `study` stays
/// for the history, sync, and backups of study timers from earlier versions.
nonisolated enum PrayerTimerKind: String, CaseIterable, Identifiable, Sendable {
    case prayer
    case study

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: "Prayer"
        case .study: "Study"
        }
    }

    var systemImage: String {
        switch self {
        case .prayer: "hands.sparkles.fill"
        case .study: "graduationcap.fill"
        }
    }

    /// Name shown in the Live Activity.
    var sessionName: String { "\(title) Timer" }
    var finishedTitle: String { "\(title) Timer Finished" }
    var finishedMessage: String { "Your \(title.lowercased()) timer has finished." }

    /// Prayer keeps the keys it has always used, so existing history stays prayer.
    var contributionsKey: String {
        switch self {
        case .prayer: "prayerContributionsV1"
        case .study: "studyContributionsV1"
        }
    }

    var lastSessionKey: String {
        switch self {
        case .prayer: "prayerLastSessionV1"
        case .study: "studyLastSessionV1"
        }
    }

    /// Days older than the retention cutoff, folded into running totals.
    var archiveKey: String {
        switch self {
        case .prayer: "prayerHistoryArchiveV1"
        case .study: "studyHistoryArchiveV1"
        }
    }
}

extension Notification.Name {
    /// Posted when prayer or study stats change, locally or from another device.
    static let prayerStatsUpdated = Notification.Name("prayerStatsUpdated")
}

/// Time spent with the timer counting down for one kind of session (prayer or study),
/// per local day. Only active time
/// counts: paused time is left out, like the Apple Health mindful minutes.
///
/// Synced through iCloud key-value storage. Like reading time, each device records
/// under its own ID (day → device → seconds), so merging takes the larger value per
/// device and never double-counts. See `iCloudSyncCoordinator+Prayer`.
@MainActor
final class PrayerStatsStore {
    /// Prayer sessions.
    static let shared = PrayerStatsStore(kind: .prayer)
    /// Study sessions.
    static let study = PrayerStatsStore(kind: .study)

    static let all = [shared, study]

    static func store(for kind: PrayerTimerKind) -> PrayerStatsStore {
        kind == .prayer ? shared : study
    }

    /// The store that syncs under the given iCloud key, if any.
    static func store(owningKey key: String) -> PrayerStatsStore? {
        all.first { $0.contributionsKey == key || $0.lastSessionKey == key || $0.archiveKey == key }
    }

    let kind: PrayerTimerKind

    private init(kind: PrayerTimerKind) {
        self.kind = kind
    }

    var contributionsKey: String { kind.contributionsKey }
    var lastSessionKey: String { kind.lastSessionKey }
    var archiveKey: String { kind.archiveKey }

    var history: DailyTimeHistory {
        DailyTimeHistory(contributionsKey: contributionsKey, archiveKey: archiveKey)
    }

    /// Seconds per day per device.
    typealias Contributions = DailyTimeArchive.Contributions

    /// The most recent session on any device; the latest one wins when merging.
    struct LastSession: Codable, Equatable {
        var seconds: Int
        var endedAt: Date
    }

    /// A day counts toward the prayer streak once this much time is recorded.
    static let minimumStreakSeconds = DailyTimeArchive.minimumStreakSeconds

    // Written by the first, device-only version; moved into the synced keys on first load.
    private let legacyDailyKey = "prayerDailySecondsV1"
    private let legacyLastSessionKey = "prayerLastSessionSeconds"

    private var defaults: UserDefaults { SyncStorage.defaults }

    private var calendar: Calendar { PrayerStatsSummary.weekCalendar }

    // MARK: - Storage

    func loadContributions() -> Contributions {
        migrateLegacyIfNeeded()
        guard let data = defaults.data(forKey: contributionsKey) else { return [:] }
        return PersistedDecoding.decode(Contributions.self, from: data, key: contributionsKey, keepingUnreadableIn: defaults) ?? [:]
    }

    func saveContributions(_ contributions: Contributions) {
        if let data = try? JSONEncoder().encode(contributions) {
            defaults.set(data, forKey: contributionsKey)
        }
    }

    func loadLastSession() -> LastSession? {
        migrateLegacyIfNeeded()
        guard let data = defaults.data(forKey: lastSessionKey) else { return nil }
        return PersistedDecoding.decode(LastSession.self, from: data, key: lastSessionKey, keepingUnreadableIn: defaults)
    }

    func saveLastSession(_ session: LastSession) {
        if let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: lastSessionKey)
        }
    }

    /// Seconds per day, summed across devices. Days older than the retention cutoff are only
    /// in the archive.
    func dailySeconds() -> [String: Int] {
        loadContributions().mapValues { devices in devices.values.reduce(0) { $0 + max(0, $1) } }
    }

    /// Seconds this device recorded on `date`'s day and the days after it. Read as a prayer
    /// starts and again as it ends, the difference is the time the prayer counted, timer and
    /// untimed alike, exactly as Stats has it.
    func deviceSeconds(onOrAfter date: Date) -> Int {
        let firstDay = BibleStatsStore.isoDateString(date, calendar: calendar)
        let device = BibleStatsStore.shared.installationID
        // ISO dates sort as strings.
        return loadContributions()
            .filter { $0.key >= firstDay }
            .reduce(0) { $0 + max(0, $1.value[device] ?? 0) }
    }

    /// Seconds recorded today on every device, as Stats shows it.
    func secondsToday(now: Date = Date()) -> Int {
        dailySeconds()[BibleStatsStore.isoDateString(now, calendar: calendar), default: 0]
    }

    /// Every recorded second, including archived days.
    var allTimeSeconds: Int {
        dailySeconds().values.reduce(0, +) + (history.loadArchive()?.totalSeconds ?? 0)
    }

    /// Folds days older than the retention cutoff into the archive and syncs both records
    /// if anything moved. Safe to call often; it only does work once a month.
    func compactHistoryIfNeeded(now: Date = Date()) {
        var contributions = loadContributions()
        guard !contributions.isEmpty, history.compact(&contributions, now: now) else { return }
        saveContributions(contributions)
        iCloudSyncCoordinator.shared.pushKey(archiveKey)
        iCloudSyncCoordinator.shared.pushKey(contributionsKey)
        AppDataChanges.shared.prayerStatsChanged()
    }

    private func migrateLegacyIfNeeded() {
        // Only prayer existed in the legacy format.
        guard kind == .prayer else { return }
        if let data = defaults.data(forKey: legacyDailyKey) {
            defaults.removeObject(forKey: legacyDailyKey)
            let legacy = PersistedDecoding.decode([String: Int].self, from: data, name: legacyDailyKey) ?? [:]
            var contributions = (defaults.data(forKey: contributionsKey))
                .flatMap { PersistedDecoding.decode(Contributions.self, from: $0, key: contributionsKey, keepingUnreadableIn: defaults) } ?? [:]
            let device = BibleStatsStore.shared.installationID
            for (day, seconds) in legacy where seconds > 0 {
                contributions[day, default: [:]][device, default: 0] += seconds
            }
            saveContributions(contributions)
        }
        if defaults.object(forKey: legacyLastSessionKey) != nil {
            let seconds = defaults.integer(forKey: legacyLastSessionKey)
            defaults.removeObject(forKey: legacyLastSessionKey)
            if seconds > 0, defaults.data(forKey: lastSessionKey) == nil {
                saveLastSession(LastSession(seconds: seconds, endedAt: Date()))
            }
        }
    }

    // MARK: - Recording

    /// Adds the time between `start` and `end`, split at midnight so each day gets its share.
    func record(from start: Date, to end: Date) {
        guard end > start else { return }
        var contributions = loadContributions()
        let device = BibleStatsStore.shared.installationID
        var cursor = start
        while cursor < end {
            let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: cursor)) ?? end
            let segmentEnd = min(end, nextDay)
            let key = BibleStatsStore.isoDateString(cursor, calendar: calendar)
            contributions[key, default: [:]][device, default: 0] += Int(segmentEnd.timeIntervalSince(cursor).rounded())
            cursor = segmentEnd
        }
        saveContributions(contributions)
        iCloudSyncCoordinator.shared.pushKey(contributionsKey)
        AppDataChanges.shared.prayerStatsChanged()
    }

    func recordSessionEnded(seconds: Int, at date: Date = Date()) {
        guard seconds > 0 else { return }
        saveLastSession(LastSession(seconds: seconds, endedAt: date))
        iCloudSyncCoordinator.shared.pushKey(lastSessionKey)
        AppDataChanges.shared.prayerStatsChanged()
    }

    /// Clears this device's copy only. Use `iCloudSyncCoordinator.resetAllPrayerAndStudyTime()`
    /// to clear every device.
    func clearLocal() {
        defaults.removeObject(forKey: contributionsKey)
        defaults.removeObject(forKey: lastSessionKey)
        history.clearArchive()
        defaults.removeObject(forKey: legacyDailyKey)
        defaults.removeObject(forKey: legacyLastSessionKey)
        AppDataChanges.shared.prayerStatsChanged()
    }

    // MARK: - Merging

    /// Combines two copies, keeping the larger value for each day and device.
    nonisolated static func merged(_ a: Contributions, _ b: Contributions) -> Contributions {
        var result = a
        for (day, devices) in b {
            for (device, seconds) in devices {
                result[day, default: [:]][device] = max(result[day]?[device] ?? 0, max(0, seconds))
            }
        }
        return result
    }

    /// The session that ended most recently.
    nonisolated static func newer(_ a: LastSession?, _ b: LastSession?) -> LastSession? {
        switch (a, b) {
        case let (a?, b?): a.endedAt >= b.endedAt ? a : b
        case let (a?, nil): a
        case let (nil, b): b
        }
    }

    // MARK: - Summary

    func summary(now: Date = Date()) -> PrayerStatsSummary {
        PrayerStatsSummary.make(
            dailyTotals: dailySeconds(),
            archive: history.loadArchive(),
            lastSessionSeconds: loadLastSession()?.seconds ?? 0,
            now: now,
            calendar: calendar
        )
    }
}

/// "45 min", or "1 hr 5 min" for longer totals.
func prayerMinutesText(_ seconds: Int) -> String {
    let minutes = max(0, seconds) / 60
    let hours = minutes / 60
    let rest = minutes % 60
    if hours == 0 { return "\(minutes) min" }
    if rest == 0 { return "\(hours) hr" }
    return "\(hours) hr \(rest) min"
}

/// What the Prayer & Study card shows: prayer timer time, study timer time from earlier
/// versions, or time in the Study Bible screens.
enum PrayerStatsCardSource: String, CaseIterable, Identifiable {
    // The first two match `PrayerTimerKind`'s raw values, so a saved selection carries over.
    case prayer
    case study
    case studyBible

    var id: String { rawValue }

    /// The sources to offer. The study timer was retired, so its view shows only for people
    /// who have time from it.
    static func offered(hasStudyTimerHistory: Bool) -> [PrayerStatsCardSource] {
        hasStudyTimerHistory ? allCases : allCases.filter { $0 != .study }
    }

    var timerKind: PrayerTimerKind? {
        PrayerTimerKind(rawValue: rawValue)
    }

    /// "Study Timer", so it isn't mistaken for the time in study screens, which is
    /// "Study Bible" here and "Study" on the Your Time card.
    var pickerTitle: String {
        switch self {
        case .prayer: PrayerTimerKind.prayer.title
        case .study: PrayerTimerKind.study.sessionName
        case .studyBible: "Bible Study"
        }
    }

    var systemImage: String {
        timerKind?.systemImage ?? "text.book.closed.fill"
    }

    /// How this activity's time is counted, always shown on the card. Prayer and the study
    /// timer run alongside reading, so their time can overlap it.
    var countingNote: String {
        switch self {
        case .prayer: "Counts while a prayer timer or guided prayer is running. It can overlap with reading. A day counts after a minute."
        case .study: "Time from the Study timer, which earlier versions offered. Time in the Study Bible is counted under Study Bible."
        case .studyBible: "Time in the Study Bible, Chapter Insights, Book Overviews, and Cross References. A day counts after a minute."
        }
    }

    /// Only prayer shows a streak and longest run.
    var showsStreak: Bool { self == .prayer }

    /// "3 of 7": days this week, Sunday to Saturday, with at least a minute.
    static func daysText(_ days: Int) -> String {
        "\(min(max(0, days), 7)) of 7"
    }

    /// "1 day" / "4 days"
    static func dayCount(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    /// The activity in a sentence, such as "5 min of prayer".
    var activityName: String {
        timerKind?.title.lowercased() ?? "Study Bible time"
    }

    func summary() -> PrayerStatsSummary {
        if let timerKind {
            PrayerStatsStore.store(for: timerKind).summary()
        } else {
            StudyTimeTracker.shared.summary()
        }
    }
}

/// Prayer, study timer, and Study Bible stats for the Stats screen, one at a time.
struct PrayerStatsCard: View {
    private let weekdaySymbols = ["S", "M", "T", "W", "Th", "F", "Sa"]

    @AppStorage(AppStorageKey.prayerStatsSelectedKind) private var selectedKindRaw = PrayerTimerKind.prayer.rawValue

    private var offeredSources: [PrayerStatsCardSource] {
        PrayerStatsCardSource.offered(hasStudyTimerHistory: PrayerStatsStore.study.summary().hasHistory)
    }

    /// The chosen source, or prayer when it's no longer offered.
    private func selectedSource(in offered: [PrayerStatsCardSource]) -> PrayerStatsCardSource {
        let chosen = PrayerStatsCardSource(rawValue: selectedKindRaw) ?? .prayer
        return offered.contains(chosen) ? chosen : .prayer
    }

    /// Bumped when prayer stats change so the summary is recomputed.
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let offered = offeredSources
        let source = selectedSource(in: offered)
        let summary = source.summary()
        let maxSeconds = max(60, summary.week.map(\.seconds).max() ?? 0)

        HeroCard(
            title: "Prayer & Study",
            subtitle: nil,
            icon: source.systemImage,
            tint: .indigo
        ) {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Activity", selection: $selectedKindRaw) {
                    ForEach(offered) { source in
                        Text(source.pickerTitle).tag(source.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                // Days lead; minutes follow. Only prayer keeps a streak: study time is
                // screen or timer time, which a streak would turn into a target.
                HStack(spacing: 10) {
                    metric("Days", value: PrayerStatsCardSource.daysText(summary.daysThisWeek), systemImage: "calendar")
                    if source.showsStreak {
                        metric("Streak", value: PrayerStatsCardSource.dayCount(summary.currentStreak), systemImage: "flame.fill")
                    }
                    metric("This Week", value: prayerMinutesText(summary.weekSeconds), systemImage: "clock.fill")
                }

                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(summary.week.enumerated()), id: \.offset) { index, day in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.indigo.opacity(day.seconds > 0 ? 0.8 : 0.15))
                                .frame(height: max(4, 64 * CGFloat(day.seconds) / CGFloat(maxSeconds)))
                            Text(weekdaySymbols[index])
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "\(day.date.formatted(.dateTime.weekday(.wide))), \(prayerMinutesText(day.seconds)) of \(source.activityName)"
                        )
                    }
                }
                .frame(height: 84, alignment: .bottom)

                VStack(alignment: .leading, spacing: 6) {
                    if summary.lastSessionSeconds > 0 {
                        Label("Last session: \(prayerMinutesText(summary.lastSessionSeconds))", systemImage: "clock.arrow.circlepath")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        switch source {
                        case .prayer:
                            Text("Start the timer on Home, or pray through your Prayer List, to track your prayer time here.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        case .study, .studyBible:
                            // Study Bible time has no sessions; the note below says what's counted.
                            EmptyView()
                        }
                    }

                    if source.showsStreak, summary.bestStreak > 0 {
                        Text("Longest run: \(PrayerStatsCardSource.dayCount(summary.bestStreak))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(source.countingNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if source == .prayer {
                    PrayerTopicStatsSection(tint: .indigo)
                }
            }
        }
        // Refresh on appear too, in case stats changed while Stats was hidden.
        .onAppear { revision += 1 }
        .onChange(of: AppDataChanges.shared.prayerStats) {
            revision += 1
        }
        .onChange(of: AppDataChanges.shared.studyTime) {
            revision += 1
        }
    }

    private func metric(_ title: String, value: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                .fill(Color.indigo.opacity(0.08))
        }
        .accessibilityElement(children: .combine)
    }
}
