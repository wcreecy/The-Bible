import Foundation

/// A game's saved streak for one difficulty or mode: the current run of correct answers
/// and the best run so far. Both survive relaunches and sync through iCloud.
///
/// The keys are `<game>PersistentStreak_<variant>` and `<game>PersistentBestStreak_<variant>`
/// (no suffix when `variant` is nil), which `iCloudSyncCoordinator` already syncs.
struct PersistentGameStreak {
    let currentKey: String
    let bestKey: String
    /// Tests pass their own defaults, which are never synced.
    private let defaults: UserDefaults

    init(game: String, variant: String? = nil, defaults: UserDefaults = .standard) {
        let suffix = variant.map { "_\($0)" } ?? ""
        currentKey = "\(game)PersistentStreak\(suffix)"
        bestKey = "\(game)PersistentBestStreak\(suffix)"
        self.defaults = defaults
    }

    var current: Int { read(currentKey) }
    var best: Int { read(bestKey) }

    /// Extends the streak by one after a correct answer, raising the best if needed.
    @discardableResult
    func recordWin() -> (current: Int, best: Int) {
        recordWin(reaching: current + 1)
    }

    /// Sets the streak to a value worked out by the game (WORD counts solved days),
    /// raising the best if needed.
    @discardableResult
    func recordWin(reaching newCurrent: Int) -> (current: Int, best: Int) {
        let newCurrent = max(0, newCurrent)
        write(newCurrent, forKey: currentKey)
        let newBest = max(best, newCurrent)
        if newBest > best {
            write(newBest, forKey: bestKey)
        }
        return (newCurrent, newBest)
    }

    /// Ends the streak after a wrong answer, loss, or timeout.
    func reset() {
        write(0, forKey: currentKey)
    }

    private func read(_ key: String) -> Int {
        max(0, defaults.integer(forKey: key))
    }

    private func write(_ value: Int, forKey key: String) {
        defaults.set(max(0, value), forKey: key)
        if defaults === UserDefaults.standard {
            iCloudSyncCoordinator.shared.pushKey(key)
        }
    }
}
