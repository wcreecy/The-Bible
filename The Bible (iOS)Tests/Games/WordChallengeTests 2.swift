import Foundation
import Testing
@testable import Bible

@MainActor
struct WordChallengeTests {
    // MARK: - The code

    @Test
    func everyWordAndResultReadsBackFromItsCode() throws {
        let words = Array(WordleGameViewModel.filteredAnswerWords.prefix(200)) + ["AAAAA", "ZZZZZ"]
        for word in words {
            for guesses in [nil, 1, 3, 6] as [Int?] {
                for hardMode in [false, true] {
                    let challenge = try #require(WordChallenge(word: word, hardMode: hardMode, senderGuesses: guesses))
                    let decoded = WordChallenge(code: challenge.code)
                    #expect(decoded == challenge)
                }
            }
        }
    }

    @Test
    func theCodeDoesNotSpellTheWord() throws {
        let challenge = try #require(WordChallenge(word: "GRACE", hardMode: false, senderGuesses: 4))
        #expect(challenge.code.count == 7)
        #expect(!challenge.code.contains("GRACE"))
        #expect(!challenge.url.absoluteString.uppercased().contains("GRACE"))
        #expect(!challenge.invitationText.uppercased().contains("GRACE"))
    }

    @Test
    func similarWordsGetUnrelatedCodes() throws {
        let grace = try #require(WordChallenge(word: "GRACE", hardMode: false, senderGuesses: 4))
        let grape = try #require(WordChallenge(word: "GRAPE", hardMode: false, senderGuesses: 4))
        #expect(grace.code.prefix(4) != grape.code.prefix(4))
    }

    @Test
    func codesReadTheSameInAnyCaseAndWithLookAlikeLetters() throws {
        let challenge = try #require(WordChallenge(word: "MERCY", hardMode: true, senderGuesses: nil))
        let code = challenge.code
        #expect(WordChallenge(code: code.lowercased()) == challenge)
        #expect(WordChallenge(code: code.replacingOccurrences(of: "0", with: "O")) == challenge)
        #expect(WordChallenge(code: code.replacingOccurrences(of: "1", with: "I")) == challenge)
    }

    @Test
    func malformedCodesAreRejected() {
        #expect(WordChallenge(code: "") == nil)
        #expect(WordChallenge(code: "ABC") == nil)
        #expect(WordChallenge(code: "ABCDEFGH") == nil)
        #expect(WordChallenge(code: "U#U#U#U") == nil)
        #expect(WordChallenge(word: "GRAC", hardMode: false, senderGuesses: nil) == nil)
        #expect(WordChallenge(word: "GRACE", hardMode: false, senderGuesses: 7) == nil)
    }

    @Test
    func mostMistypedCodesAreCaught() throws {
        // The 5-bit check catches about 31 of every 32 single-character mistakes.
        var caught = 0
        var total = 0
        for word in WordleGameViewModel.filteredAnswerWords.prefix(100) {
            let code = Array(try #require(WordChallenge(word: word, hardMode: false, senderGuesses: 3)).code)
            for position in code.indices {
                var typo = code
                typo[position] = typo[position] == "Z" ? "Y" : "Z"
                total += 1
                if WordChallenge(code: String(typo)) == nil { caught += 1 }
            }
        }
        #expect(Double(caught) / Double(total) > 0.9)
    }

    // MARK: - The link

    @Test
    func theLinkOpensAsAWordChallenge() throws {
        let challenge = try #require(WordChallenge(word: "FAITH", hardMode: false, senderGuesses: 2))
        #expect(challenge.url.scheme == "thebible")
        #expect(AppDeepLink(url: challenge.url) == .wordChallenge(challenge))
        #expect(AppDeepLink(url: try #require(URL(string: "thebible://word?c=XXXXXXX"))) == nil)
    }

    // MARK: - The round

    private let watchedKeys = [
        AppStorageKey.wordlePracticeProgress,
        "wordlePersistentStreak_practice",
        "wordlePersistentBestStreak_practice",
        "wordleAllTimeCorrect_free",
        "wordleAllTimeAnswered_free",
        "wordleWinsGuessSum_free"
    ] + (1...6).map { "wordleWinsOnGuess\($0)_free" }

    private func snapshot() -> [String: String] {
        Dictionary(uniqueKeysWithValues: watchedKeys.map { key in
            (key, String(describing: UserDefaults.standard.object(forKey: key)))
        })
    }

    @Test
    func aChallengePlaysTheSentWordWithItsDifficulty() throws {
        let challenge = try #require(WordChallenge(word: "GRACE", hardMode: true, senderGuesses: 3))
        let game = WordleGameViewModel(challenge: challenge, missedQuestions: MissedGameQuestionStore(entries: []))
        game.hardModeEnabled = false
        game.startNewRound(practice: true)
        #expect(game.target == "GRACE")
        #expect(game.roundHardMode)
        #expect(!game.isDailyRound)
        #expect(game.challengeToSend == nil)
    }

    @Test
    func aChallengeLeavesStatsStreaksAndTheSavedRoundAlone() throws {
        let before = snapshot()
        let store = MissedGameQuestionStore(entries: [])
        let challenge = try #require(WordChallenge(word: "GRACE", hardMode: false, senderGuesses: nil))

        let won = WordleGameViewModel(challenge: challenge, missedQuestions: store)
        won.startNewRound(practice: true)
        "GRACE".forEach(won.tapLetter)
        won.submitGuess()
        #expect(won.roundOver && won.didWin)

        let lost = WordleGameViewModel(challenge: challenge, missedQuestions: store)
        lost.startNewRound(practice: true)
        lost.endRound(win: false)

        #expect(snapshot() == before)
        #expect(!store.containsMiss(game: .word, questionID: "GRACE"))
        #expect(won.score == 0 && won.answered == 0)
    }

    @Test
    func onlyAFinishedPracticeWordCanBeSent() {
        let game = WordleGameViewModel(missedQuestions: MissedGameQuestionStore(entries: []))
        game.started = true
        game.target = "GRACE"
        #expect(game.challengeToSend == nil)

        game.roundOver = true
        game.didWin = true
        game.rowIndex = 4
        #expect(game.challengeToSend?.word == "GRACE")
        #expect(game.challengeToSend?.senderGuesses == 4)

        // The Daily can't be sent.
        game.roundDayKey = "2026-11-26"
        #expect(game.challengeToSend == nil)
    }
}
