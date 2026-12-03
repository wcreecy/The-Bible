import Foundation

@MainActor
extension iCloudSyncCoordinator {
    // BibleStatsStore keys
    static var stats_keyTotals: String { BibleStatsStore.Defaults.keyTotals }
    static var stats_keyDailyTotals: String { BibleStatsStore.Defaults.keyDailyTotals }
    static var stats_keyDailyTotalsByBook: String { BibleStatsStore.Defaults.keyDailyTotalsByBook }
    static var stats_keyVisitedChapters: String { BibleStatsStore.Defaults.keyVisitedChapters }
    static var stats_keyLastRead: String { BibleStatsStore.Defaults.keyLastRead }
    static var stats_keySeenVersesByChapter: String { BibleStatsStore.Defaults.keySeenVersesByChapter }
    static var stats_keyChapterCompletionDates: String { BibleStatsStore.Defaults.keyChapterCompletionDates }
    static var stats_keyReadingContributions: String { BibleStatsStore.Defaults.keyReadingContributions }
    static var stats_keyChapterResetDates: String { BibleStatsStore.Defaults.keyChapterResetDates }
    static var stats_keySeenVersesUpdatedAt: String { BibleStatsStore.Defaults.keySeenVersesUpdatedAt }
    static var stats_keyReadingHistoryArchive: String { BibleStatsStore.Defaults.keyReadingHistoryArchive }
    // Reading sessions (JSON array)
    static var stats_keyReadingSessions: String { "readingSessions" }

    /// How each reading stats key merges when a copy arrives from iCloud.
    enum BibleStatsMergeRule {
        /// An array of strings, merged as a set.
        case unionSet
        /// Seen verses: for each chapter, the union of verse numbers.
        case seenVerses
        /// Seconds per name; the larger value wins.
        case maxMap
        /// Seconds per day per book; the larger value wins.
        case nestedMaxMap
        /// A date per chapter; the earlier one wins.
        case earliestDateMap
        /// A date per chapter; the later one wins.
        case latestDateMap
        /// Reading time per day, book, and device.
        case contributions
        /// Totals folded out of the retained days.
        case archive
        /// One reading position; the newest one wins.
        case lastRead
    }

    /// What this device publishes for a key.
    enum BibleStatsPublishing {
        /// Its merged copy of the shared value.
        case shared
        /// Nothing. For the totals older versions kept, which current versions compute
        /// from contributions: they're only imported, by a device with no contributions yet.
        case importOnly
        /// Only its own record, under its own key (see `ReadingLedgerRecord`). The shared
        /// value older versions write is still merged, for one release.
        case ownLedger
    }

    struct BibleStatsSyncEntry {
        let key: String
        let rule: BibleStatsMergeRule
        var publishing = BibleStatsPublishing.shared
        /// Whether a merged copy can bring back a chapter marked unread, so chapter resets
        /// have to be reapplied after merging.
        var isChapterProgress = false
    }

    /// Every reading stats key with its merge rule. Adding a key means choosing its rule
    /// here, so it can't fall through to the wrong one.
    static let bibleStatsSyncTable: [BibleStatsSyncEntry] = [
        BibleStatsSyncEntry(key: stats_keyTotals, rule: .maxMap, publishing: .importOnly),
        BibleStatsSyncEntry(key: stats_keyDailyTotals, rule: .maxMap, publishing: .importOnly),
        BibleStatsSyncEntry(key: stats_keyDailyTotalsByBook, rule: .nestedMaxMap, publishing: .importOnly),
        BibleStatsSyncEntry(key: stats_keyVisitedChapters, rule: .unionSet, isChapterProgress: true),
        BibleStatsSyncEntry(key: stats_keyLastRead, rule: .lastRead),
        BibleStatsSyncEntry(key: stats_keySeenVersesByChapter, rule: .seenVerses, isChapterProgress: true),
        BibleStatsSyncEntry(key: stats_keyChapterCompletionDates, rule: .earliestDateMap, isChapterProgress: true),
        BibleStatsSyncEntry(key: stats_keyReadingContributions, rule: .contributions, publishing: .ownLedger),
        BibleStatsSyncEntry(key: stats_keyChapterResetDates, rule: .latestDateMap, isChapterProgress: true),
        BibleStatsSyncEntry(key: stats_keySeenVersesUpdatedAt, rule: .latestDateMap, isChapterProgress: true),
        BibleStatsSyncEntry(key: stats_keyReadingHistoryArchive, rule: .archive)
    ]

    private static let bibleStatsEntriesByKey: [String: BibleStatsSyncEntry] = Dictionary(
        uniqueKeysWithValues: bibleStatsSyncTable.map { ($0.key, $0) }
    )

    static var bibleStatsKeys: [String] { bibleStatsSyncTable.map(\.key) }

    // Local -> KVS
    func mirrorBibleStatsKeyToKVS(_ key: String) {
        guard let entry = Self.bibleStatsEntriesByKey[key], entry.publishing != .importOnly else { return }
        catchUpOnReset(.reading, seenIn: key)
        if entry.publishing == .ownLedger {
            publishOwnReadingLedger()
            return
        }

        let localTimestamp = readLocalTimestamp(for: key)
        let remoteTimestamp = readRemoteTimestamp(for: key)
        // A value from before the latest reset is replaced whatever its timestamp says.
        guard remoteTimestamp <= localTimestamp
                || (remoteTimestamp == 0 && localTimestamp == 0)
                || hasStaleScopedValue(forKey: key) else {
            return
        }

        // Having nothing here never removes the cloud copy: another device may have recorded
        // it since the latest reset. Resets are the only way stats are deleted everywhere.
        guard let localData = defaults.data(forKey: key) else { return }
        if localData != scopedData(forKey: key) {
            setScopedData(localData, forKey: key)
        }
        if localTimestamp > 0 {
            kvs.set(localTimestamp, forKey: tsKey(for: key))
        }
    }

    // KVS -> Local
    func mergeBibleStatsIncoming(forKey key: String) {
        guard let entry = Self.bibleStatsEntriesByKey[key] else { return }
        if catchUpOnReset(.reading, seenIn: key) {
            BibleStatsStore.shared.resetCaches()
            AppDataChanges.shared.bibleStatsChanged()
        }
        // Once contributions are saved, the older totals are computed from them, so a copy
        // of those keys has nothing to add.
        if entry.publishing == .importOnly && BibleStatsStore.shared.hasReadingContributions { return }
        // Nothing from before the latest reset is merged. This device's copy replaces it, or
        // an out-of-date upload could hide activity recorded since the reset.
        guard let remoteData = scopedData(forKey: key) else {
            if entry.publishing == .shared && hasStaleScopedValue(forKey: key) {
                mirrorBibleStatsKeyToKVS(key)
                enqueueKeyForSync(key)
            }
            return
        }
        if entry.rule == .lastRead && mergeLastReadIncoming(remoteData: remoteData) {
            return
        }

        // A missing or empty cloud value isn't a deletion. It may just not have downloaded
        // yet, or come from a device that hasn't recorded anything since the latest reset.
        // Reset epochs are the only deletion signal, so everything here is merged.
        let localData = defaults.data(forKey: key)

        switch entry.rule {
        case .maxMap:
            save(mergeIntMapMax(localData: localData, remoteData: remoteData, type: [String: Int].self), forKey: key)

        case .nestedMaxMap:
            save(mergeNestedIntMapMax(localData: localData, remoteData: remoteData, type: [String: [String: Int]].self), forKey: key)

        case .contributions:
            // Loaded through the store rather than read raw: on a device updated from a
            // version that kept only the older totals, that first turns its history into a
            // contribution. Otherwise the merged key would hide that history for good.
            let local = BibleStatsStore.shared.loadReadingContributions()
            let remote = decode(remoteData, as: BibleStatsStore.ReadingContributions.self) ?? [:]
            // Days the archive already covers are dropped, so a device that hasn't
            // trimmed yet can't add them back.
            save(BibleStatsStore.shared.compactedContributions(
                mergeContributionMap(local: local, remote: remote)
            ), forKey: key)

        case .archive:
            guard let remote = decode(remoteData, as: ReadingHistoryArchive.self), !remote.isEmpty else { return }
            let local = decode(localData, as: ReadingHistoryArchive.self) ?? ReadingHistoryArchive()
            var contributions = BibleStatsStore.shared.loadReadingContributions()
            let before = contributions
            let merged = ReadingHistoryArchive.merged(
                local: local,
                remote: remote,
                localContributions: &contributions
            )
            save(merged, forKey: key)
            if contributions != before {
                save(contributions, forKey: Self.stats_keyReadingContributions)
                // The days just archived leave this device's record too.
                publishOwnReadingLedger()
            }

        case .unionSet:
            save(mergeStringSet(localData: localData, remoteData: remoteData, type: [String].self).sorted(), forKey: key)

        case .seenVerses:
            save(mergeSeenVerses(localData: localData, remoteData: remoteData, type: [String: [Int]].self), forKey: key)

        case .earliestDateMap:
            save(mergeDateMap(localData: localData, remoteData: remoteData, type: [String: Date].self, strategy: .earliest), forKey: key)

        case .latestDateMap:
            save(mergeDateMap(localData: localData, remoteData: remoteData, type: [String: Date].self, strategy: .latest), forKey: key)

        case .lastRead:
            // Last-read has no timestamps only when both copies predate them: keep the later
            // position. An unreadable cloud copy is ignored; this device's copy replaces it.
            guard decode(remoteData, as: BibleStatsStore.LastRead.self) != nil else { break }
            save(mergeLastRead(localData: localData, remoteData: remoteData, type: BibleStatsStore.LastRead.self), forKey: key)
        }

        // Drop progress for chapters marked unread before the union is republished,
        // so a stale device's verses do not bring them back.
        if entry.isChapterProgress {
            BibleStatsStore.shared.resetCaches()
            BibleStatsStore.shared.applyChapterResets()
        }

        // Publish a repaired union back to KVS. This is important when this device
        // had local entries the remote snapshot did not yet contain.
        if entry.publishing == .shared,
           let mergedData = defaults.data(forKey: key),
           mergedData != scopedData(forKey: key) {
            let timestamp = Date().timeIntervalSince1970
            setScopedData(mergedData, forKey: key)
            kvs.set(timestamp, forKey: tsKey(for: key))
            defaults.set(timestamp, forKey: tsKey(for: key))
            enqueueKeyForSync(key)
        }

        // Entries the shared record now holds can leave this device's own record.
        if entry.publishing == .ownLedger {
            publishOwnReadingLedger()
        }

        // Invalidate caches and notify after any merge
        BibleStatsStore.shared.resetCaches()
        AppDataChanges.shared.bibleStatsChanged()
    }

    /// Last-read is a single replaceable value, so the newer copy wins outright. Cumulative
    /// reading history is always merged instead, so a stale device can't replace newer
    /// history wholesale. Copies without timestamps fall back to the merge above.
    private func mergeLastReadIncoming(remoteData: Data) -> Bool {
        let key = Self.stats_keyLastRead
        let remoteTimestamp = readRemoteTimestamp(for: key)
        let localTimestamp = readLocalTimestamp(for: key)
        guard remoteTimestamp > 0 || localTimestamp > 0 else { return false }
        if remoteTimestamp > localTimestamp {
            defaults.set(remoteData, forKey: key)
            defaults.set(remoteTimestamp, forKey: tsKey(for: key))
            BibleStatsStore.shared.resetCaches()
            AppDataChanges.shared.bibleStatsChanged()
        } else if localTimestamp > remoteTimestamp {
            mirrorBibleStatsKeyToKVS(key)
            enqueueKeyForSync(key)
        }
        return true
    }

    /// Saves a merged value with the stats encoder, so equal content gives equal bytes.
    private func save<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? BibleStatsStore.encoder.encode(value) { defaults.set(data, forKey: key) }
    }

    // MARK: - Merge helpers (stats)

    private func mergeNestedIntMapMax(localData: Data?, remoteData: Data, type: [String: [String: Int]].Type) -> [String: [String: Int]] {
        let local = decode(localData, as: type) ?? [:]
        let remote = decode(remoteData, as: type) ?? [:]
        var merged = local
        for (date, perBookRemote) in remote {
            var perBook = merged[date] ?? [:]
            for (book, sec) in perBookRemote {
                let sanitized = max(0, sec)
                if let existing = perBook[book] {
                    perBook[book] = max(existing, sanitized)
                } else {
                    perBook[book] = sanitized
                }
            }
            merged[date] = perBook
        }
        return merged
    }

    func mergeContributionMap(
        local: BibleStatsStore.ReadingContributions,
        remote: BibleStatsStore.ReadingContributions
    ) -> BibleStatsStore.ReadingContributions {
        var merged = local
        for (day, books) in remote {
            for (book, devices) in books {
                for (device, seconds) in devices {
                    merged[day, default: [:]][book, default: [:]][device] = max(
                        merged[day]?[book]?[device] ?? 0,
                        max(0, seconds)
                    )
                }
            }
        }
        return merged
    }

    private func mergeStringSet(localData: Data?, remoteData: Data, type: [String].Type) -> Set<String> {
        let localArr = decode(localData, as: type) ?? []
        let remoteArr = decode(remoteData, as: type) ?? []
        return Set(localArr).union(remoteArr)
    }

    private func mergeSeenVerses(localData: Data?, remoteData: Data, type: [String: [Int]].Type) -> [String: [Int]] {
        let local = decode(localData, as: type) ?? [:]
        let remote = decode(remoteData, as: type) ?? [:]
        var merged: [String: [Int]] = local
        for (chapterKey, remoteVerses) in remote {
            let localSet = Set(local[chapterKey] ?? [])
            let remoteSet = Set(remoteVerses)
            let union = localSet.union(remoteSet)
            merged[chapterKey] = Array(union).sorted()
        }
        return merged
    }

    private enum DateMergeStrategy { case earliest, latest }

    private func mergeDateMap(localData: Data?, remoteData: Data, type: [String: Date].Type, strategy: DateMergeStrategy) -> [String: Date] {
        let local = decode(localData, as: type) ?? [:]
        let remote = decode(remoteData, as: type) ?? [:]
        var merged = local
        for (k, rDate) in remote {
            if let lDate = merged[k] {
                switch strategy {
                case .earliest: merged[k] = min(lDate, rDate)
                case .latest: merged[k] = max(lDate, rDate)
                }
            } else {
                merged[k] = rDate
            }
        }
        return merged
    }

    private func mergeLastRead(localData: Data?, remoteData: Data, type: BibleStatsStore.LastRead.Type) -> BibleStatsStore.LastRead? {
        let local = decode(localData, as: type)
        let remote = decode(remoteData, as: type)
        switch (local, remote) {
        case (nil, nil): return nil
        case (let a?, nil): return a
        case (nil, let b?): return b
        case (let a?, let b?):
            return (a.date >= b.date) ? a : b
        }
    }
}
