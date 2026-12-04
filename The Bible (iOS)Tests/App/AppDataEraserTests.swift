import Foundation
import Testing
@testable import Bible

@MainActor
struct AppDataEraserTests {
    private struct SaveFailed: Error {}

    @Test func aFailureDoesNotStopTheRest() {
        var attempted: [AppDataCategory] = []
        var rollbacks = 0
        let result = AppDataEraser.deleteEach(
            [.notes, .highlights, .favorites],
            rollback: { rollbacks += 1 }
        ) { category in
            attempted.append(category)
            if category == .highlights { throw SaveFailed() }
        }

        #expect(attempted == [.notes, .highlights, .favorites])
        #expect(result.deleted == [.notes, .favorites])
        #expect(result.failed == [.highlights])
        // Only the failed category's unsaved changes are discarded.
        #expect(rollbacks == 1)
    }

    @Test func everythingSucceedingReportsNoFailures() {
        let result = AppDataEraser.deleteEach(AppDataCategory.stats, rollback: {}) { _ in }

        #expect(result.deleted == AppDataCategory.stats)
        #expect(result.failed.isEmpty)
    }

    @Test func nothingDeletedSaysSo() {
        let result = AppDataDeletionResult(deleted: [], failed: [.notes])

        #expect(result.failureMessage(waitingOnEverythingElse: false) == "Nothing was deleted. Please try again.")
    }

    @Test func partialDeletionNamesWhatWasAndWasNotDeleted() {
        let result = AppDataDeletionResult(deleted: [.notes, .favorites], failed: [.highlights])
        let message = result.failureMessage(waitingOnEverythingElse: false)

        #expect(message == "Deleted Notes and Favorites, but couldn’t delete Highlights. Try Again deletes only what’s left.")
    }

    @Test func deleteAllExplainsWhatItKeptBack() {
        let result = AppDataDeletionResult(deleted: [.notes], failed: [.prayerList])
        let message = result.failureMessage(waitingOnEverythingElse: true)

        #expect(message.contains("Deleted Notes, but couldn’t delete Prayer List."))
        #expect(message.contains("settings are kept until everything else is deleted"))
    }

    @Test func libraryDeletionsOnlyPromiseOtherDevicesWhenTheLibrarySyncs() {
        #expect(AppDataCategory.notes.confirmationMessage(storeMode: .cloudKit).contains("on all your devices"))
        #expect(AppDataCategory.notes.confirmationMessage(storeMode: .localOnly).contains("on this device"))
        // Stats sync through iCloud key-value storage whatever the library store is.
        #expect(AppDataCategory.games.deletesOnAllDevices(storeMode: .localOnly))
        #expect(!AppDataCategory.recentSearches.deletesOnAllDevices(storeMode: .cloudKit))
    }

    @Test func deleteAllCoversUnfinishedGamesAndQuestionHistory() {
        let keys = AppDataEraser.unfinishedGameAndStudyKeys
        #expect(keys.contains(AppStorageKey.wordleDailyProgress))
        #expect(keys.contains(AppStorageKey.wordlePracticeProgress))
        #expect(keys.contains(AppStorageKey.gameQuestionRecency))
    }

    /// Every game stat the ledger syncs, play time included, is cleared by Delete Game Stats, so
    /// a key added to one list and not the other can't survive a reset.
    @Test func gameResetClearsEveryLedgerManagedStat() {
        let resetKeys = Set(
            iCloudSyncCoordinator.allGameCounterKeys
                + iCloudSyncCoordinator.resettableSyncedGameDataKeys
                + iCloudSyncCoordinator.resettableLocalGameDataKeys
        )
        let ledgerKeys = GameStatsLedger.counterKeys
            .union(GameStatsLedger.sumMapKeys)
            .union(GameStatsLedger.maxMapKeys)
            .union(GameStatsLedger.nestedMapKeys)

        #expect(ledgerKeys.subtracting(resetKeys).isEmpty, "Not reset: \(ledgerKeys.subtracting(resetKeys).sorted())")
        #expect(resetKeys.contains("gamesDailyAnswered_trivia"))
        #expect(resetKeys.contains(GameStats.allTimePlaySecondsKey))
        #expect(resetKeys.contains(GameStats.dailyPlaySecondsKey))
    }
}
