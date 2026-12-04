import Foundation

// Resetting game stats, locally and on every device, plus repairs to synced counters.

@MainActor
extension iCloudSyncCoordinator {
    // Centralized reset for all game counters (all scoreboard keys).
    func resetAllGameCountersToZero() {
        for key in Self.allGameCounterKeys {
            defaults.set(0, forKey: key)
            writeLocalTimestampNow(for: key)
            kvs.set(Int(0), forKey: key)
            writeRemoteTimestampNow(for: key)
        }
        enqueueKeysForSync(Set(Self.allGameCounterKeys))

        AppDataChanges.shared.gameStatsChanged()
    }

    // Local-only purge of all game-related data (used when a newer remote reset epoch is observed).
    // Clears the same keys as `resetAllGameDataToZero`, from the same lists, so the two can't drift.
    func clearAllGameDataLocalOnly() {
        // 1) Remove numeric counters locally (let remote zeros/timestamps win)
        for key in Self.allGameCounterKeys {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: tsKey(for: key))
        }

        // 1b) Clear local-only persistent streak caches (Beat the Clock + Verses + Hangman + Book Order)
        for key in Self.allPersistentStreakKeys {
            defaults.removeObject(forKey: key)
        }

        // 2) Clear daily maps, last played, and per-game analytics locally
        for key in Self.resettableSyncedGameDataKeys + Self.resettableLocalGameDataKeys {
            defaults.removeObject(forKey: key)
        }

        // 3) Clear the Review Round history
        MissedGameQuestionStore.shared.clearAll()

        // 4) Notify UI to recompute derived metrics to zero
        AppDataChanges.shared.gameStatsChanged()
    }

    // Full wipe of all game-related data: counters, daily maps (overall + per-game), and last played.
    func resetAllGameDataToZero() {
        // 1) Reset all-time counters (includes WORD extras)
        resetAllGameCountersToZero()

        // 1b) Clear the saved records: streaks, best scores, and best times. They sync, so the
        // iCloud copies go too, or a merge would bring them back.
        for key in Self.allPersistentStreakKeys {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: tsKey(for: key))
            kvs.removeObject(forKey: key)
            kvs.removeObject(forKey: tsKey(for: key))
        }

        // 2) Clear daily maps, last played, WORD results, and per-game analytics here and in iCloud
        for key in Self.resettableSyncedGameDataKeys {
            defaults.removeObject(forKey: key)
            kvs.removeObject(forKey: key)
        }
        enqueueKeysForSync(Self.resettableSyncedGameDataKeys)

        // 2b) Clear per-book daily analytics and WORD's daily completion flags, so Daily isn't
        // "completed" after the reset
        for key in Self.resettableLocalGameDataKeys {
            defaults.removeObject(forKey: key)
        }

        // 3) Clear the Review Round history here and in iCloud so no device can restore it
        MissedGameQuestionStore.shared.clearAll()
        for key in Self.missedQuestionKeys {
            kvs.removeObject(forKey: key)
        }

        // 4) Set/reset the Game Stats reset epoch in both KVS and local so older devices won’t re-populate
        beginReset(epochKVSKey: gameStatsResetEpochKVSKey, lastSeenEpochKey: gameStatsLastSeenEpochLocalKey)

        // 4b) Start an empty per-device ledger for the new epoch so older ledgers,
        // including those from other devices, no longer count toward totals.
        GameStatsLedger.shared.resetForNewEpoch()

        // 5) Notify UI to recompute all derived metrics to zero (streaks, Qs/day, 7D accuracy, per-game charts, insights)
        AppDataChanges.shared.gameStatsChanged()

        // 6) Immediately push all known keys so zeros/removals propagate across devices now (also flushes epoch)
        pushAllNow()
    }

    // Invariant repair: answered >= correct for all games
    // Returns set of keys that were changed (for debounced sync)
    @discardableResult
    func normalizeGameCountersInvariant() -> Set<String> {
        var changed: Set<String> = []

        func repairPair(correctKey: String, answeredKey: String) {
            let c = max(0, defaults.integer(forKey: correctKey))
            let a = max(0, defaults.integer(forKey: answeredKey))
            if a < c {
                // Local only: the ledger publishes the change on its next reconcile.
                defaults.set(c, forKey: answeredKey)
                changed.insert(answeredKey)
            }
        }

        func repairSuffixed(prefix: String, diffs: [String]) {
            for d in diffs {
                let cKey = "\(prefix)AllTimeCorrect_\(d)"
                let aKey = "\(prefix)AllTimeAnswered_\(d)"
                repairPair(correctKey: cKey, answeredKey: aKey)
            }
        }

        // Hangman (easy/normal/medium/hard/all) + legacy unsuffixed
        repairSuffixed(prefix: "hangman", diffs: ["easy","normal","medium","hard","all"])
        repairPair(correctKey: "hangmanAllTimeCorrect", answeredKey: "hangmanAllTimeAnswered")

        // Beat the Clock — include normal, medium (legacy), and combined "all"
        repairSuffixed(prefix: "beatclock", diffs: ["easy","normal","medium","hard","all"])

        // Verses (new) + Reference Match (legacy) — include combined "all"
        repairSuffixed(prefix: "versematch", diffs: ["easy","normal","medium","hard","all"])
        repairSuffixed(prefix: "refmatch", diffs: ["easy","normal","medium","hard"])
        repairPair(correctKey: "refmatchAllTimeCorrect", answeredKey: "refmatchAllTimeAnswered")

        // Quiz — include combined "all" so shared all-time stays consistent
        repairSuffixed(prefix: "quiz", diffs: ["easy","normal","hard","all"])
        repairPair(correctKey: "quizAllTimeCorrect", answeredKey: "quizAllTimeAnswered")

        // Who am I? — include combined "all" + legacy unsuffixed
        repairSuffixed(prefix: "whoami", diffs: ["easy","normal","hard","all"])
        repairPair(correctKey: "whoamiAllTimeCorrect", answeredKey: "whoamiAllTimeAnswered")

        // Book Order (easy/normal/hard/expert/all) + legacy unsuffixed
        repairSuffixed(prefix: "bookorder", diffs: ["easy","normal","hard","expert","all"])
        repairPair(correctKey: "bookorderAllTimeCorrect", answeredKey: "bookorderAllTimeAnswered")

        // Wordle (daily/free/all + normal/hard)
        repairSuffixed(prefix: "wordle", diffs: ["daily","free","all","normal","hard"])

        // Word Search (easy/normal/hard/all)
        repairSuffixed(prefix: "wordsearch", diffs: ["easy","normal","hard","all"])

        return changed
    }

    // One-time migration: copy legacy refmatch* values into new versematch* if the latter are zero.
    // Returns set of versematch keys that were written (for debounced sync).
    @discardableResult
    func migrateRefMatchToVerseMatchIfNeeded() -> Set<String> {
        var changed: Set<String> = []
        let diffs = ["easy","normal","medium","hard"]

        func copyIfNeeded(suffix: String) {
            let srcC = "refmatchAllTimeCorrect_\(suffix)"
            let srcA = "refmatchAllTimeAnswered_\(suffix)"
            let srcB = "refmatchAllTimeBestStreak_\(suffix)"

            let dstC = "versematchAllTimeCorrect_\(suffix)"
            let dstA = "versematchAllTimeAnswered_\(suffix)"
            let dstB = "versematchAllTimeBestStreak_\(suffix)"

            let srcCv = max(0, defaults.integer(forKey: srcC))
            let srcAv = max(0, defaults.integer(forKey: srcA))
            let srcBv = max(0, defaults.integer(forKey: srcB))

            let dstCv = max(0, defaults.integer(forKey: dstC))
            let dstAv = max(0, defaults.integer(forKey: dstA))
            let dstBv = max(0, defaults.integer(forKey: dstB))

            let hasSrc = (srcCv + srcAv + srcBv) > 0
            let hasDst = (dstCv + dstAv + dstBv) > 0

            guard hasSrc, !hasDst else { return }

            // Copy source into destination
            // Local only: the ledger publishes the copied values on its next reconcile.
            defaults.set(srcCv, forKey: dstC)
            defaults.set(srcAv, forKey: dstA)
            defaults.set(srcBv, forKey: dstB)

            changed.formUnion([dstC, dstA, dstB])
        }

        for d in diffs { copyIfNeeded(suffix: d) }
        return changed
    }
}
