import Foundation

/// One-time upgrades of stored game stats, run once at launch. Each one is guarded by a flag in
/// `UserDefaults`, so it only ever runs a single time per install.
enum GameStatsMigrations {
    static func runAll() {
        migrateLegacyGameKeysIfNeeded()
        removeLegacyWordleDailySelectionIfNeeded()
        removePlayTimeIfNeeded()
    }

    private static let legacyWipeFlagKey = "didWipeLegacyUnsuffixedGameKeys_v1"
    private static let wordleDailyScheduleMigrationFlagKey = "didRemoveLegacyWordleDailySelection_v1"
    private static let playTimeRemovalFlagKey = "didRemoveGamePlayTime_v1"

    /// Daily WORD is now selected from the release-bundled shared schedule. These values held
    /// each device's old random assignment and recency history, so retaining them serves no use.
    private static func removeLegacyWordleDailySelectionIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.wordleDailyScheduleMigrationFlagKey) else { return }

        defaults.removeObject(forKey: "wordleDailyWordAssignment")
        defaults.removeObject(forKey: "wordleRecentDailyWords")
        defaults.set(true, forKey: Self.wordleDailyScheduleMigrationFlagKey)
    }

    /// Time with a game screen open was counted up to 8.8 and is no longer recorded or shown.
    /// Only this device's copies go: the entries already in this device's game ledger stay in
    /// iCloud, where 8.8 still adds them into the game time it shows.
    private static func removePlayTimeIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.playTimeRemovalFlagKey) else { return }

        defaults.removeObject(forKey: "gamesDailyPlaySeconds")
        defaults.removeObject(forKey: "allTimeUsageGameSeconds")
        defaults.set(true, forKey: Self.playTimeRemovalFlagKey)
    }

    private static func migrateLegacyGameKeysIfNeeded() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: Self.legacyWipeFlagKey) else { return }

        let legacyKeys: [String] = [
            "quizAllTimeCorrect",
            "quizAllTimeAnswered",
            "quizAllTimeBestStreak",
            "hangmanAllTimeCorrect",
            "hangmanAllTimeAnswered",
            "hangmanAllTimeBestStreak",
            "beatclockAllTimeCorrect",
            "beatclockAllTimeAnswered",
            "beatclockAllTimeBestStreak",
            "refmatchAllTimeCorrect",
            "refmatchAllTimeAnswered",
            "refmatchAllTimeBestStreak"
        ]

        for key in legacyKeys {
            defaults.removeObject(forKey: key)
        }

        defaults.set(true, forKey: Self.legacyWipeFlagKey)
        AppDataChanges.shared.gameStatsChanged()
    }
}
