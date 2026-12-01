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
}

/// What a timer session is for. Each kind keeps its own stats, so study time never
/// counts toward prayer streaks (or the reverse).
nonisolated enum PrayerTimerKind: String, CaseIterable, Identifiable, Sendable {
    case prayer
    case study

    /// The kind chosen for the next session (and the one last used).
    static let preferenceKey = "prayerTimerKind"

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
        all.first { $0.contributionsKey == key || $0.lastSessionKey == key }
    }

    let kind: PrayerTimerKind

    private init(kind: PrayerTimerKind) {
        self.kind = kind
    }

    var contributionsKey: String { kind.contributionsKey }
    var lastSessionKey: String { kind.lastSessionKey }

    /// Seconds per day per device.
    typealias Contributions = [String: [String: Int]]

    /// The most recent session on any device; the latest one wins when merging.
    struct LastSession: Codable, Equatable {
        var seconds: Int
        var endedAt: Date
    }

    /// A day counts toward the prayer streak once this much time is recorded.
    static let minimumStreakSeconds = 60

    // Written by the first, device-only version; moved into the synced keys on first load.
    private let legacyDailyKey = "prayerDailySecondsV1"
    private let legacyLastSessionKey = "prayerLastSessionSeconds"

    private var defaults: UserDefaults { .standard }

    private var calendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 1
        return calendar
    }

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

    /// Seconds per day, summed across devices.
    func dailySeconds() -> [String: Int] {
        loadContributions().mapValues { devices in devices.values.reduce(0) { $0 + max(0, $1) } }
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

    /// Clears this device's copy only. Use `iCloudSyncCoordinator.resetAllBibleStatsAndSessions()`
    /// to clear every device.
    func clearLocal() {
        defaults.removeObject(forKey: contributionsKey)
        defaults.removeObject(forKey: lastSessionKey)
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

    /// Whether enough prayer was recorded on `date`'s day to count toward the streak, the
    /// same bar prayer reminders use to skip a day already prayed.
    func hasPrayed(on date: Date = Date()) -> Bool {
        dailySeconds()[BibleStatsStore.isoDateString(date, calendar: calendar), default: 0] >= Self.minimumStreakSeconds
    }

    func summary(now: Date = Date()) -> PrayerStatsSummary {
        let totals = dailySeconds()
        let cal = calendar
        let today = cal.startOfDay(for: now)
        var summary = PrayerStatsSummary()
        summary.lastSessionSeconds = loadLastSession()?.seconds ?? 0

        if let interval = cal.dateInterval(of: .weekOfYear, for: now) {
            summary.week = (0..<7).compactMap { offset in
                guard let date = cal.date(byAdding: .day, value: offset, to: interval.start) else { return nil }
                return (date, totals[BibleStatsStore.isoDateString(date, calendar: cal), default: 0])
            }
        }

        func prayed(on date: Date) -> Bool {
            totals[BibleStatsStore.isoDateString(date, calendar: cal), default: 0] >= Self.minimumStreakSeconds
        }

        // Current streak: today counts once prayed; until then the streak runs through yesterday.
        var day = today
        if !prayed(on: day) {
            day = cal.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while prayed(on: day) {
            summary.currentStreak += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }

        // Best streak over every recorded day.
        let prayedDays = totals
            .filter { $0.value >= Self.minimumStreakSeconds }
            .compactMap { StatsHistoryRetention.date(fromDayKey: $0.key, calendar: cal) }
            .map { cal.startOfDay(for: $0) }
            .sorted()
        var run = 0
        var previous: Date?
        for date in prayedDays {
            if let previous, cal.dateComponents([.day], from: previous, to: date).day == 1 {
                run += 1
            } else {
                run = 1
            }
            summary.bestStreak = max(summary.bestStreak, run)
            previous = date
        }

        return summary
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

/// Prayer and study stats for the Stats screen, one kind at a time.
struct PrayerStatsCard: View {
    private let weekdaySymbols = ["S", "M", "T", "W", "Th", "F", "Sa"]

    @AppStorage(AppStorageKey.prayerStatsSelectedKind) private var selectedKindRaw = PrayerTimerKind.prayer.rawValue

    private var kind: PrayerTimerKind {
        PrayerTimerKind(rawValue: selectedKindRaw) ?? .prayer
    }

    /// Bumped when prayer stats change so the summary is recomputed.
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let summary = PrayerStatsStore.store(for: kind).summary()
        let maxSeconds = max(60, summary.week.map(\.seconds).max() ?? 0)

        HeroCard(
            title: "Prayer & Study",
            subtitle: nil,
            icon: kind.systemImage,
            tint: .indigo
        ) {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Timer type", selection: $selectedKindRaw) {
                    ForEach(PrayerTimerKind.allCases) { kind in
                        // "Study Timer", so it isn't mistaken for the time in study screens
                        // that the Your Time card calls Study.
                        Text(kind == .study ? kind.sessionName : kind.title).tag(kind.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 10) {
                    metric("This Week", value: prayerMinutesText(summary.weekSeconds), systemImage: "clock.fill")
                    metric("Streak", value: summary.currentStreak == 1 ? "1 day" : "\(summary.currentStreak) days", systemImage: "flame.fill")
                    metric("Best", value: summary.bestStreak == 1 ? "1 day" : "\(summary.bestStreak) days", systemImage: "trophy.fill")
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
                            "\(day.date.formatted(.dateTime.weekday(.wide))), \(prayerMinutesText(day.seconds)) of \(kind.title.lowercased())"
                        )
                    }
                }
                .frame(height: 84, alignment: .bottom)

                if summary.lastSessionSeconds > 0 {
                    Label("Last session: \(prayerMinutesText(summary.lastSessionSeconds))", systemImage: "clock.arrow.circlepath")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if kind == .prayer {
                    Text("Start the timer on Home, or pray through your Prayer List, to track your prayer time here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Start the timer on Home as \(kind.title) to track your \(kind.title.lowercased()) time here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if kind == .prayer {
                    PrayerTopicStatsSection(tint: .indigo)
                }
            }
        }
        // Refresh on appear too, in case stats changed while Stats was hidden.
        .onAppear { revision += 1 }
        .onChange(of: AppDataChanges.shared.prayerStats) {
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
