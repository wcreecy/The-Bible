import Foundation
import SQLite3

/// Editorial relationship notes for retained Chapter Insights cross references. Editors write
/// them in `Scripts/cross_reference_notes.json` as each book is reviewed; the insights build
/// loads them into BibleInsights.sqlite (`chapter_cross_reference_notes`).
enum ChapterCrossReferenceEditorialCatalog: BundledSQLiteReading {
    struct Entry: Sendable {
        let bookName: String
        let chapterNumber: Int
        let sourceVerse: Int
        let targetBookName: String
        let targetChapterNumber: Int
        let targetVerse: Int
        let relationshipDescription: String
    }

    nonisolated static let entries: [Entry] = loadEntries()

    /// One verse pair in either direction, for the lookup below.
    private nonisolated struct PairKey: Hashable, Sendable {
        let bookName: String
        let chapterNumber: Int
        let sourceVerse: Int
        let targetBookName: String
        let targetChapterNumber: Int
        let targetVerse: Int
    }

    /// Descriptions by verse pair. Scripture Connections rows look these up while drawing,
    /// so a scan of every entry for each row would be too slow. The first entry for a pair wins.
    private nonisolated static let descriptions: [PairKey: String] = Dictionary(
        entries.map {
            (
                PairKey(
                    bookName: $0.bookName,
                    chapterNumber: $0.chapterNumber,
                    sourceVerse: $0.sourceVerse,
                    targetBookName: $0.targetBookName,
                    targetChapterNumber: $0.targetChapterNumber,
                    targetVerse: $0.targetVerse
                ),
                $0.relationshipDescription
            )
        },
        uniquingKeysWith: { first, _ in first }
    )

    /// Loads the catalog now. Call off the main thread before a screen needs it, so the
    /// first lookup doesn't decode the file while drawing.
    nonisolated static func prepare() {
        _ = descriptions
    }

    nonisolated static func relationshipDescription(
        bookName: String,
        chapterNumber: Int,
        sourceVerse: Int,
        targetBookName: String,
        targetChapterNumber: Int,
        targetVerse: Int
    ) -> String? {
        // An entry for the pair as written, then for the same pair read the other way.
        descriptions[PairKey(
            bookName: bookName,
            chapterNumber: chapterNumber,
            sourceVerse: sourceVerse,
            targetBookName: targetBookName,
            targetChapterNumber: targetChapterNumber,
            targetVerse: targetVerse
        )] ?? descriptions[PairKey(
            bookName: targetBookName,
            chapterNumber: targetChapterNumber,
            sourceVerse: targetVerse,
            targetBookName: bookName,
            targetChapterNumber: chapterNumber,
            targetVerse: sourceVerse
        )]
    }

    // MARK: - Loading

    /// Every note, in the order the editors wrote them; the first note for a pair wins.
    private nonisolated static func loadEntries() -> [Entry] {
        let database = BundledSQLiteDatabase(resourceName: "BibleInsights")
        return database.withConnection { connection in
            let query = """
            SELECT book_name, chapter_number, source_verse,
                   target_book_name, target_chapter_number, target_verse, relationship_description
            FROM chapter_cross_reference_notes
            ORDER BY id;
            """
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(connection, query, -1, &statement, nil) == SQLITE_OK,
                  let statement else { return nil }
            defer { sqlite3_finalize(statement) }

            var entries: [Entry] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                entries.append(Entry(
                    bookName: columnText(statement, at: 0),
                    chapterNumber: Int(sqlite3_column_int(statement, 1)),
                    sourceVerse: Int(sqlite3_column_int(statement, 2)),
                    targetBookName: columnText(statement, at: 3),
                    targetChapterNumber: Int(sqlite3_column_int(statement, 4)),
                    targetVerse: Int(sqlite3_column_int(statement, 5)),
                    relationshipDescription: columnText(statement, at: 6)
                ))
            }
            return entries
        } ?? []
    }
}
