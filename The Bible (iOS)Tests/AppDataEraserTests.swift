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

        #expect(message == "Notes and Favorites were deleted, but Highlights couldn’t be. Try Again deletes only what’s left.")
    }

    @Test func deleteAllExplainsWhatItKeptBack() {
        let result = AppDataDeletionResult(deleted: [.notes], failed: [.prayerList])
        let message = result.failureMessage(waitingOnEverythingElse: true)

        #expect(message.contains("Notes was deleted, but Prayer List couldn’t be."))
        #expect(message.contains("settings are kept until everything else is deleted"))
    }
}
