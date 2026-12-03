import Foundation

@MainActor
extension BibleStatsStore {
    // MARK: - Per-book totals (all-time)

    func loadTotals() -> [String: Int] {
        if hasReadingContributions {
            // Reading older than the retention cutoff lives in the archive.
            var totals = archivedBookTotals()
            for books in derivedDailyTotalsByBook().values {
                for (book, seconds) in books {
                    totals[book, default: 0] += max(0, seconds)
                }
            }
            return totals
        }
        if let cached = cacheTotals { return cached }
        let decoded: [String: Int] = loadJSON(key: Defaults.keyTotals, default: [:])
        cacheTotals = decoded
        return decoded
    }

    /// All reading time: the retained days plus the days folded into the archive.
    var allTimeReadingSeconds: Int {
        let retained = loadDailyTotals().values.reduce(0) { $0 + max(0, $1) }
        let archived = archivedBookTotals().values.reduce(0) { $0 + max(0, $1) }
        return retained + archived
    }
}
