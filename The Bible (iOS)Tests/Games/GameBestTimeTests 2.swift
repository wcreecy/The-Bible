import Foundation
import Testing
@testable import Bible

@MainActor
struct GameBestTimeTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suiteName = "GameBestTimeTests-\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suiteName)), suiteName)
    }

    @Test func syncedBestTimesKeepTheFastest() {
        #expect(GameBestTime.merged(90, 120) == 90)
        #expect(GameBestTime.merged(120, 90) == 90)
        // A device without a time doesn't erase another device's.
        #expect(GameBestTime.merged(0, 75) == 75)
        #expect(GameBestTime.merged(75, 0) == 75)
        #expect(GameBestTime.merged(0, 0) == 0)
    }

    @Test func onlyAFasterSolvedPuzzleSetsTheBest() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let key = GameBestTime.wordSearchKey(difficulty: .hard)

        #expect(GameBestTime.record(seconds: 80, solved: false, forKey: key, in: defaults).isNewBest == false)
        #expect(GameBestTime.seconds(forKey: key, in: defaults) == nil)

        #expect(GameBestTime.record(seconds: 80, solved: true, forKey: key, in: defaults).isNewBest)
        #expect(GameBestTime.record(seconds: 95, solved: true, forKey: key, in: defaults).isNewBest == false)
        #expect(GameBestTime.record(seconds: 60, solved: true, forKey: key, in: defaults).isNewBest)
        #expect(GameBestTime.seconds(forKey: key, in: defaults) == 60)
    }

    @Test func statsShowTheHardestSettingWithATime() throws {
        let (defaults, suiteName) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        #expect(GameBestTime.headline(forDisplayName: "Word Search", in: defaults) == nil)
        defaults.set(40, forKey: GameBestTime.wordSearchKey(difficulty: .easy))
        defaults.set(150, forKey: GameBestTime.wordSearchKey(difficulty: .hard))
        let wordSearch = try #require(GameBestTime.headline(forDisplayName: "Word Search", in: defaults))
        #expect(wordSearch.seconds == 150)
        #expect(wordSearch.setting == "Hard")

        // Crossword's large board counts for its difficulty; the faster board wins.
        defaults.set(300, forKey: GameBestTime.crosswordKey(difficulty: "normal", largeBoard: false))
        defaults.set(280, forKey: GameBestTime.crosswordKey(difficulty: "normal", largeBoard: true))
        #expect(GameBestTime.headline(forDisplayName: "Crossword", in: defaults)?.seconds == 280)

        #expect(GameBestTime.headline(forDisplayName: "Quiz", in: defaults) == nil)
    }
}
