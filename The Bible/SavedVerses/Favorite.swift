import Foundation
import SwiftData

@Model
final class Favorite {
    var bookName: String = ""
    var chapterNumber: Int = 0
    var verseNumber: Int = 0
    var verseText: String = ""
    /// Raw value of the `BibleTranslation` `verseText` is in. Records saved before there
    /// were translations are KJV.
    var translation: String = "kjv"
    // Non-optional with a default so it can be used in SwiftData sort descriptors
    var createdAt: Date = Date()

    // Flashcard practice (`FlashcardScheduler`). Defaulted or optional so CloudKit can add them
    // to records saved before flashcards remembered anything.
    /// How well the verse is known, from 0 to `FlashcardScheduler.maxLevel`.
    var memoryLevel: Int = 0
    /// When the verse is next due for review; nil until it's first practiced.
    var memoryDueAt: Date?
    /// When the verse was last graded; nil until it's first practiced.
    var memoryPracticedAt: Date?
    /// When the verse was first practiced, so new verses can be limited per day.
    var memoryStartedAt: Date?
    /// Left out of flashcards, by choice in Saved Verses.
    var memorySkipped: Bool = false

    init() {
        translation = BibleRepository.shared.activeTranslation.rawValue
    }

    // Convenience initializer
    init(bookName: String, chapterNumber: Int, verseNumber: Int, verseText: String, createdAt: Date = Date()) {
        self.bookName = bookName
        self.chapterNumber = chapterNumber
        self.verseNumber = verseNumber
        self.verseText = verseText
        self.createdAt = createdAt
        self.translation = BibleRepository.shared.activeTranslation.rawValue
    }
}
