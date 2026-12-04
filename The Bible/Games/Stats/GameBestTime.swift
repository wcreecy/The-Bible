import Foundation

/// The fastest solves in the puzzle games (Book Order, Crossword, Word Search), saved for each
/// game's settings. Like best scores and streaks, they sync through iCloud and reset with the
/// other game records. A synced best keeps the fastest time any device saved (`merged`), so a
/// slower time saved before two devices synced never replaces it.
enum GameBestTime {
    // MARK: Keys

    nonisolated static func crosswordKey(difficulty: String, largeBoard: Bool) -> String {
        "crosswordBestTime_\(difficulty)" + (largeBoard ? "_15" : "")
    }

    nonisolated static func wordSearchKey(difficulty: WordSearchEngine.Difficulty) -> String {
        "wordsearchBestTime_\(difficulty.rawValue)"
    }

    nonisolated static func bookOrderKey(tapInOrder: Bool, source: String, difficulty: String) -> String {
        "bookorderBestTime_" + (tapInOrder ? "tap_" : "") + "\(source)_\(difficulty)"
    }

    private static let crosswordKeys: [String] = ["easy", "normal", "hard"].flatMap { difficulty in
        [false, true].map { crosswordKey(difficulty: difficulty, largeBoard: $0) }
    }

    private static let wordSearchKeys: [String] = WordSearchEngine.Difficulty.allCases.map(wordSearchKey)

    private static let bookOrderKeys: [String] = {
        // "gospels" is the Gospels scope from before Acts joined it; its old bests still reset.
        let sources = BookSourceScope.allCases.map(\.rawValue) + ["gospels"]
        return sources.flatMap { source in
            BookOrderDifficulty.allCases.flatMap { difficulty in
                [false, true].map { bookOrderKey(tapInOrder: $0, source: source, difficulty: difficulty.rawValue) }
            }
        }
    }()

    /// Every best-time key, for iCloud sync and for clearing with the rest of the game data.
    static let allKeys: [String] = crosswordKeys + wordSearchKeys + bookOrderKeys
    static let keySet: Set<String> = Set(allKeys)

    // MARK: Reading and saving

    /// The saved best for a key, or nil if there isn't one.
    static func seconds(forKey key: String, in defaults: UserDefaults = .standard) -> Int? {
        let value = defaults.integer(forKey: key)
        return value > 0 ? value : nil
    }

    /// Compares a finished puzzle's time with the saved best, and saves it if it's faster.
    /// Only solved puzzles can set a best.
    @discardableResult
    static func record(
        seconds: Int,
        solved: Bool,
        forKey key: String,
        in defaults: UserDefaults = .standard
    ) -> GameBestTimeComparison {
        let previousBest = Self.seconds(forKey: key, in: defaults)
        let comparison = GameBestTimeComparison(seconds: seconds, previousBest: previousBest, isSolved: solved)
        if comparison.isNewBest {
            defaults.set(max(1, seconds), forKey: key)
            // Tests pass their own defaults, which never reach iCloud.
            if defaults === UserDefaults.standard {
                iCloudSyncCoordinator.shared.pushKey(key)
            }
        }
        return comparison
    }

    /// The faster of two saved times. Zero means no time was saved.
    nonisolated static func merged(_ first: Int, _ second: Int) -> Int {
        switch (first > 0, second > 0) {
        case (true, true): min(first, second)
        case (true, false): first
        case (false, true): second
        case (false, false): 0
        }
    }

    // MARK: Stats

    /// The best time the stats page shows for a game: its fastest solve at the hardest setting
    /// that has one, with that setting's name. Nil for games without best times.
    static func headline(
        forDisplayName name: String,
        in defaults: UserDefaults = .standard
    ) -> (seconds: Int, setting: String)? {
        let tiers: [(setting: String, keys: [String])]
        switch name {
        case "Crossword":
            tiers = ["hard", "normal", "easy"].map { difficulty in
                (GameBestScore.difficultyTitle(difficulty),
                 [false, true].map { crosswordKey(difficulty: difficulty, largeBoard: $0) })
            }
        case "Word Search":
            tiers = [(String(localized: "Expert"), [wordSearchKey(difficulty: .expert)])]
                + [WordSearchEngine.Difficulty.hard, .medium, .easy].map {
                    (String(localized: $0.title), [wordSearchKey(difficulty: $0)])
                }
        case "Book Order":
            // The whole-Bible puzzles, in either way of playing.
            tiers = BookOrderDifficulty.allCases.reversed().map { difficulty in
                (String(localized: difficulty.title),
                 [false, true].map { bookOrderKey(tapInOrder: $0, source: BookSourceScope.both.rawValue, difficulty: difficulty.rawValue) })
            }
        default:
            return nil
        }
        for tier in tiers {
            let times = tier.keys.compactMap { seconds(forKey: $0, in: defaults) }
            if let fastest = times.min() { return (fastest, tier.setting) }
        }
        return nil
    }
}
