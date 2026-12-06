import OSLog
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

nonisolated private let wordLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "The Bible",
    category: "WordGame"
)

/// The state and rules of a WORD game: the board, guesses, streaks, and the Daily and
/// Practice words. `WordleView` lays it out and handles the keyboard.
@MainActor
@Observable
final class WordleGameViewModel {
    typealias Mode = WordleView.Mode
    typealias KeyState = WordleKeyState

    /// Saved under the keys the game has always used, so existing choices carry over.
    var mode: Mode = Mode(rawValue: UserDefaults.standard.string(forKey: AppStorageKey.wordleMode) ?? "") ?? .practice {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: AppStorageKey.wordleMode) }
    }

    // MARK: - Review round

    /// Words missed earlier, in Daily or Practice, for a review round; empty for a normal
    /// game. A review plays them one after another, and a solved word is cleared from the
    /// missed list.
    let reviewWords: [String]
    /// The review's words not played yet.
    private(set) var reviewQueue: [String] = []
    /// Review words solved so far.
    private(set) var reviewSolvedCount = 0

    var isReviewRound: Bool { !reviewWords.isEmpty }
    var hasNextReviewWord: Bool { !reviewQueue.isEmpty }
    /// The review word on the board, counting from 1.
    var reviewWordNumber: Int { reviewWords.count - reviewQueue.count }

    /// Where missed words are recorded; tests pass a store that never touches disk or iCloud.
    private let missedQuestions: MissedGameQuestionStore

    // MARK: - Challenge round

    /// A word a friend sent to solve. A challenge plays only that word and, like a review,
    /// leaves streaks, stats, saved rounds and the missed-word list alone.
    let challenge: WordChallenge?

    var isChallengeRound: Bool { challenge != nil }

    /// `missedQuestions` defaults to the shared store. It's resolved here rather than as a
    /// default argument, which would be evaluated outside the main actor.
    init(
        reviewWords: [String] = [],
        challenge: WordChallenge? = nil,
        missedQuestions: MissedGameQuestionStore? = nil
    ) {
        self.reviewWords = reviewWords.map { $0.uppercased() }.filter { $0.count == 5 }
        self.challenge = challenge
        self.missedQuestions = missedQuestions ?? .shared
        reviewQueue = self.reviewWords
    }

    /// A challenge for a friend from the round just finished. Practice and review words can
    /// be sent; the Daily can't, since everyone gets it anyway, and nor can a challenge.
    var challengeToSend: WordChallenge? {
        guard roundOver, !isDailyRound, !isChallengeRound, !target.isEmpty else { return nil }
        return WordChallenge(word: target, hardMode: roundHardMode, senderGuesses: didWin ? rowIndex : nil)
    }

    var hardModeEnabled: Bool = UserDefaults.standard.bool(forKey: AppStorageKey.wordleHardModeEnabled) {
        didSet { UserDefaults.standard.set(hardModeEnabled, forKey: AppStorageKey.wordleHardModeEnabled) }
    }

    /// The Practice verse hint was used this round, so a win doesn't count toward the streak.
    var verseHintUsed = false

    /// Whether the round on the board is today's Daily, as opposed to Practice. The round
    /// decides, not the Mode setting, so results always go to the right streak.
    var isDailyRound: Bool { roundDayKey != nil }

    // MARK: - State
    var started: Bool = false

    var isAnswerBankPrepared: Bool = false

    var target: String = ""

    var guesses: [String] = Array(repeating: "", count: 6)

    var evaluations: [[KeyState]] = Array(repeating: Array(repeating: .unknown, count: 5), count: 6)

    var rowIndex: Int = 0

    /// Known copies of each found letter, so a key can show a repeated letter that's placed
    /// once and still missing elsewhere.
    var letterCopies: [Character: WordleLetterCopies] {
        WordleRules.letterCopies(guesses: guesses, evaluations: evaluations, playedRows: rowIndex)
    }

    var currentInput: String = ""

    var didWin: Bool = false

    var roundOver: Bool = false

    var message: String? = nil

    var keyboardStates: [Character: KeyState] = [:]

    nonisolated static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    // Pinned letters stay fixed in the active row until their tile is tapped again.
    var pinned: [[Character?]] = Array(repeating: Array(repeating: nil, count: 5), count: 6)

    // Session stats (for the scoreboard’s Current section)
    var score: Int = 0

    var answered: Int = 0

    var currentStreak: Int = 0

    var currentBestStreak: Int = 0

    var practiceStreak: Int = 0

    var practiceBestStreak: Int = 0

    // Difficulty captured when a round starts, so a round keeps its rules even if the setting changes.
    var roundHardMode: Bool = false

    // Daily
    /// Daily results are stored by day and read back by `GameStats`, so both use its day key.
    var todayKey: String { GameStats.localDayKey(for: Date()) }

    /// The local calendar day for the active Daily round. It stays fixed if the round crosses midnight.
    var roundDayKey: String?

    // timing for each round
    /// Solve time. It only runs while the app is in front, so time away doesn't count.
    var roundClock = GameActiveClock()

    // store elapsed seconds for the last round to show in the bottom chip
    var lastRoundElapsedSeconds: Int? = nil

    // End-of-round result
    /// True when the round just finished raised the best streak for its mode.
    var isNewBestStreak: Bool = false

    /// All-time wins by guess count for the round's mode (Daily or Practice), read when the
    /// round starts and again when it ends.
    var guessDistribution: [Int] = []
    /// The average guess count over those wins, or 0 before the first win.
    var averageGuessesOnWins: Double = 0

    // MARK: - Persistent WORD streak (overall, survives app relaunch)
    let persistentStreak = PersistentGameStreak(game: "wordle")

    /// The Practice streak: solved Practice words in a row, kept until a Practice word is missed.
    let practicePersistentStreak = PersistentGameStreak(game: "wordle", variant: "practice")

    let practiceWordBagKey = AppStorageKey.wordlePracticeWordBag

    let lastPracticeWordKey = AppStorageKey.wordleLastPracticeWord

    let dailyProgressKey = AppStorageKey.wordleDailyProgress

    let practiceProgressKey = AppStorageKey.wordlePracticeProgress


    // MARK: - Answer verse
    struct VerseRefInfo: Sendable {
        let bookName: String
        let chapter: Int
        let verse: Int
        let text: String
        var display: String { "\(bookName) \(chapter):\(verse)" }
    }

    // The answer pool and a verse reference for each word.
    struct AnswerBank: Sendable {
        let words: [String]
        let verseIndex: [String: VerseRefInfo]
    }

    /// One entry in the bundled curated list; `verse_source` is editorial metadata and is ignored.
    struct CuratedWord: Decodable, Sendable {
        let word: String
        let reference: String
        let verse: String
    }

    /// Hand-curated answers, each with a verse that contains the word. Nil when the file
    /// is missing or yields no usable entries.
    nonisolated static let curatedAnswerBank: AnswerBank? = {
        guard let url = Bundle.main.url(forResource: "WORDCuratedWordList", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = PersistedDecoding.decode([CuratedWord].self, from: data, name: "WORDCuratedWordList.json") else {
            wordLogger.error("WORDCuratedWordList.json could not be loaded or decoded.")
            return nil
        }

        var index: [String: VerseRefInfo] = [:]
        for entry in entries {
            let word = entry.word.uppercased()
            guard word.count == 5, word.allSatisfy({ alphabet.contains($0) }),
                  let ref = parseReference(entry.reference, text: entry.verse) else {
                wordLogger.notice("Skipping curated entry \(entry.word, privacy: .public) (\(entry.reference, privacy: .public))")
                continue
            }
            index[word] = ref
        }
        guard !index.isEmpty else { return nil }
        return AnswerBank(words: index.keys.sorted(), verseIndex: index)
    }()

    /// Parses "Book C:V" (e.g. "1 Timothy 2:9", "Song of Solomon 8:7").
    nonisolated static func parseReference(_ reference: String, text: String) -> VerseRefInfo? {
        guard let space = reference.lastIndex(of: " ") else { return nil }
        let bookName = String(reference[..<space])
        let parts = reference[reference.index(after: space)...].split(separator: ":")
        guard !bookName.isEmpty, parts.count == 2,
              let chapter = Int(parts[0]), let verse = Int(parts[1]) else { return nil }
        return VerseRefInfo(bookName: bookName, chapter: chapter, verse: verse, text: text)
    }

    /// Used only if the curated list is missing or unreadable. These words have no verse,
    /// so the end-of-round Reference button stays disabled.
    static let fallbackAnswerBank = AnswerBank(
        words: ["JESUS", "GRACE", "FAITH", "ANGEL", "CROSS", "MOSES", "DAVID", "PEACE", "MERCY", "GLORY"],
        verseIndex: [:]
    )

    static var answerBank: AnswerBank { curatedAnswerBank ?? fallbackAnswerBank }

    static var filteredAnswerWords: [String] { answerBank.words }

    static var verseIndex: [String: VerseRefInfo] { answerBank.verseIndex }

    /// Every curated answer is accepted as a guess, so names like MOSES aren't rejected
    /// by the spell checker.
    static let curatedWordSet = Set(answerBank.words)

    /// Loads and indexes the bundled answer list before gameplay begins, off the main actor.
    static func prewarmAnswerBank() async {
        _ = await Task.detached(priority: .userInitiated) {
            curatedAnswerBank
        }.value
    }

    // State for showing reference button and navigating
    var roundRef: VerseRefInfo? = nil

    // Compose the current row’s 5 letters by merging pinned letters at fixed indices
    // with the typed letters (currentInput) in the remaining slots, left-to-right.
    func composedCurrentRow() -> [Character?] {
        var result: [Character?] = Array(repeating: nil, count: 5)
        guard pinned.indices.contains(rowIndex) else { return result }

        let pins = pinned[rowIndex]
        for c in result.indices where pins.indices.contains(c) {
            result[c] = pins[c]
        }
        var typed = Array(currentInput)
        for c in 0..<5 {
            if result[c] == nil, !typed.isEmpty {
                result[c] = typed.removeFirst()
            }
        }
        return result
    }

    func isCurrentRowFull() -> Bool {
        guard !roundOver else { return false }
        let row = composedCurrentRow()
        return row.allSatisfy { $0 != nil }
    }

    // Find the next empty, unlocked column for normal left-to-right typing.
    func nextAvailableColumn() -> Int? {
        guard pinned.indices.contains(rowIndex) else { return nil }

        let row = composedCurrentRow()
        for c in row.indices where pinned[rowIndex].indices.contains(c) {
            if pinned[rowIndex][c] == nil && row[c] == nil {
                return c
            }
        }
        return nil
    }

    // Remove the last non-pinned typed letter; locked letters stay in place.
    func removeLastNonPinnedTypedLetter() {
        _ = currentInput.popLast()
    }

    func tapLetter(_ ch: Character) {
        guard !roundOver else { return }
        // A–Z only: an accented letter from a hardware keyboard or Scribble can't spell an answer.
        // Uppercased as a string first, since some letters become two ("ß" is "SS").
        let upper = String(ch).uppercased()
        guard upper.count == 1, let up = upper.first, Self.alphabet.contains(up) else { return }

        if nextAvailableColumn() != nil {
            currentInput.append(up)
            message = nil
        }
    }

    func reuseCorrectLetter(_ letter: Character, at column: Int) {
        guard !roundOver, rowIndex < pinned.count, pinned[rowIndex].indices.contains(column) else { return }

        // Preserve letters already typed in their visible positions while replacing this column.
        let rowBeforePinning = composedCurrentRow()
        pinned[rowIndex][column] = letter
        currentInput = String(rowBeforePinning.indices.compactMap { index in
            guard pinned[rowIndex][index] == nil else { return nil }
            return rowBeforePinning[index]
        })
        message = nil
    }

    func deleteLetter() {
        guard !roundOver else { return }
        // Remove last non-pinned typed letter only; do not clear pinned letters
        if currentInput.isEmpty {
            // Nothing typed to remove (all filled might be pinned); do nothing
            return
        }
        removeLastNonPinnedTypedLetter()
    }

    func submitGuess() {
        guard !roundOver else { return }
        // Compose guess from pins + typed
        let row = composedCurrentRow()
        guard row.count == 5, row.allSatisfy({ $0 != nil }) else { return }
        let guess = String(row.compactMap { $0 }).uppercased()

        // Accept the target, any curated answer, or any correctly spelled 5-letter English word
        guard guess == target || Self.curatedWordSet.contains(guess) || isValidWord(guess) else {
            message = String(localized: "Not in word list")
            Haptics.warning()
            return
        }

        // Hard Mode validation (must keep greens; must use yellows elsewhere)
        if roundHardMode, rowIndex > 0 {
            if let violation = hardModeViolation(for: guess) {
                message = violation
                return
            }
        }

        applyGuess(guess)

        if guess == target {
            endRound(win: true)
            return
        }
        if rowIndex >= 6 {
            endRound(win: false)
            return
        }
        // Prepare the next row and ensure its locked-letter slots are empty.
        currentInput = ""
        if rowIndex < pinned.count {
            pinned[rowIndex] = Array(repeating: nil, count: 5)
        }
        message = nil

        saveProgress()
    }

    /// Records a guess on the board, updates the keyboard colors, and advances to the next row.
    @discardableResult
    func applyGuess(_ guess: String) -> [KeyState] {
        let eval = WordleRules.evaluate(guess: guess, against: target)
        evaluations[rowIndex] = eval
        guesses[rowIndex] = guess
        rowIndex += 1
        mergeKeyboardStates(guess: guess, evaluation: eval)
        return eval
    }

    // Update keyboard states with precedence
    func mergeKeyboardStates(guess: String, evaluation: [KeyState]) {
        keyboardStates = WordleRules.mergedKeyboardStates(keyboardStates, guess: guess, evaluation: evaluation)
    }

    // MARK: - Rules
    // The game's rules live in `WordleRules` and `WordleWordPicker`, where they are tested.

    func hardModeViolation(for guess: String) -> String? {
        WordleRules.hardModeViolation(for: guess, guesses: guesses, evaluations: evaluations, playedRows: rowIndex)
    }

    var wordPicker: WordleWordPicker {
        WordleWordPicker(
            defaults: .standard,
            practiceBagKey: practiceWordBagKey,
            lastPracticeWordKey: lastPracticeWordKey
        )
    }

    func nextPracticeWord() -> String {
        var generator = SystemRandomNumberGenerator()
        return wordPicker.nextPracticeWord(pool: Self.filteredAnswerWords, using: &generator)
    }

    /// Returns the Daily word for a captured local calendar day.
    func wordOfDay(for dayKey: String) -> String {
        var generator = SystemRandomNumberGenerator()
        return wordPicker.wordOfDay(pool: Self.filteredAnswerWords, dayKey: dayKey, using: &generator)
    }

    // MARK: - Round progress
    // An unfinished round is saved after every guess, so leaving and returning resumes the
    // same board instead of granting a fresh word or a fresh set of guesses. Daily and
    // Practice each keep their own saved round.
    struct RoundProgress: Codable {
        /// The Daily's local calendar day; nil for a Practice round.
        let dayKey: String?
        let word: String
        let hardMode: Bool
        let guesses: [String]
        let elapsedSeconds: Int
        /// Missing from rounds saved before the verse hint.
        var verseHintUsed: Bool?
    }

    /// Practice rounds have no day key, so that's what tells the two apart.
    private var isPracticeRound: Bool { roundDayKey == nil }

    private func progressKey(practice: Bool) -> String {
        practice ? practiceProgressKey : dailyProgressKey
    }

    func saveProgress() {
        // A review's words are replayed fresh; saving would replace the real Practice round.
        guard !isReviewRound, !isChallengeRound, started, !roundOver, !target.isEmpty else { return }
        let progress = RoundProgress(
            dayKey: roundDayKey,
            word: target,
            hardMode: roundHardMode,
            guesses: Array(guesses.prefix(rowIndex)),
            elapsedSeconds: roundClock.elapsedSeconds(),
            verseHintUsed: verseHintUsed
        )
        if let data = try? JSONEncoder().encode(progress) {
            UserDefaults.standard.set(data, forKey: progressKey(practice: isPracticeRound))
        }
    }

    private func savedProgress(practice: Bool) -> RoundProgress? {
        let key = progressKey(practice: practice)
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return PersistedDecoding.decode(RoundProgress.self, from: data, key: key, keepingUnreadableIn: .standard)
    }

    /// The saved Practice round, if its word is still in the answer list.
    private var resumablePracticeProgress: RoundProgress? {
        guard let progress = savedProgress(practice: true),
              progress.dayKey == nil,
              Self.curatedWordSet.contains(progress.word) else {
            return nil
        }
        return progress
    }

    /// True when starting this mode would pick up an unfinished round rather than a new one.
    func hasRoundToResume(practice: Bool) -> Bool {
        if practice {
            return resumablePracticeProgress != nil
        }
        guard let progress = savedProgress(practice: false) else { return false }
        return progress.dayKey == todayKey && !progress.guesses.isEmpty
    }

    /// Puts a saved round back on the board. The round keeps the difficulty it was started with.
    private func restore(_ progress: RoundProgress) {
        roundHardMode = progress.hardMode
        verseHintUsed = progress.verseHintUsed ?? false
        roundClock.start(alreadyElapsed: Double(progress.elapsedSeconds))
        for guess in progress.guesses.prefix(6) where guess.count == 5 {
            applyGuess(guess)
        }

        // Shouldn't happen (finished rounds clear their progress), but never leave a solved board open.
        if guesses.prefix(rowIndex).contains(target) || rowIndex >= 6 {
            endRound(win: guesses.prefix(rowIndex).contains(target))
        }
    }

    // MARK: - Rounds
    func startNewRound(practice: Bool) {
        // Read once the round's Daily or Practice type is settled, below.
        defer { refreshGuessDistribution() }
        roundHardMode = challenge?.hardMode ?? hardModeEnabled
        roundDayKey = practice || challenge != nil ? nil : GameStats.localDayKey(for: Date())

        guesses = Array(repeating: "", count: 6)
        evaluations = Array(repeating: Array(repeating: .unknown, count: 5), count: 6)
        rowIndex = 0
        currentInput = ""
        didWin = false
        roundOver = false
        message = nil
        keyboardStates.removeAll()
        roundRef = nil
        isNewBestStreak = false
        verseHintUsed = false

        // Reset locked letters.
        pinned = Array(repeating: Array(repeating: nil, count: 5), count: 6)

        // Start timing
        roundClock.start()
        lastRoundElapsedSeconds = nil
        started = true

        if let challenge {
            // Never saved: leaving a challenge doesn't replace the real Practice round.
            target = challenge.word
            return
        }

        if isReviewRound {
            guard !reviewQueue.isEmpty else { return }
            roundDayKey = nil
            target = reviewQueue.removeFirst()
            return
        }

        if practice {
            if let progress = resumablePracticeProgress {
                target = progress.word
                restore(progress)
            } else {
                target = nextPracticeWord()
                // Saved before the first guess, so leaving can't be used to skip a hard word
                // and keep the Practice streak.
                saveProgress()
            }
        } else if let roundDayKey {
            target = wordOfDay(for: roundDayKey)
            if let progress = savedProgress(practice: false),
               progress.dayKey == roundDayKey,
               progress.word == target {
                restore(progress)
            } else {
                UserDefaults.standard.removeObject(forKey: dailyProgressKey)
            }
        }
    }

    private func refreshGuessDistribution() {
        let stats = GameStats.shared.wordleWinGuessStats(type: isDailyRound ? .daily : .free)
        guessDistribution = stats.winsByGuess
        averageGuessesOnWins = stats.averageGuessesOnWins
    }

    /// Leaves the result and goes back to the start screen to change the mode or difficulty.
    func returnToSetup() {
        roundOver = false
        started = false
        message = nil
    }

    func endRound(win: Bool) {
        roundOver = true
        didWin = win
        if win { Haptics.success() } else { Haptics.error() }
        // Clear current input to avoid duplicate rendering.
        currentInput = ""

        roundClock.pause()
        let elapsedSeconds = roundClock.elapsedSeconds()

        lastRoundElapsedSeconds = elapsedSeconds
        if !isReviewRound && !isChallengeRound {
            UserDefaults.standard.removeObject(forKey: progressKey(practice: isPracticeRound))
        }

        if win {
            let tries = rowIndex == 1 ? String(localized: "1 guess") : String(localized: "\(rowIndex) guesses")
            message = isDailyRound
                ? String(localized: "You got it in \(tries)! See you tomorrow.")
                : (verseHintUsed
                    ? String(localized: "You got it in \(tries), with the verse hint.")
                    : String(localized: "You got it in \(tries)!"))
        } else {
            // The answer box below shows the word, so the message only explains how the round ended.
            message = rowIndex < 6 ? String(localized: "Word revealed.") : String(localized: "Out of guesses.")
        }

        if isChallengeRound {
            // A friend's word counts toward nothing: no streak, stat, or missed word.
            isNewBestStreak = false
            roundRef = Self.verseIndex[target]
            return
        }

        if isReviewRound {
            // A review leaves streaks, stats and the Daily alone; a solved word is cleared.
            if win {
                reviewSolvedCount += 1
                missedQuestions.resolveReviewQuestion(game: .word, questionID: target)
            }
            isNewBestStreak = false
            roundRef = Self.verseIndex[target]
            return
        }

        if !win {
            let reference = Self.verseIndex[target]
            missedQuestions.record(
                game: .word,
                bookNames: reference.map { [$0.bookName] } ?? [],
                chapterNumber: reference?.chapter,
                topic: "WORD",
                questionID: target
            )
        }

        if let roundDayKey {
            answered += 1

            if win {
                score += 1

                // Counts today plus the run of solved days immediately before it.
                let bestBefore = persistentStreak.best
                let streak = persistentStreak.recordWin(
                    reaching: GameStats.shared.wordleDailyWinStreak(treatingDayKeyAsSolved: roundDayKey)
                )
                currentStreak = streak.current
                currentBestStreak = max(currentBestStreak, streak.best)
                isNewBestStreak = streak.best > bestBefore
            } else {
                // A Daily loss, including Reveal, ends the tracked streak.
                persistentStreak.reset()
                currentStreak = 0
            }

            GameStats.shared.recordWordleResult(
                type: .daily,
                mode: roundHardMode ? .hard : .normal,
                won: win,
                guesses: rowIndex,
                currentBestStreak: currentBestStreak,
                dayKey: roundDayKey
            )
            GameStats.shared.recordWordleTime(
                type: .daily,
                mode: roundHardMode ? .hard : .normal,
                won: win,
                elapsedSeconds: elapsedSeconds
            )
        } else {
            answered += 1

            if win, verseHintUsed {
                // A win with the verse hint counts as a win, but leaves the Practice streak as it was.
                score += 1
                practiceStreak = practicePersistentStreak.current
            } else if win {
                score += 1
                let bestBefore = practicePersistentStreak.best
                let streak = practicePersistentStreak.recordWin()
                practiceStreak = streak.current
                practiceBestStreak = streak.best
                isNewBestStreak = streak.best > bestBefore
            } else {
                // A Practice loss, including Reveal, ends the Practice streak.
                practicePersistentStreak.reset()
                practiceStreak = 0
            }

            GameStats.shared.recordWordleResult(
                type: .free,
                mode: roundHardMode ? .hard : .normal,
                won: win,
                guesses: rowIndex,
                currentBestStreak: practiceBestStreak
            )
            GameStats.shared.recordWordleTime(
                type: .free,
                mode: roundHardMode ? .hard : .normal,
                won: win,
                elapsedSeconds: elapsedSeconds
            )
        }

        roundRef = Self.verseIndex[target]
        refreshGuessDistribution()

        if let roundDayKey {
            UserDefaults.standard.set(roundDayKey, forKey: AppStorageKey.wordleDailyCompletedDay)
            UserDefaults.standard.set(target, forKey: AppStorageKey.wordleDailyTarget)
            // Push daily flags to iCloud KVS so other devices see completion/target
            iCloudSyncCoordinator.shared.pushKey("wordleDailyCompletedDay")
            iCloudSyncCoordinator.shared.pushKey("wordleDailyTarget")

            // Persist a per-day result summary for the Games list row
            let defaults = UserDefaults.standard
            let key = AppStorageKey.wordleDailyResultMap
            var map = Self.dailyResults(defaults: defaults)
            map[roundDayKey] = WordleDailyResult(
                won: win,
                guesses: rowIndex,
                elapsed: elapsedSeconds,
                word: target,
                guessWords: Array(guesses.prefix(rowIndex)),
                hardMode: roundHardMode
            )
            map = WordleDailyResult.retained(map)
            if let data = try? JSONEncoder().encode(map) {
                defaults.set(data, forKey: key)
                // Mirror to iCloud KVS so other devices see the same-day result
                iCloudSyncCoordinator.shared.pushKey(key)
            }

            // Nudge any listeners that might want to update immediately
            AppDataChanges.shared.gameStatsChanged()
        }
    }

    // MARK: - Verse hint (Practice only)

    /// After three guesses, Practice can show the answer's verse with the word blanked out.
    /// The Daily stays hint-free, so results are fair to share.
    var canShowVerseHint: Bool {
        started && !roundOver && !isDailyRound && !verseHintUsed && rowIndex >= 3
            && Self.verseIndex[target] != nil
    }

    func showVerseHint() {
        guard canShowVerseHint else { return }
        verseHintUsed = true
        saveProgress()
    }

    /// The verse with the answer blanked out, once the hint is used.
    var verseHint: GameVerse? {
        guard verseHintUsed, let ref = Self.verseIndex[target] else { return nil }
        return GameVerse(text: Self.blankingOut(target, in: ref.text), reference: ref.display, isClue: true)
    }

    /// `text` with `word` blanked out, along with longer words built on it ("PRAY" in "prayed").
    static func blankingOut(_ word: String, in text: String) -> String {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "[a-z]*"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }
        var result = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            result.replaceSubrange(range, with: String(repeating: "_", count: result[range].count))
        }
        return result
    }

    // MARK: - Daily results

    /// Every Daily played on this device or synced from another, by local day key.
    static func dailyResults(defaults: UserDefaults = .standard) -> [String: WordleDailyResult] {
        let key = AppStorageKey.wordleDailyResultMap
        guard let data = defaults.data(forKey: key) else { return [:] }
        return PersistedDecoding.decode([String: WordleDailyResult].self, from: data, key: key, keepingUnreadableIn: defaults) ?? [:]
    }

    // MARK: - Word validity (system dictionary)
    func isValidWord(_ uppercasedWord: String) -> Bool {
        uppercasedWord.count == 5 && EnglishDictionary.contains(uppercasedWord)
    }
}

/// One day's Daily result, saved by local day key. The stored shape is unchanged from before
/// it had a name, so existing results still read.
struct WordleDailyResult: Codable, Equatable {
    let won: Bool
    let guesses: Int
    let elapsed: Int
    let word: String
    /// The guesses, so the result can be shared again from the start screen. Missing from
    /// results saved before that.
    var guessWords: [String]? = nil
    /// Missing from results saved before sharing from the start screen.
    var hardMode: Bool? = nil

    /// The first day the Daily calendar shows: the 1st of the month a year ago.
    static func cutoffDayKey(now: Date = Date()) -> String {
        StatsHistoryRetention.cutoffDayKey(now: now, months: StatsHistoryRetention.retainedWordDailyMonths)
    }

    /// `results` without days before the calendar's first, so the synced map stays small.
    static func retained(_ results: [String: WordleDailyResult], now: Date = Date()) -> [String: WordleDailyResult] {
        let cutoff = cutoffDayKey(now: now)
        return results.filter { !StatsHistoryRetention.isBeforeCutoff($0.key, cutoff: cutoff) }
    }
}
