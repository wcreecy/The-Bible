import Foundation

enum TodayPrayerTask: String, Codable {
    case addToList
    case guidedSession
}

enum TodayChallengeKind: String, Codable {
    case readChapter
    case studyChapter
    case playGame
    case prayerTimer
    case reflection
    case favoriteVerse
    case highlightVerse
}

struct TodayChallenge: Identifiable, Codable, Equatable {
    let id: UUID
    var kind: TodayChallengeKind
    var title: String
    let detail: String
    let bookName: String?
    let chapterNumber: Int?
    let gameName: String?
    let minimumMinutes: Int?
    var isCompleted: Bool
    /// Set for a reading-plan task: the plan and day it completes with. Older versions ignore
    /// these and treat the task as an ordinary chapter.
    var planID: String? = nil
    var planDay: Int? = nil

    /// Set for the "review your due verses" task, which opens Flashcards. It's a `.reflection`
    /// underneath, as a new kind would stop older versions reading the synced tasks; they
    /// show it as a task to check off by hand.
    var flashcardReview: Bool? = nil
    /// Kept under `.reflection` so older app versions can still decode synced steps.
    var prayerTask: TodayPrayerTask? = nil

    /// The monthly "start a reading plan" suggestion: a plan without a day.
    var isStartReadingPlan: Bool { planID != nil && planDay == nil }

    var isFlashcardReview: Bool { flashcardReview == true }
    var isAddPrayerTopic: Bool { prayerTask == .addToList }
    var isGuidedPrayer: Bool { prayerTask == .guidedSession }
}
