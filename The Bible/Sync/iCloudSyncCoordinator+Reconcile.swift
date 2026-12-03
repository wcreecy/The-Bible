import Foundation

// KVS -> Local: routes incoming values to their domain merge and runs full reconcile passes.
extension iCloudSyncCoordinator {

    // MARK: - KVS -> Local dispatch

    func mergeIncomingKVSValue(forKey key: String) {
        if Self.isDeviceLedgerKey(key) || Self.isDeviceLedgerSharedKey(key) {
            mergeDeviceLedgerIncoming(forKey: key)
            return
        }
        if Self.settingsKeys.contains(key) {
            mergeSettingsIncoming(forKey: key)
            return
        }
        if isGamesDomainKey(key) {
            mergeGamesIncoming(forKey: key)
            return
        }
        if Self.bibleStatsKeys.contains(key) {
            mergeBibleStatsIncoming(forKey: key)
            return
        }
        if Self.sessionKeys.contains(key) {
            mergeSessionsIncoming(forKey: key)
            return
        }
        if Self.prayerStatsKeys.contains(key) {
            mergePrayerStatsIncoming(forKey: key)
            return
        }
        if Self.readingPlanKeys.contains(key) {
            mergeReadingPlansIncoming(forKey: key)
            return
        }
        if Self.guidedPrayerKeys.contains(key) {
            mergeGuidedPrayerIncoming(forKey: key)
            return
        }
        if Self.missedQuestionKeys.contains(key) {
            mergeMissedQuestionsIncoming(forKey: key)
            return
        }
    }

    // MARK: - One-shot reconcile pass at startup/identity change

    func reconcileAllKeysFromKVS() {
        AppPerformance.measure("SyncReconciliation") {
            reconcileAllKeysFromKVSImpl()
        }
    }

    private func reconcileAllKeysFromKVSImpl() {
        // Merge only values that actually exist remotely. Missing keys are ambiguous
        // during downloads and outages; explicit reset epochs are the sole deletion signal.
        let remoteDict = kvs.dictionaryRepresentation

        var mergedGameKey = false
        var touchedAny = false
        var appliedGameReset = false

        // Apply any reading or prayer reset made on another device. Only this device's copy
        // is cleared; the stamps on the cloud values keep anything from before the reset out
        // of the merge below, while activity recorded since the reset is merged as usual.
        let appliedBibleReset = catchUpOnReset(.reading)
        let appliedPrayerReset = catchUpOnReset(.prayer)
        if appliedBibleReset || appliedPrayerReset {
            touchedAny = true
        }

        // Check for a remote Game stats reset epoch; if newer than local, clear local game data only.
        let incomingGameEpoch = kvs.double(forKey: gameStatsResetEpochKVSKey)
        if incomingGameEpoch > 0 {
            let lastSeenGame = defaults.double(forKey: gameStatsLastSeenEpochLocalKey)
            if KVSSyncLifecyclePolicy.shouldApplyReset(remoteEpoch: incomingGameEpoch, lastSeenEpoch: lastSeenGame) {
                // Purge local game data without writing back to KVS (remote reset is authoritative)
                clearAllGameDataLocalOnly()
                for key in allKnownGameDataKeys {
                    kvs.removeObject(forKey: key)
                    kvs.removeObject(forKey: tsKey(for: key))
                }
                for key in Self.missedQuestionKeys {
                    kvs.removeObject(forKey: key)
                }
                appliedGameReset = true
                touchedAny = true
                mergedGameKey = true
                // Stamp last-seen epoch locally to prevent re-clearing
                defaults.set(incomingGameEpoch, forKey: gameStatsLastSeenEpochLocalKey)
                GameStatsLedger.shared.resetForNewEpoch()
            }
        }

        for key in allKnownKeys {
            // A game reset is authoritative. Don't merge stale values that arrived in the
            // same KVS snapshot after the local stores were just cleared. (Reading and prayer
            // values carry their reset epoch, so stale ones are skipped as they're read.)
            if appliedGameReset
                && (allKnownGameDataKeys.contains(key) || Self.missedQuestionKeys.contains(key)) {
                continue
            }
            let hasRemote = (kvs.object(forKey: key) != nil) || (remoteDict.keys.contains(key))

            if hasRemote {
                if isGamesDomainKey(key) {
                    mergedGameKey = true
                }
                mergeIncomingKVSValue(forKey: key)
                touchedAny = true
                continue
            }
        }

        // Each device's records have their own keys, so they aren't in the fixed lists.
        // (The shared keys older versions write are, and were merged above.)
        let deviceLedgerKeys = kvs.dictionaryRepresentation.keys.filter(Self.isDeviceLedgerKey)
        for key in deviceLedgerKeys.sorted() {
            mergeIncomingKVSValue(forKey: key)
            touchedAny = true
        }
        let hasSharedLedgerKey = Self.deviceLedgerSharedKeys.contains { kvs.object(forKey: $0) != nil }
        if (!deviceLedgerKeys.isEmpty || hasSharedLedgerKey) && isInitialDownloadComplete {
            retireInactiveDeviceLedgers()
        }

        if touchedAny {
            BibleStatsStore.shared.resetCaches()

            if mergedGameKey {
                let repaired = normalizeGameCountersInvariant()
                if !repaired.isEmpty {
                    enqueueKeysForSync(repaired)
                }
                DispatchQueue.main.async {
                    AppDataChanges.shared.gameStatsChanged()
                }
            }

            DispatchQueue.main.async {
                AppDataChanges.shared.bibleStatsChanged()
            }
            lastMergeDate = Date()
        }

        if isInitialDownloadComplete {
            GameStatsLedger.shared.reconcile()
        }
        if appliedBibleReset || appliedGameReset || appliedPrayerReset {
            recordReconciliation(result: "Applied a remote reset")
        } else if touchedAny {
            recordReconciliation(result: "Applied remote changes")
        } else {
            recordReconciliation(result: "Up to date")
        }
        AppDataChanges.shared.syncStatusChanged()
    }
}
