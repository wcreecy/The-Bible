import Foundation
import Testing
@testable import Bible

@MainActor
struct GameDifficultyTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "GameDifficultyTests-\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    @Test func everyGameMapsItsLevelsToTheLobbyAndStatsTheSameWay() {
        for level in GameDifficulty.allCases {
            #expect(GameDifficulty(experienceLevel: level.experienceLevel) == level)
            #expect(QuizDifficulty(level: level).level == level)
            #expect(BibleTriviaDifficulty(level: level).level == level)
            #expect(HangmanDifficulty(level: level).level == level)
            #expect(BeatTheClockDifficulty(level: level).level == level)
            #expect(WhoAmIGameViewModel.Difficulty(level: level).level == level)
            #expect(CrosswordGameViewModel.Difficulty(level: level).level == level)
            #expect(ScrambleGameViewModel.Difficulty(level: level).level == level)
        }
        #expect(QuizDifficulty.hard.title == GameDifficulty.hard.title)
        #expect(HangmanDifficulty.normal.statsDifficulty == .normal)
    }

    @Test func optionsBeyondHardPlayAsHard() {
        #expect(BookOrderDifficulty.fullBible.level == .hard)
        #expect(BookOrderDifficulty.fullBible.statsDifficulty == .none)
        #expect(BookOrderDifficulty(experienceLevel: .challenge) == .hard)
        #expect(WordSearchEngine.Difficulty.medium.level == .normal)
        #expect(WordSearchEngine.Difficulty.expert.level == .hard)
        #expect(WordSearchEngine.Difficulty(experienceLevel: .challenge) == .hard)
    }

    @Test func savedValuesFromEarlierVersionsStillLoad() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Hangman saved capitalized names, and Normal was once "Medium".
        defaults.set("Medium", forKey: "hangman")
        #expect(HangmanDifficulty.stored(forKey: "hangman", default: .easy, in: defaults) == .normal)
        defaults.set("Hard", forKey: "hangman")
        #expect(HangmanDifficulty.stored(forKey: "hangman", default: .easy, in: defaults) == .hard)

        defaults.set("medium", forKey: "quiz")
        #expect(QuizDifficulty.stored(forKey: "quiz", default: .easy, in: defaults) == .normal)

        // Book Order's Full Bible is saved as "all".
        defaults.set("all", forKey: "bookOrder")
        #expect(BookOrderDifficulty.stored(forKey: "bookOrder", default: .easy, in: defaults) == .fullBible)

        // Nothing saved, or something unreadable, falls back to the game's default.
        #expect(QuizDifficulty.stored(forKey: "missing", default: .normal, in: defaults) == .normal)
        defaults.set("impossible", forKey: "quiz")
        #expect(QuizDifficulty.stored(forKey: "quiz", default: .normal, in: defaults) == .normal)
    }

    @Test func savingWritesTheGamesOwnStoredName() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        HangmanDifficulty.normal.save(forKey: "hangman", in: defaults)
        #expect(defaults.string(forKey: "hangman") == "Normal")
        BookOrderDifficulty.fullBible.save(forKey: "bookOrder", in: defaults)
        #expect(defaults.string(forKey: "bookOrder") == "all")
    }
}
