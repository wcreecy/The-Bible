import Foundation

/// Brings the reading and prayer time older versions recorded in as days read and prayed.
///
/// Older versions counted seconds per day, filed under each device (and, for reading, each
/// book), in several formats over the years. A day counts here if its time, summed across
/// devices, reaches a minute: the rule prayer days always had and reading days have now.
///
/// It only ever reads. This device's own history is brought in once. iCloud is read again
/// whenever an older version writes there, so a device that hasn't updated yet still adds
/// its days; nothing here ever removes those keys, since an older version would only write
/// them again.
///
/// Days older versions folded into archives have no dates left, only totals, so they can't
/// return to a calendar. The streak running when they were folded becomes the days just
/// before the archive's cutoff (they were all goal days), and its best streak carries over.
@MainActor
enum LegacyStatsImporter {
    // The keys older versions wrote, locally and in iCloud.
    static let readingContributionsKey = AppStorageKey.readingTimeContributionsV2
    static let readingTotalsByDayKey = AppStorageKey.dailyReadingTimes
    static let readingTotalsByDayAndBookKey = AppStorageKey.dailyReadingTimesByBook
    static let readingArchiveKey = AppStorageKey.readingHistoryArchiveV1
    static let readingRecordPrefix = "readingLedger_v1_"
    static let prayerContributionsKey = "prayerContributionsV1"
    static let prayerArchiveKey = "prayerHistoryArchiveV1"
    static let timeRecordPrefix = "timeLedger_v1_"
    /// The first, device-only prayer stats. Never synced.
    static let firstPrayerDailyKey = "prayerDailySecondsV1"

    /// Reading time from the earliest versions, which kept no devices. Never synced by
    /// current versions, but older ones wrote them to iCloud.
    private static let readingKeysWithoutDevices = [readingTotalsByDayKey, readingTotalsByDayAndBookKey]

    /// Whether an iCloud key is one older versions write, so a change to it should be
    /// brought in.
    static func isLegacyCloudKey(_ key: String) -> Bool {
        key.hasPrefix(readingRecordPrefix) || key.hasPrefix(timeRecordPrefix)
            || [readingContributionsKey, readingArchiveKey, prayerContributionsKey, prayerArchiveKey].contains(key)
            || readingKeysWithoutDevices.contains(key)
    }

    // MARK: - Running

    /// Brings in this device's own history the first time a version with days runs. It holds
    /// everything this device ever merged from the others, too.
    static func importLocalHistoryIfNeeded() {
        let defaults = SyncStorage.defaults
        guard !defaults.bool(forKey: AppStorageKey.didImportLocalStatsHistoryV1) else { return }
        var history = LegacyHistory()
        for key in [readingContributionsKey, readingTotalsByDayAndBookKey, readingTotalsByDayKey, readingArchiveKey,
                    prayerContributionsKey, prayerArchiveKey, firstPrayerDailyKey] {
            if let data = defaults.data(forKey: key) {
                history.add(data, forKey: key)
            }
        }
        // Someone who had stats before this version is told, once, how they've changed.
        if ActivityKind.allCases.contains(where: { !history.record(for: $0).isEmpty }) {
            defaults.set(true, forKey: AppStorageKey.statsChangeNoticePendingV1)
        }
        apply(history)
        defaults.set(true, forKey: AppStorageKey.didImportLocalStatsHistoryV1)
    }

    /// Brings in what older versions hold in iCloud now. Values from before the latest reset
    /// are left out, as they are everywhere else.
    static func importCloudHistory(coordinator: iCloudSyncCoordinator = .shared) {
        var history = LegacyHistory()
        for (key, object) in coordinator.kvs.dictionaryRepresentation where isLegacyCloudKey(key) {
            let scope: StatsResetScope = key == prayerContributionsKey || key == prayerArchiveKey || key.hasPrefix(timeRecordPrefix)
                ? .prayer : .reading
            guard case .current(let data) = ResetStampedValue.read(object, currentEpoch: coordinator.currentResetEpoch(scope)) else {
                continue
            }
            history.add(data, forKey: key)
        }
        apply(history)
    }

    private static func apply(_ history: LegacyHistory) {
        for kind in ActivityKind.allCases {
            let record = history.record(for: kind)
            guard !record.isEmpty else { continue }
            if ActivityDayStore.store(for: kind).merge(record) {
                iCloudSyncCoordinator.shared.pushKey(kind.daysKey)
            }
        }
    }
}

/// Time older versions recorded, gathered from any number of copies, and the days it adds
/// up to.
///
/// Every copy files seconds under a slot: the device for prayer, the book and device for
/// reading. The same slot found in two copies, such as a device's record and the retired
/// record, is the same time, so the larger value is kept rather than both added.
@MainActor
struct LegacyHistory {
    struct Kind {
        /// Seconds per day per slot.
        var slots: [String: [String: Int]] = [:]
        /// Seconds per day from copies that kept no slots, the earliest versions'. They're
        /// the same time as the slots hold, so each day takes whichever is larger.
        var dayTotals: [String: Int] = [:]
        /// Days in the run an archive had when it was folded.
        var archivedRunDays: Set<String> = []
        var earlierBestStreak = 0

        mutating func add(day: String, slot: String, seconds: Int) {
            guard seconds > 0 else { return }
            slots[day, default: [:]][slot] = max(slots[day]?[slot] ?? 0, seconds)
        }

        mutating func add(day: String, total seconds: Int) {
            guard seconds > 0 else { return }
            dayTotals[day] = max(dayTotals[day] ?? 0, seconds)
        }

        /// The days just before `cutoff` that made up the run it ended with.
        mutating func addArchive(_ archive: LegacyArchive, calendar: Calendar) {
            earlierBestStreak = max(earlierBestStreak, archive.bestStreak, archive.streakRunAtCutoff)
            guard archive.streakRunAtCutoff > 0,
                  let cutoff = StatsHistoryRetention.date(fromDayKey: archive.cutoff, calendar: calendar) else { return }
            for offset in 1...archive.streakRunAtCutoff {
                if let day = calendar.date(byAdding: .day, value: -offset, to: cutoff) {
                    archivedRunDays.insert(BibleStatsStore.isoDateString(day, calendar: calendar))
                }
            }
        }

        func record(minimumSeconds: Int) -> ActivityDayRecord {
            var days = archivedRunDays
            for day in Set(slots.keys).union(dayTotals.keys) {
                let slotted = slots[day]?.values.reduce(0) { $0 + max(0, $1) } ?? 0
                if max(slotted, dayTotals[day] ?? 0) >= minimumSeconds {
                    days.insert(day)
                }
            }
            return ActivityDayRecord(days: days, earlierBestStreak: earlierBestStreak)
        }
    }

    var reading = Kind()
    var prayer = Kind()
    var calendar: Calendar = .autoupdatingCurrent

    func record(for kind: ActivityKind) -> ActivityDayRecord {
        switch kind {
        case .reading: reading.record(minimumSeconds: ActivityDayStore.minimumSeconds)
        case .prayer: prayer.record(minimumSeconds: ActivityDayStore.minimumSeconds)
        }
    }

    /// Adds one stored value, read by the format its key was written in. Unreadable values
    /// are skipped.
    mutating func add(_ data: Data, forKey key: String) {
        typealias Importer = LegacyStatsImporter
        let decoder = JSONDecoder()
        switch key {
        case Importer.readingContributionsKey, Importer.readingRecordPrefix + "retired":
            // Day → book → device → seconds.
            guard let entries = try? decoder.decode([String: [String: [String: Int]]].self, from: data) else { return }
            addReading(entries)
        case Importer.readingTotalsByDayAndBookKey:
            // Day → book → seconds, filed as the "legacy" device, as current versions did.
            guard let totals = try? decoder.decode([String: [String: Int]].self, from: data) else { return }
            for (day, books) in totals {
                for (book, seconds) in books {
                    reading.add(day: day, slot: Self.readingSlot(book: book, device: Self.legacyDevice), seconds: seconds)
                }
            }
        case Importer.readingTotalsByDayKey:
            guard let totals = try? decoder.decode([String: Int].self, from: data) else { return }
            for (day, seconds) in totals { reading.add(day: day, total: seconds) }
        case Importer.readingArchiveKey:
            guard let archive = try? decoder.decode(LegacyArchive.self, from: data) else { return }
            reading.addArchive(archive, calendar: calendar)
        case Importer.prayerContributionsKey:
            guard let entries = try? decoder.decode([String: [String: Int]].self, from: data) else { return }
            addPrayer(entries)
        case Importer.prayerArchiveKey:
            guard let archive = try? decoder.decode(LegacyArchive.self, from: data) else { return }
            prayer.addArchive(archive, calendar: calendar)
        case Importer.firstPrayerDailyKey:
            guard let totals = try? decoder.decode([String: Int].self, from: data) else { return }
            for (day, seconds) in totals { prayer.add(day: day, total: seconds) }
        case Importer.timeRecordPrefix + "retired":
            // Kind's key → day → device → seconds. Only prayer counts now.
            guard let kinds = try? decoder.decode([String: [String: [String: Int]]].self, from: data),
                  let entries = kinds[Importer.prayerContributionsKey] else { return }
            addPrayer(entries)
        default:
            if key.hasPrefix(Importer.readingRecordPrefix) {
                guard let record = try? decoder.decode(ReadingRecord.self, from: data) else { return }
                for (device, days) in [(record.installation, record.days), (Self.legacyDevice, record.legacy ?? [:])] {
                    for (day, books) in days {
                        for (book, seconds) in books {
                            reading.add(day: day, slot: Self.readingSlot(book: book, device: device), seconds: seconds)
                        }
                    }
                }
            } else if key.hasPrefix(Importer.timeRecordPrefix) {
                guard let record = try? decoder.decode(TimeRecord.self, from: data),
                      let days = record.records[Importer.prayerContributionsKey] else { return }
                for (day, seconds) in days {
                    prayer.add(day: day, slot: record.installation, seconds: seconds)
                }
            }
        }
    }

    private mutating func addReading(_ entries: [String: [String: [String: Int]]]) {
        for (day, books) in entries {
            for (book, devices) in books {
                for (device, seconds) in devices {
                    reading.add(day: day, slot: Self.readingSlot(book: book, device: device), seconds: seconds)
                }
            }
        }
    }

    private mutating func addPrayer(_ entries: [String: [String: Int]]) {
        for (day, devices) in entries {
            for (device, seconds) in devices {
                prayer.add(day: day, slot: device, seconds: seconds)
            }
        }
    }

    /// The device older versions filed history under when it predated per-device time.
    static let legacyDevice = "legacy"

    private static func readingSlot(book: String, device: String) -> String {
        "\(book)\u{1F}\(device)"
    }

    /// A device's reading record (`readingLedger_v1_<id>`).
    private struct ReadingRecord: Decodable {
        var installation: String
        var days: [String: [String: Int]]
        var legacy: [String: [String: Int]]?
    }

    /// A device's prayer and study time record (`timeLedger_v1_<id>`).
    private struct TimeRecord: Decodable {
        var installation: String
        var records: [String: [String: Int]]
    }
}

/// The parts of an older version's archive that still mean something as days. Reading and
/// prayer archives both have them, under the same names. (Encodable for tests.)
struct LegacyArchive: Codable {
    var cutoff: String = ""
    var streakRunAtCutoff: Int = 0
    var bestStreak: Int = 0

    private enum CodingKeys: String, CodingKey {
        case cutoff
        case streakRunAtCutoff
        case bestStreak
    }

    init(cutoff: String = "", streakRunAtCutoff: Int = 0, bestStreak: Int = 0) {
        self.cutoff = cutoff
        self.streakRunAtCutoff = streakRunAtCutoff
        self.bestStreak = bestStreak
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cutoff = try container.decodeIfPresent(String.self, forKey: .cutoff) ?? ""
        streakRunAtCutoff = try container.decodeIfPresent(Int.self, forKey: .streakRunAtCutoff) ?? 0
        bestStreak = try container.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
    }
}
