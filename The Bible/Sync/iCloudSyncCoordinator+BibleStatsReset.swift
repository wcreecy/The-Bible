import Foundation

// MARK: - Reset helpers (public) — called by Settings

extension iCloudSyncCoordinator {
    func resetAllBibleStatsAndSessions() {
        // 1) Set the new epoch in KVS and locally first. Everything published from here on is
        // stamped with it, and other devices clear their copies when they see it.
        let now = Date().timeIntervalSince1970
        kvs.set(now, forKey: bibleStatsResetEpochKVSKey)
        defaults.set(now, forKey: bibleStatsLastSeenEpochLocalKey)

        // 2) Clear local stores (sessions via API so caches/listeners update)
        SyncStorage.clearLocalReadingSessions()
        BibleStatsStore.shared.clearAllLocal()
        for key in Self.bibleStatsKeys + Self.sessionKeys {
            defaults.removeObject(forKey: tsKey(for: key))
        }

        // 3) Remove KVS copies for Bible stats + sessions keys. Nothing can have been recorded
        // since this reset yet, so they're all old; removing them frees the space.
        let kvsKeysToRemove: [String] = [
            BibleStatsStore.Defaults.keyTotals,
            BibleStatsStore.Defaults.keyDailyTotals,
            BibleStatsStore.Defaults.keyDailyTotalsByBook,
            BibleStatsStore.Defaults.keyReadingContributions,
            BibleStatsStore.Defaults.keyVisitedChapters,
            BibleStatsStore.Defaults.keyLastRead,
            BibleStatsStore.Defaults.keySeenVersesByChapter,
            BibleStatsStore.Defaults.keyChapterCompletionDates,
            BibleStatsStore.Defaults.keyChapterResetDates,
            BibleStatsStore.Defaults.keySeenVersesUpdatedAt,
            BibleStatsStore.Defaults.keyReadingHistoryArchive,
            "readingSessions"
        ]
        for k in kvsKeysToRemove {
            kvs.removeObject(forKey: k)
        }
        removeAllLedgers(Self.readingLedger)

        // Last Read is also mirrored outside the stats store for the widget.
        for key in Self.lastReadWidgetKeys {
            kvs.removeObject(forKey: key)
        }
        if let shared = SyncStorage.appGroupDefaults {
            for key in Self.lastReadWidgetKeys {
                shared.removeObject(forKey: key)
            }
        }

        // 4) Refresh the UI immediately, then flush the deletion to iCloud off-main.
        BibleStatsStore.shared.resetCaches()
        AppDataChanges.shared.bibleStatsChanged()
        DebouncedWidgetReloader.shared.reload(kind: "LastReadWidget")
        let _ = Task.detached {
            CloudKeyValueStore.shared.synchronize()
            await MainActor.run {
                iCloudSyncCoordinator.shared.lastPushDate = Date()
            }
        }
    }
}
