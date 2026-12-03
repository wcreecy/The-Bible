import Foundation
import os
import SwiftData
import WidgetKit

/// The kinds of data someone can delete from Settings > Delete Data.
enum AppDataCategory: String, CaseIterable, Identifiable {
    case notes
    case highlights
    case favorites
    case bookmarks
    case prayerList
    case readingData
    case readingPlans
    case prayerAndStudyTime
    case games
    case recentSearches

    var id: Self { self }

    /// What people wrote, saved, or set up themselves, which can't be rebuilt.
    static let content: [Self] = [.notes, .highlights, .favorites, .bookmarks, .prayerList, .readingPlans, .recentSearches]
    /// Stats the app records as it's used. Delete All Stats deletes these together.
    static let stats: [Self] = [.readingData, .prayerAndStudyTime, .games]

    var title: String {
        switch self {
        case .notes: "Notes"
        case .highlights: "Highlights"
        case .favorites: "Favorites"
        case .bookmarks: "Bookmarks & Cross References"
        case .prayerList: "Prayer List"
        case .readingData: "Reading Stats"
        case .readingPlans: "Reading Plans"
        case .prayerAndStudyTime: "Prayer & Study Time"
        case .games: "Game Stats"
        case .recentSearches: "Recent Searches"
        }
    }

    var systemImage: String {
        switch self {
        case .notes: "note.text"
        case .highlights: "highlighter"
        case .favorites: "heart"
        case .bookmarks: "bookmark"
        case .prayerList: "hands.and.sparkles"
        case .readingData: "book"
        case .readingPlans: "calendar"
        case .prayerAndStudyTime: "timer"
        case .games: "gamecontroller"
        case .recentSearches: "magnifyingglass"
        }
    }

    /// What the row says when there's no count to show.
    var summary: String {
        switch self {
        case .notes: "Verse notes and your own notes"
        case .highlights: "Highlighted verses"
        case .favorites: "Favorite verses"
        case .bookmarks: "Bookmarks and saved cross references"
        case .prayerList: "Prayer lists and topics"
        case .readingData: "Reading time, sessions, chapters read, and last read"
        case .readingPlans: "Plans in progress, finished plans, and your own plans"
        case .prayerAndStudyTime: "Prayer timer, study timer, and Study Bible time"
        case .games: "Scores, streaks, daily activity, and review questions"
        case .recentSearches: "Recent Bible searches"
        }
    }

    /// Recent searches are minor and stay on this device, so they skip the hold to confirm.
    var needsHoldToConfirm: Bool { self != .recentSearches }

    /// Asks for Face ID first when the prayer list is locked.
    var needsPrayerListAuthentication: Bool { self == .prayerList }

    var confirmationTitle: String { "Delete \(title)?" }

    /// Whether deleting this category reaches the person's other devices. Library content
    /// syncs only through the CloudKit store; when the app fell back to a local store, it's
    /// deleted on this device alone. Stats and reading plans sync through iCloud key-value
    /// storage, which doesn't depend on the store.
    func deletesOnAllDevices(storeMode: PersistenceStoreMode) -> Bool {
        switch self {
        case .notes, .highlights, .favorites, .bookmarks, .prayerList: storeMode == .cloudKit
        case .readingData, .readingPlans, .prayerAndStudyTime, .games: true
        case .recentSearches: false
        }
    }

    func confirmationMessage(storeMode: PersistenceStoreMode) -> String {
        let devices = deletesOnAllDevices(storeMode: storeMode) ? "on all your devices" : "on this device"
        return switch self {
        case .notes:
            "Every verse note and personal note will be deleted \(devices). Highlights on those verses stay."
        case .highlights:
            "Every highlight will be removed \(devices). Notes written on highlighted verses stay."
        case .favorites:
            "Every favorite verse will be removed \(devices)."
        case .bookmarks:
            "Every bookmark and saved cross reference will be deleted \(devices)."
        case .prayerList:
            "Every prayer list and topic, including answered and archived prayers, will be deleted \(devices)."
        case .readingData:
            "Reading time, sessions, chapters read, and your last read position will be deleted on all your devices. Reading plan days already checked off stay."
        case .readingPlans:
            "Every plan in progress or finished will be stopped, and plans you made will be deleted, on all your devices."
        case .prayerAndStudyTime:
            "Prayer timer, study timer, and Study Bible time will be deleted on all your devices. Time saved to Apple Health stays there."
        case .games:
            "All game stats will be deleted on all your devices: all-time counters, daily activity, streaks, best scores, per-game charts, and review questions."
        case .recentSearches:
            "Your recent Bible searches will be cleared on this device."
        }
    }
}

/// Deletes the data behind each `AppDataCategory`, here and on every device signed in to the
/// same iCloud account. SwiftData deletions sync through CloudKit; stats resets stamp a reset
/// epoch so other devices clear their copies instead of restoring them.
@MainActor
enum AppDataEraser {
    /// How many items a category holds, or nil when it isn't a list of things or they
    /// couldn't be counted. An unknown count leaves the row enabled, so a failed fetch can't
    /// hide data that's still there.
    static func count(of category: AppDataCategory, in context: ModelContext) -> Int? {
        do {
            return try itemCount(of: category, in: context)
        } catch {
            logger.error("Couldn't count \(category.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private static func itemCount(of category: AppDataCategory, in context: ModelContext) throws -> Int? {
        switch category {
        case .notes:
            let verseNotes = try context.fetch(FetchDescriptor<VerseNote>())
            let userNotes = try context.fetchCount(FetchDescriptor<UserNote>())
            return verseNotes.filter(hasWrittenText).count + userNotes
        case .highlights:
            return try context.fetchCount(FetchDescriptor<VerseNote>(predicate: #Predicate { $0.highlightColor != "" }))
        case .favorites:
            return try context.fetchCount(FetchDescriptor<Favorite>())
        case .bookmarks:
            let bookmarks = try context.fetchCount(FetchDescriptor<Bookmark>())
            let crossReferences = try context.fetchCount(FetchDescriptor<SavedCrossReference>())
            return bookmarks + crossReferences
        case .prayerList:
            // Lists count too: an empty list is still something to delete.
            let lists = try context.fetchCount(FetchDescriptor<PrayerList>())
            let topics = try context.fetchCount(FetchDescriptor<PrayerTopic>())
            return lists + topics
        case .readingPlans:
            let store = ReadingPlanStore.shared
            return store.activePlans.count + store.finishedPlans.count + store.customPlans.count
        case .recentSearches:
            return BibleSearchModel.savedRecentSearchCount
        case .readingData, .prayerAndStudyTime, .games:
            return nil
        }
    }

    static func delete(_ category: AppDataCategory, in context: ModelContext) throws {
        switch category {
        case .notes:
            try deleteNotes(in: context)
        case .highlights:
            try deleteHighlights(in: context)
        case .favorites:
            try context.delete(model: Favorite.self)
            try context.save()
        case .bookmarks:
            try context.delete(model: Bookmark.self)
            try context.delete(model: SavedCrossReference.self)
            try context.save()
        case .prayerList:
            // Topics without a list wouldn't go with their lists, so delete both.
            try context.delete(model: PrayerTopic.self)
            try context.delete(model: PrayerList.self)
            try context.save()
            WidgetCenter.shared.reloadTimelines(ofKind: GuidedPrayerWidgetMirror.widgetKind)
        case .readingData:
            try context.delete(model: ReadingProgress.self)
            try context.save()
            iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions()
            ReadingPositionStore.shared.clear()
            AppDataChanges.shared.chapterProgressChanged()
        case .readingPlans:
            ReadingPlanStore.shared.clearAll()
        case .prayerAndStudyTime:
            iCloudSyncCoordinator.shared.resetAllPrayerAndStudyTime()
        case .games:
            iCloudSyncCoordinator.shared.resetAllGameDataToZero()
        case .recentSearches:
            BibleSearchModel.clearRecentSearches()
        }
    }

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "The Bible", category: "AppDataEraser")

    /// Deletes each category, going on past any that fail. Each category saves on its own, so
    /// earlier ones stay deleted when a later one fails; the result says which is which.
    static func delete(_ categories: [AppDataCategory], in context: ModelContext) -> AppDataDeletionResult {
        deleteEach(categories, rollback: context.rollback) { try delete($0, in: context) }
    }

    /// Runs `delete` for each category. A failure discards that category's unsaved changes, so
    /// the next category's save can't commit half of it, and the rest still go ahead. Every
    /// deletion is safe to repeat, so a retry can run just the failures.
    static func deleteEach(
        _ categories: [AppDataCategory],
        rollback: () -> Void,
        delete: (AppDataCategory) throws -> Void
    ) -> AppDataDeletionResult {
        var result = AppDataDeletionResult()
        for category in categories {
            do {
                try delete(category)
                result.deleted.append(category)
            } catch {
                rollback()
                result.failed.append(category)
                logger.error("Couldn't delete \(category.rawValue, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        return result
    }

    /// What the app keeps on this device outside the categories and settings: unfinished
    /// WORD boards, the Practice word order, recently asked questions, Book Order's saved
    /// misses and recently seen books, and where each Book Story retelling was left.
    static let unfinishedGameAndStudyKeys = [
        AppStorageKey.wordleDailyProgress,
        AppStorageKey.wordlePracticeProgress,
        AppStorageKey.wordlePracticeWordBag,
        AppStorageKey.wordleLastPracticeWord,
        AppStorageKey.gameQuestionRecency,
        AppStorageKey.bookOrderSavedPuzzles,
        AppStorageKey.bookOrderBookLastSeen,
        AppStorageKey.bookStoryProgress
    ]

    /// Deletes every category, then the rest of what the app keeps: the pinned verse, prayer
    /// reminders, unfinished games, and every setting. A retry passes just the categories
    /// that failed.
    ///
    /// The rest waits until every category is gone. Resetting settings turns off the prayer
    /// list lock, so it must not run while a prayer list it protects is still there.
    static func deleteEverything(
        _ categories: [AppDataCategory] = AppDataCategory.allCases,
        in context: ModelContext
    ) async -> AppDataDeletionResult {
        var result = delete(categories, in: context)
        guard result.failed.isEmpty else { return result }

        await PinnedVerseStore.shared.clear()

        let reminders = PrayerReminderStore.shared
        reminders.reminders.map(\.id).forEach(reminders.delete)

        unfinishedGameAndStudyKeys.forEach(UserDefaults.standard.removeObject(forKey:))

        AppSettingsReset.perform()
        result.deletedEverythingElse = true
        return result
    }

    // MARK: - Notes and highlights

    /// Highlights live on verse notes, so a highlighted verse keeps its note with the writing
    /// removed, and a note without a highlight is deleted.
    private static func deleteNotes(in context: ModelContext) throws {
        for note in try context.fetch(FetchDescriptor<VerseNote>()) {
            if note.highlightColor.isEmpty {
                context.delete(note)
            } else if hasWrittenText(note) {
                note.title = ""
                note.content = ""
                note.formattedContent = nil
                note.isFavorite = false
                note.updatedAt = Date()
            }
        }
        try context.delete(model: UserNote.self)
        try context.save()

        let drafts = URL.applicationSupportDirectory.appending(path: "NoteDrafts", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: drafts)
    }

    /// Removes each highlight; a highlight-only note goes with it, and a written note stays.
    private static func deleteHighlights(in context: ModelContext) throws {
        let highlighted = try context.fetch(FetchDescriptor<VerseNote>(predicate: #Predicate { $0.highlightColor != "" }))
        for note in highlighted {
            if hasWrittenText(note) {
                note.highlightColor = ""
                note.updatedAt = Date()
            } else {
                context.delete(note)
            }
        }
        try context.save()
    }

    /// Whether a note has writing of its own, beyond the highlight and the verse reference.
    /// Matches the rule the verse menu uses when a highlight is removed.
    private static func hasWrittenText(_ note: VerseNote) -> Bool {
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = note.content.trimmingCharacters(in: .whitespacesAndNewlines)
        return !title.isEmpty || (!content.isEmpty && content != note.reference)
    }
}

/// What a deletion did: the categories it deleted and the ones that failed.
struct AppDataDeletionResult: Equatable {
    var deleted: [AppDataCategory] = []
    var failed: [AppDataCategory] = []
    /// Whether Delete All Data also deleted the pinned verse, prayer reminders, and settings.
    var deletedEverythingElse = false

    /// Tells the person exactly what's gone and what's left, for the alert after a failure.
    /// `waitingOnEverythingElse` is true when a Delete All Data retry still has the pinned
    /// verse, reminders, and settings to do.
    func failureMessage(waitingOnEverythingElse: Bool) -> String {
        let failedTitles = failed.map(\.title).formatted(.list(type: .and))
        var message: String
        if deleted.isEmpty {
            message = "Nothing was deleted."
        } else {
            let deletedTitles = deleted.map(\.title).formatted(.list(type: .and))
            message = "Deleted \(deletedTitles), but couldn’t delete \(failedTitles)."
        }
        if waitingOnEverythingElse {
            message += " Your pinned verse, prayer reminders, and settings are kept until everything else is deleted."
        }
        message += deleted.isEmpty ? " Please try again." : " Try Again deletes only what’s left."
        return message
    }
}

/// Delete All Data didn't finish. Thrown where a caller only needs to know that.
struct AppDataDeletionError: LocalizedError {
    let result: AppDataDeletionResult

    var errorDescription: String? {
        result.failureMessage(waitingOnEverythingElse: !result.deletedEverythingElse)
    }
}
