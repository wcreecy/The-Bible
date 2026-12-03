import Foundation

/// Prayer, study timer, or Study Bible time older than the retention cutoff, kept as running
/// totals so all-time numbers and best streaks stay exact after the per-day records are
/// removed. The time-only counterpart of `ReadingHistoryArchive`.
///
/// Every value is merged by maximum, for the same reason as the reading archive: each one is
/// a sum of real time, and a copy built from more complete data is never smaller.
struct DailyTimeArchive: Codable, Equatable {
    /// Seconds per day per device, the layout of the per-day records this archive replaces.
    typealias Contributions = [String: [String: Int]]

    /// A day counts toward a streak once this much time is recorded.
    static let minimumStreakSeconds = 60

    /// Days before this `yyyy-MM-dd` key are included here instead of stored per day.
    var cutoff: String = ""
    /// Archived seconds per device.
    var devices: [String: Int] = [:]
    /// Days in a row with at least `minimumStreakSeconds`, ending the day before `cutoff`.
    var streakRunAtCutoff: Int = 0
    /// Longest streak among archived days.
    var bestStreak: Int = 0

    var isEmpty: Bool { cutoff.isEmpty }

    /// Archived seconds, summed across devices.
    var totalSeconds: Int {
        devices.values.reduce(0) { $0 + max(0, $1) }
    }

    /// Moves days before `target` (or the current cutoff, if later) from `contributions` into
    /// the archive. Days already before the existing cutoff were folded earlier and are only
    /// removed. Returns whether anything changed.
    @discardableResult
    mutating func fold(
        _ contributions: inout Contributions,
        upTo target: String,
        minimumStreakSeconds: Int,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Bool {
        let newCutoff = max(target, cutoff)
        let oldDays = contributions.keys.filter { $0 < newCutoff }
        guard !oldDays.isEmpty || (!isEmpty && newCutoff > cutoff) else { return false }

        var foldedDailyTotals: [String: Int] = [:]
        for day in oldDays {
            let dayDevices = contributions.removeValue(forKey: day) ?? [:]
            guard !StatsHistoryRetention.isBeforeCutoff(day, cutoff: cutoff) else { continue }
            for (device, seconds) in dayDevices where seconds > 0 {
                devices[device, default: 0] += seconds
                foldedDailyTotals[day, default: 0] += seconds
            }
        }

        // Continue the streak through the newly archived days.
        let walkStart = isEmpty ? (foldedDailyTotals.keys.min() ?? newCutoff) : cutoff
        if var day = StatsHistoryRetention.date(fromDayKey: walkStart, calendar: calendar),
           let end = StatsHistoryRetention.date(fromDayKey: newCutoff, calendar: calendar) {
            var runner = StreakRunner(run: isEmpty ? 0 : streakRunAtCutoff, best: bestStreak)
            while day < end {
                let key = BibleStatsStore.isoDateString(day, calendar: calendar)
                runner.advance(goalMet: foldedDailyTotals[key, default: 0] >= minimumStreakSeconds)
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
            }
            streakRunAtCutoff = runner.run
            bestStreak = runner.best
        }

        cutoff = newCutoff
        return true
    }

    /// Combines this device's archive with one from iCloud. The earlier archive is first
    /// brought up to the later cutoff using this device's per-day records, then each value
    /// keeps the larger copy.
    static func merged(
        local: DailyTimeArchive,
        remote: DailyTimeArchive,
        localContributions: inout Contributions,
        minimumStreakSeconds: Int,
        calendar: Calendar = .autoupdatingCurrent
    ) -> DailyTimeArchive {
        let target = max(local.cutoff, remote.cutoff)
        var local = local
        var remote = remote
        // `fold` removes the days it uses, so only the first call sees them, and the second
        // just advances its cutoff.
        local.fold(&localContributions, upTo: target, minimumStreakSeconds: minimumStreakSeconds, calendar: calendar)
        var noDays: Contributions = [:]
        remote.fold(&noDays, upTo: target, minimumStreakSeconds: minimumStreakSeconds, calendar: calendar)

        var result = DailyTimeArchive(cutoff: target)
        for archive in [local, remote] {
            for (device, seconds) in archive.devices {
                result.devices[device] = max(result.devices[device] ?? 0, seconds)
            }
            result.streakRunAtCutoff = max(result.streakRunAtCutoff, archive.streakRunAtCutoff)
            result.bestStreak = max(result.bestStreak, archive.bestStreak)
        }
        return result
    }
}

/// One synced `[day: [device: seconds]]` time record and its archive: prayer, the study
/// timer, or Study Bible time. Applies the retention cutoff the same way for each.
struct DailyTimeHistory {
    let contributionsKey: String
    let archiveKey: String

    private var defaults: UserDefaults { SyncStorage.defaults }

    func loadArchive() -> DailyTimeArchive? {
        guard let data = defaults.data(forKey: archiveKey) else { return nil }
        let archive = PersistedDecoding.decode(
            DailyTimeArchive.self,
            from: data,
            key: archiveKey,
            keepingUnreadableIn: defaults
        )
        return archive?.isEmpty == false ? archive : nil
    }

    func saveArchive(_ archive: DailyTimeArchive) {
        if let data = try? JSONEncoder().encode(archive) {
            defaults.set(data, forKey: archiveKey)
        }
    }

    func clearArchive() {
        defaults.removeObject(forKey: archiveKey)
    }

    /// Folds days older than the retention cutoff from `contributions` into the archive and
    /// saves the archive. Returns whether anything moved; the caller saves `contributions`.
    func compact(_ contributions: inout Contributions, now: Date = Date()) -> Bool {
        var archive = loadArchive() ?? DailyTimeArchive()
        guard archive.fold(
            &contributions,
            upTo: StatsHistoryRetention.cutoffDayKey(now: now, months: StatsHistoryRetention.retainedTimeMonths),
            minimumStreakSeconds: DailyTimeArchive.minimumStreakSeconds
        ) else { return false }
        saveArchive(archive)
        return true
    }

    /// Removes days already covered by the archive from merged contributions, so a device
    /// that hasn't compacted yet can't add them back. Before this device has an archive,
    /// nothing is dropped.
    func dropArchivedDays(from contributions: Contributions) -> Contributions {
        guard let cutoff = loadArchive()?.cutoff else { return contributions }
        return contributions.filter { !StatsHistoryRetention.isBeforeCutoff($0.key, cutoff: cutoff) }
    }

    /// Merges an archive from iCloud into this device's and saves it. Days in
    /// `contributions` before the merged cutoff are folded in and removed; the caller saves
    /// `contributions` if they changed.
    func mergeIncomingArchive(
        _ remote: DailyTimeArchive,
        contributions: inout Contributions
    ) -> DailyTimeArchive {
        let merged = DailyTimeArchive.merged(
            local: loadArchive() ?? DailyTimeArchive(),
            remote: remote,
            localContributions: &contributions,
            minimumStreakSeconds: DailyTimeArchive.minimumStreakSeconds
        )
        saveArchive(merged)
        return merged
    }

    typealias Contributions = DailyTimeArchive.Contributions
}
