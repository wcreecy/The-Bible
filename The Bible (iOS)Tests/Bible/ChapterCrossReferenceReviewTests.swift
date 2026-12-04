import Foundation
import SQLite3
import Testing
@testable import Bible

/// The cross references removed after review live in `cross_reference_exclusions.json` (copied
/// into this test bundle only), and the insights build deletes them from BibleInsights.sqlite.
/// These check the list and that none of its pairs reached the bundled database.
struct ChapterCrossReferenceReviewTests {
    private struct Exclusion: Decodable {
        let bookName: String
        let chapterNumber: Int
        let sourceVerse: Int
        let relatedReference: String
        let reason: String
    }

    /// Update this when entries are intentionally added or removed.
    private static let expectedEntryCount = 1258

    private static func exclusions() throws -> [Exclusion] {
        let url = try #require(
            Bundle(for: ChapterCrossReferenceReviewToken.self)
                .url(forResource: "cross_reference_exclusions", withExtension: "json"),
            "cross_reference_exclusions.json should be in the test bundle."
        )
        return try JSONDecoder().decode([Exclusion].self, from: Data(contentsOf: url))
    }

    @Test
    func theListHasEveryEntryOnceWithAReason() throws {
        let exclusions = try Self.exclusions()
        #expect(exclusions.count == Self.expectedEntryCount)
        let keys = exclusions.map { "\($0.bookName)|\($0.chapterNumber)|\($0.sourceVerse)|\($0.relatedReference)" }
        #expect(Set(keys).count == keys.count)
        #expect(exclusions.allSatisfy { !$0.reason.trimmingCharacters(in: .whitespaces).isEmpty })
    }

    @Test
    func noExcludedPairIsInTheBundledDatabase() throws {
        let url = try #require(Bundle.main.url(forResource: "BibleInsights", withExtension: "sqlite"))
        var database: OpaquePointer?
        guard sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let database else {
            Issue.record("BibleInsights.sqlite couldn't be opened")
            return
        }
        defer { sqlite3_close(database) }

        let query = """
        SELECT COUNT(*) FROM chapter_related_verses
        WHERE book_name = ? AND chapter_number = ? AND source_verse = ? AND related_reference = ?;
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK, let statement else {
            Issue.record("The query couldn't be prepared")
            return
        }
        defer { sqlite3_finalize(statement) }

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        var present: [String] = []
        for exclusion in try Self.exclusions() {
            sqlite3_reset(statement)
            sqlite3_bind_text(statement, 1, exclusion.bookName, -1, transient)
            sqlite3_bind_int(statement, 2, Int32(exclusion.chapterNumber))
            sqlite3_bind_int(statement, 3, Int32(exclusion.sourceVerse))
            sqlite3_bind_text(statement, 4, exclusion.relatedReference, -1, transient)
            if sqlite3_step(statement) == SQLITE_ROW, sqlite3_column_int(statement, 0) > 0 {
                present.append("\(exclusion.bookName) \(exclusion.chapterNumber):\(exclusion.sourceVerse) → \(exclusion.relatedReference)")
            }
        }
        #expect(present.isEmpty, "Excluded pairs still in the database: \(present)")
    }
}

/// Locates this test bundle.
private final class ChapterCrossReferenceReviewToken {}
