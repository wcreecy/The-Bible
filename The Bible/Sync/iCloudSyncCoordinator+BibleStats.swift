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

    static var bibleStatsKeys: [String] {
        [
            stats_keyTotals,
            stats_keyDailyTotals,
            stats_keyDailyTotalsByBook,
            stats_keyVisitedChapters,
            stats_keyLastRead,
            stats_keySeenVersesByChapter,
            stats_keyChapterCompletionDates,
            stats_keyReadingContributions,
            stats_keyChapterResetDates,
            stats_keySeenVersesUpdatedAt,
            stats_keyReadingHistoryArchive
        ]
    }

    /// Keys whose merged values can resurrect a chapter that was marked unread.
    private static var chapterProgressKeys: Set<String> {
        [
            stats_keySeenVersesByChapter,
            stats_keyVisitedChapters,
            stats_keyChapterCompletionDates,
            stats_keyChapterResetDates,
            stats_keySeenVersesUpdatedAt
        ]
    }

    // Local -> KVS
    func mirrorBibleStatsKeyToKVS(_ key: String) {
        guard Self.bibleStatsKeys.contains(key) else { return }
        catchUpOnReset(.reading, seenIn: key)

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
        guard Self.bibleStatsKeys.contains(key) else { return }
        if catchUpOnReset(.reading, seenIn: key) {
            BibleStatsStore.shared.resetCaches()
            AppDataChanges.shared.bibleStatsChanged()
        }
        // Nothing from before the latest reset is merged. This device's copy replaces it, or
        // an out-of-date upload could hide activity recorded since the reset.
        guard let remoteData = scopedData(forKey: key) else {
            if hasStaleScopedValue(forKey: key) {
                mirrorBibleStatsKeyToKVS(key)
                enqueueKeyForSync(key)
            }
            return
        }

        let remoteTimestamp = readRemoteTimestamp(for: key)
        let localTimestamp = readLocalTimestamp(for: key)
        // Last-read is a single replaceable value. Cumulative reading history below
        // is always merged so a stale device cannot replace newer history wholesale.
        if key == Self.stats_keyLastRead && (remoteTimestamp > 0 || localTimestamp > 0) {
            if remoteTimestamp > localTimestamp {
                defaults.set(remoteData, forKey: key)
                defaults.set(remoteTimestamp, forKey: tsKey(for: key))
                BibleStatsStore.shared.resetCaches()
                AppDataChanges.shared.bibleStatsChanged()
            } else if localTimestamp > remoteTimestamp {
                mirrorBibleStatsKeyToKVS(key)
                enqueueKeyForSync(key)
            }
            return
        }

        // A missing or empty cloud value isn't a deletion. It may just not have downloaded
        // yet, or come from a device that hasn't recorded anything since the latest reset.
        // Reset epochs are the only deletion signal, so everything here is merged.
        let localData = defaults.data(forKey: key)

        switch key {
        case Self.stats_keyTotals:
            typealias Map = [String: Int]
            let merged = mergeIntMapMax(localData: localData, remoteData: remoteData, type: Map.self)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyDailyTotals:
            typealias Map = [String: Int]
            let merged = mergeIntMapMax(localData: localData, remoteData: remoteData, type: Map.self)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyDailyTotalsByBook:
            typealias Map = [String: [String: Int]]
            let merged = mergeNestedIntMapMax(localData: localData, remoteData: remoteData, type: Map.self)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyReadingContributions:
            typealias Map = [String: [String: [String: Int]]]
            // Days the archive already covers are dropped, so a device that hasn't
            // trimmed yet can't add them back.
            let merged = BibleStatsStore.shared.compactedContributions(
                mergeContributionMap(localData: localData, remoteData: remoteData)
            )
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyReadingHistoryArchive:
            guard let remote = decode(remoteData, as: ReadingHistoryArchive.self), !remote.isEmpty else { return }
            let local = decode(localData, as: ReadingHistoryArchive.self) ?? ReadingHistoryArchive()
            var contributions = BibleStatsStore.shared.loadReadingContributions()
            let before = contributions
            let merged = ReadingHistoryArchive.merged(
                local: local,
                remote: remote,
                localContributions: &contributions
            )
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }
            if contributions != before,
               let data = try? BibleStatsStore.encoder.encode(contributions) {
                defaults.set(data, forKey: Self.stats_keyReadingContributions)
            }

        case Self.stats_keyVisitedChapters:
            typealias Arr = [String]
            let mergedSet = mergeStringSet(localData: localData, remoteData: remoteData, type: Arr.self)
            if let data = try? BibleStatsStore.encoder.encode(mergedSet.sorted()) { defaults.set(data, forKey: key) }

        case Self.stats_keySeenVersesByChapter:
            typealias Map = [String: [Int]]
            let merged = mergeSeenVerses(localData: localData, remoteData: remoteData, type: Map.self)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyChapterCompletionDates:
            typealias Map = [String: Date]
            let merged = mergeDateMap(localData: localData, remoteData: remoteData, type: Map.self, strategy: .earliest)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyChapterResetDates, Self.stats_keySeenVersesUpdatedAt:
            typealias Map = [String: Date]
            let merged = mergeDateMap(localData: localData, remoteData: remoteData, type: Map.self, strategy: .latest)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyLastRead:
            typealias Entry = BibleStatsStore.LastRead
            // An unreadable cloud copy is ignored; this device's copy replaces it below.
            guard decode(remoteData, as: Entry.self) != nil else { break }
            let merged = mergeLastRead(localData: localData, remoteData: remoteData, type: Entry.self)
            if let data = try? BibleStatsStore.encoder.encode(merged) { defaults.set(data, forKey: key) }

        case Self.stats_keyReadingSessions:
            // Sessions merge in mergeSessionsIncoming; this key isn't routed here.
            break

        default:
            break
        }

        // Drop progress for chapters marked unread before the union is republished,
        // so a stale device's verses do not bring them back.
        if Self.chapterProgressKeys.contains(key) {
            BibleStatsStore.shared.resetCaches()
            BibleStatsStore.shared.applyChapterResets()
        }

        // Publish a repaired union back to KVS. This is important when this device
        // had local entries the remote snapshot did not yet contain.
        if let mergedData = defaults.data(forKey: key),
           mergedData != scopedData(forKey: key) {
            let timestamp = Date().timeIntervalSince1970
            setScopedData(mergedData, forKey: key)
            kvs.set(timestamp, forKey: tsKey(for: key))
            defaults.set(timestamp, forKey: tsKey(for: key))
            enqueueKeyForSync(key)
        }

        // Invalidate caches and notify after any merge
        BibleStatsStore.shared.resetCaches()
        AppDataChanges.shared.bibleStatsChanged()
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

    private func mergeContributionMap(localData: Data?, remoteData: Data) -> [String: [String: [String: Int]]] {
        typealias Map = [String: [String: [String: Int]]]
        let local = decode(localData, as: Map.self) ?? [:]
        let remote = decode(remoteData, as: Map.self) ?? [:]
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
