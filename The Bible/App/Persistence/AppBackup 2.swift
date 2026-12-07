import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

/// A copy of everything people wrote, saved, or set up themselves, as a file they keep.
///
/// Stats aren't included: they're rebuilt as the app is used, and resetting them is usually
/// why someone deletes. Settings aren't included either, so a restore never changes how the
/// app is set up.
nonisolated struct AppBackup: Codable, Equatable, Sendable {
    /// Raised whenever the format changes in a way older versions can't read.
    static let currentFormatVersion = 1

    var formatVersion = Self.currentFormatVersion
    var createdAt: Date
    var verseNotes: [VerseNoteRecord] = []
    var userNotes: [UserNoteRecord] = []
    var favorites: [SavedVerseRecord] = []
    var bookmark: SavedVerseRecord?
    var savedCrossReferences: [CrossReferenceRecord] = []
    var prayerLists: [PrayerListRecord] = []
    /// Topics that belong to no list.
    var unlistedPrayerTopics: [PrayerTopicRecord] = []
    /// Plans in progress or finished, and plans the person made. Stopped and deleted ones are
    /// left out.
    var readingPlans = ReadingPlansDocument()

    struct VerseNoteRecord: Codable, Equatable, Sendable {
        var title: String
        var bookName: String
        var chapterNumber: Int
        var verseNumber: Int
        var endVerseNumber: Int
        var verseText: String
        var translation: String
        var content: String
        var formattedContent: Data?
        var highlightColor: String
        var categoryRawValue: String
        var isFavorite: Bool
        var createdAt: Date?
        var updatedAt: Date?

        var reference: String {
            let last = max(verseNumber, endVerseNumber)
            let start = "\(bookName) \(chapterNumber):\(verseNumber)"
            return last > verseNumber ? "\(start)–\(last)" : start
        }

        var hasWriting: Bool {
            VerseNote.hasWriting(title: title, content: content, reference: reference)
        }
    }

    struct UserNoteRecord: Codable, Equatable, Sendable {
        var title: String
        var content: String
        var formattedContent: Data?
        var categoryRawValue: String
        var sourceBookName: String
        var sourceChapterNumber: Int
        var passageReference: String
        var sermonSpeaker: String
        var sermonLocation: String
        var sermonDate: Date?
        var isFavorite: Bool
        var createdAt: Date?
        var updatedAt: Date?
    }

    /// A favorite or the bookmark.
    struct SavedVerseRecord: Codable, Equatable, Sendable {
        var bookName: String
        var chapterNumber: Int
        var verseNumber: Int
        var verseText: String
        var translation: String
        var createdAt: Date
        /// A favorite's flashcard progress, once it's been practiced. Absent from bookmarks
        /// and from backups made before flashcards remembered progress.
        var memoryLevel: Int?
        var memoryDueAt: Date?
        var memoryPracticedAt: Date?
        var memoryStartedAt: Date?
        /// Whether the favorite is left out of flashcards; absent means it isn't.
        var memorySkipped: Bool?
    }

    struct CrossReferenceRecord: Codable, Equatable, Sendable {
        var entryID: Int
        var savedAt: Date?
    }

    struct PrayerListRecord: Codable, Equatable, Sendable {
        var identifier: String
        var name: String
        var sortOrder: Int
        var createdAt: Date?
        var suggestionRawValue: String
        var topics: [PrayerTopicRecord]
    }

    struct PrayerTopicRecord: Codable, Equatable, Sendable {
        var identifier: String
        var title: String
        var notes: String
        var categoryRawValue: String
        var verseReferences: [String]
        var isPinned: Bool
        var isForNextSession: Bool
        var archivesWhenPrayed: Bool
        var isOnlyWhenTriggered: Bool
        var prayerWeekdays: [Int]
        var prayerMonthlyOrdinal: Int?
        var prayerMonthlyWeekday: Int?
        var eventDate: Date?
        var archivesAfterEventDate: Bool
        var answeredAt: Date?
        var answerNote: String
        var archivedAt: Date?
        var lastPrayedAt: Date?
        var prayedCount: Int
        var prayedDates: [Date]
        var skippedUntil: Date?
        var sortOrder: Int
        var createdAt: Date?
        var updatedAt: Date?
    }

    // MARK: - Summary

    /// How much of each kind a backup holds, or a restore added.
    struct Counts: Equatable, Sendable {
        var notes = 0
        var highlights = 0
        var favorites = 0
        var bookmarks = 0
        var crossReferences = 0
        var prayerLists = 0
        var prayerTopics = 0
        var readingPlans = 0

        var total: Int {
            notes + highlights + favorites + bookmarks + crossReferences + prayerLists + prayerTopics + readingPlans
        }

        /// "42 notes, 18 highlights, and 3 prayer lists", leaving out kinds with none.
        var summary: String {
            let parts: [String] = [
                Self.phrase(notes, "note", "notes"),
                Self.phrase(highlights, "highlight", "highlights"),
                Self.phrase(favorites, "favorite", "favorites"),
                Self.phrase(bookmarks, "bookmark", "bookmarks"),
                Self.phrase(crossReferences, "saved cross reference", "saved cross references"),
                Self.phrase(prayerLists, "prayer list", "prayer lists"),
                Self.phrase(prayerTopics, "prayer topic", "prayer topics"),
                Self.phrase(readingPlans, "reading plan", "reading plans")
            ].compactMap { $0 }
            return parts.formatted(.list(type: .and))
        }

        private static func phrase(_ count: Int, _ singular: String, _ plural: String) -> String? {
            guard count > 0 else { return nil }
            return "\(count.formatted()) \(count == 1 ? singular : plural)"
        }
    }

    var counts: Counts {
        Counts(
            notes: verseNotes.filter(\.hasWriting).count + userNotes.count,
            highlights: verseNotes.filter { !$0.highlightColor.isEmpty }.count,
            favorites: favorites.count,
            bookmarks: bookmark == nil ? 0 : 1,
            crossReferences: savedCrossReferences.count,
            prayerLists: prayerLists.count,
            prayerTopics: prayerLists.reduce(0) { $0 + $1.topics.count } + unlistedPrayerTopics.count,
            readingPlans: readingPlans.enrollments.count + readingPlans.customPlans.count
        )
    }

    // MARK: - File format

    enum ReadError: LocalizedError, Equatable {
        case unreadable
        case newerVersion

        var errorDescription: String? {
            switch self {
            case .unreadable: "This file isn’t a backup from this app, or it’s damaged."
            case .newerVersion: "This backup was made by a newer version of the app. Update the app to restore it."
            }
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> AppBackup {
        // Read the version first, so a newer backup says so instead of failing as damaged.
        struct Version: Decodable { var formatVersion: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: data) else {
            throw ReadError.unreadable
        }
        guard version.formatVersion <= currentFormatVersion else { throw ReadError.newerVersion }
        guard let backup = try? JSONDecoder().decode(AppBackup.self, from: data) else {
            throw ReadError.unreadable
        }
        return backup
    }

    /// "Bible Backup 2026-12-03", the name suggested when saving.
    var suggestedFilename: String {
        "Bible Backup \(createdAt.formatted(.iso8601.year().month().day()))"
    }
}

/// The backup as a file, for the system's save panel.
nonisolated struct AppBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Making a backup

@MainActor
enum AppBackupMaker {
    static func make(
        in context: ModelContext,
        plans: ReadingPlanStore? = nil,
        now: Date = Date()
    ) throws -> AppBackup {
        // A default argument can't name the main-actor store, so it's resolved here.
        let plans = plans ?? .shared
        var backup = AppBackup(createdAt: now)

        backup.verseNotes = try context.fetch(FetchDescriptor<VerseNote>()).map { note in
            AppBackup.VerseNoteRecord(
                title: note.title,
                bookName: note.bookName,
                chapterNumber: note.chapterNumber,
                verseNumber: note.verseNumber,
                endVerseNumber: note.endVerseNumber,
                verseText: note.verseText,
                translation: note.translation,
                content: note.content,
                formattedContent: note.formattedContent,
                highlightColor: note.highlightColor,
                categoryRawValue: note.categoryRawValue,
                isFavorite: note.isFavorite,
                createdAt: note.createdAt,
                updatedAt: note.updatedAt
            )
        }

        backup.userNotes = try context.fetch(FetchDescriptor<UserNote>()).map { note in
            AppBackup.UserNoteRecord(
                title: note.title,
                content: note.content,
                formattedContent: note.formattedContent,
                categoryRawValue: note.categoryRawValue,
                sourceBookName: note.sourceBookName,
                sourceChapterNumber: note.sourceChapterNumber,
                passageReference: note.passageReference,
                sermonSpeaker: note.sermonSpeaker,
                sermonLocation: note.sermonLocation,
                sermonDate: note.sermonDate,
                isFavorite: note.isFavorite,
                createdAt: note.createdAt,
                updatedAt: note.updatedAt
            )
        }

        backup.favorites = try context.fetch(FetchDescriptor<Favorite>()).map {
            let isPracticed = !$0.memory.isNew
            return AppBackup.SavedVerseRecord(
                bookName: $0.bookName,
                chapterNumber: $0.chapterNumber,
                verseNumber: $0.verseNumber,
                verseText: $0.verseText,
                translation: $0.translation,
                createdAt: $0.createdAt,
                memoryLevel: isPracticed ? $0.memoryLevel : nil,
                memoryDueAt: isPracticed ? $0.memoryDueAt : nil,
                memoryPracticedAt: $0.memoryPracticedAt,
                memoryStartedAt: $0.memoryStartedAt,
                memorySkipped: $0.memorySkipped ? true : nil
            )
        }

        var newestBookmark = FetchDescriptor<Bookmark>(sortBy: [SortDescriptor(\Bookmark.createdAt, order: .reverse)])
        newestBookmark.fetchLimit = 1
        backup.bookmark = try context.fetch(newestBookmark).first.map {
            AppBackup.SavedVerseRecord(
                bookName: $0.bookName,
                chapterNumber: $0.chapterNumber,
                verseNumber: $0.verseNumber,
                verseText: $0.verseText,
                translation: $0.translation,
                createdAt: $0.createdAt
            )
        }

        backup.savedCrossReferences = try context.fetch(FetchDescriptor<SavedCrossReference>()).map {
            AppBackup.CrossReferenceRecord(entryID: $0.entryID, savedAt: $0.savedAt)
        }

        backup.prayerLists = try context.fetch(FetchDescriptor<PrayerList>()).map { list in
            AppBackup.PrayerListRecord(
                identifier: list.identifier,
                name: list.name,
                sortOrder: list.sortOrder,
                createdAt: list.createdAt,
                suggestionRawValue: list.suggestionRawValue,
                topics: (list.topics ?? []).map(record(for:))
            )
        }
        backup.unlistedPrayerTopics = try context.fetch(FetchDescriptor<PrayerTopic>())
            .filter { $0.list == nil }
            .map(record(for:))

        backup.readingPlans = ReadingPlansDocument(
            enrollments: plans.document.enrollments.filter { !$0.value.isStopped },
            customPlans: plans.document.customPlans.filter { !$0.value.isDeleted }
        )
        return backup
    }

    private static func record(for topic: PrayerTopic) -> AppBackup.PrayerTopicRecord {
        AppBackup.PrayerTopicRecord(
            identifier: topic.identifier,
            title: topic.title,
            notes: topic.notes,
            categoryRawValue: topic.categoryRawValue,
            verseReferences: topic.verseReferences,
            isPinned: topic.isPinned,
            isForNextSession: topic.isForNextSession,
            archivesWhenPrayed: topic.archivesWhenPrayed,
            isOnlyWhenTriggered: topic.isOnlyWhenTriggered,
            prayerWeekdays: topic.prayerWeekdays,
            prayerMonthlyOrdinal: topic.prayerMonthlyOrdinal,
            prayerMonthlyWeekday: topic.prayerMonthlyWeekday,
            eventDate: topic.eventDate,
            archivesAfterEventDate: topic.archivesAfterEventDate,
            answeredAt: topic.answeredAt,
            answerNote: topic.answerNote,
            archivedAt: topic.archivedAt,
            lastPrayedAt: topic.lastPrayedAt,
            prayedCount: topic.prayedCount,
            prayedDates: topic.prayedDates,
            skippedUntil: topic.skippedUntil,
            sortOrder: topic.sortOrder,
            createdAt: topic.createdAt,
            updatedAt: topic.updatedAt
        )
    }
}

// MARK: - Restoring

/// What a restore added, and what it left alone.
struct AppBackupRestoreResult: Equatable {
    var added = AppBackup.Counts()
    /// Items already here, which a restore never changes.
    var alreadyHere = 0
    /// Plans left out because the person is already following or keeping as many as allowed.
    var plansOverLimit = 0

    var message: String {
        var parts: [String] = []
        if added.total == 0 {
            parts.append("Everything in this backup is already here, so nothing was added.")
        } else {
            parts.append("Added \(added.summary).")
            if alreadyHere > 0 {
                parts.append("\(alreadyHere.formatted()) \(alreadyHere == 1 ? "item was" : "items were") already here and left as they are.")
            }
        }
        if plansOverLimit > 0 {
            parts.append("\(plansOverLimit.formatted()) reading \(plansOverLimit == 1 ? "plan wasn’t" : "plans weren’t") restored because you’re at the limit for plans. Stop or delete one, then restore again to add \(plansOverLimit == 1 ? "it" : "them").")
        }
        return parts.joined(separator: " ")
    }
}

/// Adds what a backup holds and this device doesn't. It never deletes or overwrites: an item
/// already here stays as it is, so restoring the same backup twice adds nothing the second time.
@MainActor
enum AppBackupRestorer {
    static func restore(
        _ backup: AppBackup,
        in context: ModelContext,
        plans: ReadingPlanStore? = nil
    ) throws -> AppBackupRestoreResult {
        let plans = plans ?? .shared
        var result = AppBackupRestoreResult()
        do {
            try restoreVerseNotes(backup.verseNotes, in: context, into: &result)
            try restoreUserNotes(backup.userNotes, in: context, into: &result)
            try restoreFavorites(backup.favorites, in: context, into: &result)
            try restoreBookmark(backup.bookmark, in: context, into: &result)
            try restoreCrossReferences(backup.savedCrossReferences, in: context, into: &result)
            try restorePrayerLists(backup.prayerLists, unlisted: backup.unlistedPrayerTopics, in: context, into: &result)
            try context.save()
        } catch {
            // Nothing is half restored: a retry starts from what's really saved.
            context.rollback()
            throw error
        }

        // Plans live outside SwiftData; they're restored once the library has saved.
        let planResult = plans.restore(backup.readingPlans)
        result.added.readingPlans = planResult.restored
        result.alreadyHere += planResult.alreadyHere
        result.plansOverLimit = planResult.overLimit

        if result.added.bookmarks > 0 {
            Bookmark.mirrorToWidget(in: context)
        }
        if result.added.prayerLists + result.added.prayerTopics > 0 {
            WidgetCenter.shared.reloadTimelines(ofKind: GuidedPrayerWidgetMirror.widgetKind)
        }
        return result
    }

    // MARK: Notes and highlights

    /// Verse notes match by verse. Writing from the backup fills a note here that has none; if
    /// the note here has different writing, the backup's is added beside it, as the deduplicator
    /// does, so no one's writing is lost. A highlight is added only where there's none.
    private static func restoreVerseNotes(
        _ records: [AppBackup.VerseNoteRecord],
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        var notesByVerse = Dictionary(grouping: try context.fetch(FetchDescriptor<VerseNote>())) {
            VerseKey(bookName: $0.bookName, chapterNumber: $0.chapterNumber, verseNumber: $0.verseNumber)
        }

        for record in records {
            let key = VerseKey(bookName: record.bookName, chapterNumber: record.chapterNumber, verseNumber: record.verseNumber)
            let existing = notesByVerse[key] ?? []
            let hasHighlight = !record.highlightColor.isEmpty
            var addedSomething = false

            if existing.isEmpty {
                let note = makeVerseNote(from: record)
                context.insert(note)
                notesByVerse[key, default: []].append(note)
                if record.hasWriting { result.added.notes += 1 }
                if hasHighlight { result.added.highlights += 1 }
                continue
            }

            var target: VerseNote
            if record.hasWriting {
                if let same = existing.first(where: { hasSameWriting($0, record) }) {
                    target = same
                } else if let blank = existing.first(where: { !$0.hasWriting }) {
                    blank.title = record.title
                    blank.content = record.content
                    blank.formattedContent = record.formattedContent
                    blank.categoryRawValue = record.categoryRawValue
                    blank.endVerseNumber = record.endVerseNumber
                    blank.isFavorite = blank.isFavorite || record.isFavorite
                    blank.updatedAt = Date()
                    target = blank
                    result.added.notes += 1
                    addedSomething = true
                } else {
                    // Different writing on the same verse: keep both.
                    let note = makeVerseNote(from: record)
                    note.highlightColor = ""
                    context.insert(note)
                    notesByVerse[key, default: []].append(note)
                    target = note
                    result.added.notes += 1
                    addedSomething = true
                }
            } else {
                target = existing[0]
            }

            if hasHighlight && !existing.contains(where: { !$0.highlightColor.isEmpty }) {
                target.highlightColor = record.highlightColor
                target.updatedAt = Date()
                result.added.highlights += 1
                addedSomething = true
            }
            if !addedSomething { result.alreadyHere += 1 }
        }
    }

    private static func makeVerseNote(from record: AppBackup.VerseNoteRecord) -> VerseNote {
        let note = VerseNote()
        note.title = record.title
        note.bookName = record.bookName
        note.chapterNumber = record.chapterNumber
        note.verseNumber = record.verseNumber
        note.endVerseNumber = record.endVerseNumber
        note.verseText = record.verseText
        note.translation = record.translation
        note.content = record.content
        note.formattedContent = record.formattedContent
        note.highlightColor = record.highlightColor
        note.categoryRawValue = record.categoryRawValue
        note.isFavorite = record.isFavorite
        note.createdAt = record.createdAt
        note.updatedAt = record.updatedAt
        return note
    }

    private static func hasSameWriting(_ note: VerseNote, _ record: AppBackup.VerseNoteRecord) -> Bool {
        note.title.trimmingCharacters(in: .whitespacesAndNewlines) == record.title.trimmingCharacters(in: .whitespacesAndNewlines)
            && note.content.trimmingCharacters(in: .whitespacesAndNewlines) == record.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Personal notes have no verse to match on, so the same title, writing, and creation
    /// date mean the same note.
    private static func restoreUserNotes(
        _ records: [AppBackup.UserNoteRecord],
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        var existing = try context.fetch(FetchDescriptor<UserNote>()).map { UserNoteKey($0.title, $0.content, $0.createdAt) }
        for record in records {
            let key = UserNoteKey(record.title, record.content, record.createdAt)
            guard !existing.contains(key) else {
                result.alreadyHere += 1
                continue
            }
            let note = UserNote()
            note.title = record.title
            note.content = record.content
            note.formattedContent = record.formattedContent
            note.categoryRawValue = record.categoryRawValue
            note.sourceBookName = record.sourceBookName
            note.sourceChapterNumber = record.sourceChapterNumber
            note.passageReference = record.passageReference
            note.sermonSpeaker = record.sermonSpeaker
            note.sermonLocation = record.sermonLocation
            note.sermonDate = record.sermonDate
            note.isFavorite = record.isFavorite
            note.createdAt = record.createdAt
            note.updatedAt = record.updatedAt
            context.insert(note)
            existing.append(key)
            result.added.notes += 1
        }
    }

    private struct UserNoteKey: Equatable {
        let title: String
        let content: String
        let createdAt: Date?

        init(_ title: String, _ content: String, _ createdAt: Date?) {
            self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            self.content = content.trimmingCharacters(in: .whitespacesAndNewlines)
            self.createdAt = createdAt
        }
    }

    // MARK: Favorites, bookmark, cross references

    private static func restoreFavorites(
        _ records: [AppBackup.SavedVerseRecord],
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        var existing = Set(try context.fetch(FetchDescriptor<Favorite>()).map {
            VerseKey(bookName: $0.bookName, chapterNumber: $0.chapterNumber, verseNumber: $0.verseNumber)
        })
        for record in records {
            let key = VerseKey(bookName: record.bookName, chapterNumber: record.chapterNumber, verseNumber: record.verseNumber)
            guard existing.insert(key).inserted else {
                result.alreadyHere += 1
                continue
            }
            let favorite = Favorite(
                bookName: record.bookName,
                chapterNumber: record.chapterNumber,
                verseNumber: record.verseNumber,
                verseText: record.verseText,
                createdAt: record.createdAt
            )
            favorite.translation = record.translation
            if let practicedAt = record.memoryPracticedAt {
                favorite.memory = FlashcardMemory(
                    level: record.memoryLevel ?? 0,
                    dueAt: record.memoryDueAt,
                    practicedAt: practicedAt,
                    startedAt: record.memoryStartedAt ?? practicedAt
                )
            }
            favorite.memorySkipped = record.memorySkipped ?? false
            context.insert(favorite)
            result.added.favorites += 1
        }
    }

    /// There's only ever one bookmark. One set here is the reader's latest place, so it stays.
    private static func restoreBookmark(
        _ record: AppBackup.SavedVerseRecord?,
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        guard let record else { return }
        guard try context.fetchCount(FetchDescriptor<Bookmark>()) == 0 else {
            result.alreadyHere += 1
            return
        }
        let bookmark = Bookmark()
        bookmark.bookName = record.bookName
        bookmark.chapterNumber = record.chapterNumber
        bookmark.verseNumber = record.verseNumber
        bookmark.verseText = record.verseText
        bookmark.translation = record.translation
        bookmark.createdAt = record.createdAt
        context.insert(bookmark)
        result.added.bookmarks += 1
    }

    private static func restoreCrossReferences(
        _ records: [AppBackup.CrossReferenceRecord],
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        var existing = Set(try context.fetch(FetchDescriptor<SavedCrossReference>()).map(\.entryID))
        for record in records {
            guard existing.insert(record.entryID).inserted else {
                result.alreadyHere += 1
                continue
            }
            context.insert(SavedCrossReference(entryID: record.entryID, savedAt: record.savedAt ?? Date()))
            result.added.crossReferences += 1
        }
    }

    // MARK: Prayer list

    /// Lists and topics match by the identifier they keep across devices.
    private static func restorePrayerLists(
        _ lists: [AppBackup.PrayerListRecord],
        unlisted: [AppBackup.PrayerTopicRecord],
        in context: ModelContext,
        into result: inout AppBackupRestoreResult
    ) throws {
        var listsByID = Dictionary(
            try context.fetch(FetchDescriptor<PrayerList>()).map { ($0.identifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        var topicIDs = Set(try context.fetch(FetchDescriptor<PrayerTopic>()).map(\.identifier))

        func restoreTopic(_ record: AppBackup.PrayerTopicRecord, in list: PrayerList?) {
            guard topicIDs.insert(record.identifier).inserted else {
                result.alreadyHere += 1
                return
            }
            let topic = PrayerTopic(title: record.title, notes: record.notes)
            topic.identifier = record.identifier
            topic.categoryRawValue = record.categoryRawValue
            topic.verseReferences = record.verseReferences
            topic.isPinned = record.isPinned
            topic.isForNextSession = record.isForNextSession
            topic.archivesWhenPrayed = record.archivesWhenPrayed
            topic.isOnlyWhenTriggered = record.isOnlyWhenTriggered
            topic.prayerWeekdays = record.prayerWeekdays
            topic.prayerMonthlyOrdinal = record.prayerMonthlyOrdinal
            topic.prayerMonthlyWeekday = record.prayerMonthlyWeekday
            topic.eventDate = record.eventDate
            topic.archivesAfterEventDate = record.archivesAfterEventDate
            topic.answeredAt = record.answeredAt
            topic.answerNote = record.answerNote
            topic.archivedAt = record.archivedAt
            topic.lastPrayedAt = record.lastPrayedAt
            topic.prayedCount = record.prayedCount
            topic.prayedDates = record.prayedDates
            topic.skippedUntil = record.skippedUntil
            topic.sortOrder = record.sortOrder
            topic.createdAt = record.createdAt
            topic.updatedAt = record.updatedAt
            context.insert(topic)
            topic.list = list
            result.added.prayerTopics += 1
        }

        for record in lists {
            let list: PrayerList
            if let existing = listsByID[record.identifier] {
                list = existing
                result.alreadyHere += 1
            } else {
                list = PrayerList(name: record.name, sortOrder: record.sortOrder)
                list.identifier = record.identifier
                list.createdAt = record.createdAt
                list.suggestionRawValue = record.suggestionRawValue
                context.insert(list)
                listsByID[record.identifier] = list
                result.added.prayerLists += 1
            }
            for topic in record.topics {
                restoreTopic(topic, in: list)
            }
        }
        for topic in unlisted {
            restoreTopic(topic, in: nil)
        }
    }

    private struct VerseKey: Hashable {
        let bookName: String
        let chapterNumber: Int
        let verseNumber: Int
    }
}

// MARK: - Shared rules

extension VerseNote {
    /// Whether a note has writing of its own, beyond the highlight and the verse reference.
    /// Matches the rule the verse menu uses when a highlight is removed.
    nonisolated static func hasWriting(title: String, content: String, reference: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return !title.isEmpty || (!content.isEmpty && content != reference)
    }

    var hasWriting: Bool {
        Self.hasWriting(title: title, content: content, reference: reference)
    }
}
