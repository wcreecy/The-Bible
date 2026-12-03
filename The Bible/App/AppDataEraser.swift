import Foundation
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

    /// Writing and saved verses people made themselves, which can't be rebuilt.
    static let content: [Self] = [.notes, .highlights, .favorites, .bookmarks, .prayerList]
    /// Stats and history the app records as it's used.
    static let activity: [Self] = [.readingData, .readingPlans, .prayerAndStudyTime, .games, .recentSearches]

    var title: String {
        switch self {
        case .notes: "Notes"
        case .highlights: "Highlights"
        case .favorites: "Favorites"
        case .bookmarks: "Bookmarks & Cross References"
        case .prayerList: "Prayer List"
        case .readingData: "Reading Data"
        case .readingPlans: "Reading Plans"
        case .prayerAndStudyTime: "Prayer & Study Time"
        case .games: "Game Data"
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

    var confirmationMessage: String {
        switch self {
        case .notes:
            "Every verse note and personal note will be deleted on all your devices. Highlights on those verses stay."
        case .highlights:
            "Every highlight will be removed on all your devices. Notes written on highlighted verses stay."
        case .favorites:
            "Every favorite verse will be removed on all your devices."
        case .bookmarks:
            "Every bookmark and saved cross reference will be deleted on all your devices."
        case .prayerList:
            "Every prayer list and topic, including answered and archived prayers, will be deleted on all your devices."
        case .readingData:
            "Reading time, sessions, chapters read, and your last read position will be deleted on all your devices. Reading plan days already checked off stay."
        case .readingPlans:
            "Every plan in progress or finished will be stopped, and plans you made will be deleted, on all your devices."
        case .prayerAndStudyTime:
            "Prayer timer, study timer, and Study Bible time will be deleted on all your devices. Time saved to Apple Health stays there."
        case .games:
            "All game data will be deleted on all your devices: all-time counters, daily activity, streaks, best scores, per-game charts, and review questions."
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
    /// How many items a category holds, or nil when it isn't a list of things.
    static func count(of category: AppDataCategory, in context: ModelContext) -> Int? {
        switch category {
        case .notes:
            let verseNotes = (try? context.fetch(FetchDescriptor<VerseNote>())) ?? []
            let userNotes = (try? context.fetchCount(FetchDescriptor<UserNote>())) ?? 0
            return verseNotes.filter(hasWrittenText).count + userNotes
        case .highlights:
            return (try? context.fetchCount(FetchDescriptor<VerseNote>(predicate: #Predicate { $0.highlightColor != "" }))) ?? 0
        case .favorites:
            return (try? context.fetchCount(FetchDescriptor<Favorite>())) ?? 0
        case .bookmarks:
            let bookmarks = (try? context.fetchCount(FetchDescriptor<Bookmark>())) ?? 0
            let crossReferences = (try? context.fetchCount(FetchDescriptor<SavedCrossReference>())) ?? 0
            return bookmarks + crossReferences
        case .prayerList:
            return (try? context.fetchCount(FetchDescriptor<PrayerTopic>())) ?? 0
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

    /// Deletes every category, then the rest of what the app keeps: the pinned verse, note
    /// drafts, prayer reminders, and every setting.
    static func deleteEverything(in context: ModelContext) async throws {
        for category in AppDataCategory.allCases {
            try delete(category, in: context)
        }

        await PinnedVerseStore.shared.clear()

        let drafts = URL.applicationSupportDirectory.appending(path: "NoteDrafts", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: drafts)

        let reminders = PrayerReminderStore.shared
        reminders.reminders.map(\.id).forEach(reminders.delete)

        AppSettingsReset.perform()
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
