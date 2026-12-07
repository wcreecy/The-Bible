import Foundation

@MainActor
extension BibleStatsStore {
    typealias ReadingContributions = [String: [String: [String: Int]]]

    /// The device ID for history imported from the shared totals older versions kept.
    static let legacyContributionDevice = "legacy"

    /// Identifies this install in per-device stats (reading, prayer, and study time).
    ///
    /// Settings come back with a backup, so a phone set up from another's backup would
    /// arrive with the same ID, and the two would keep overwriting each other's records.
    /// The vendor ID differs on every device, so when it no longer matches the one saved
    /// with the ID, this is a different device and gets an ID of its own. Its copy of the
    /// other device's entries stays filed under the old ID, so nothing is counted twice.
    var installationID: String {
        let defaults = Defaults.provider
        let vendor = SyncStorage.vendorIdentifier()
        if let stored = defaults.string(forKey: AppStorageKey.statsInstallationID) {
            let storedVendor = defaults.string(forKey: AppStorageKey.statsInstallationVendorID)
            let isRestoredCopy = vendor != nil && storedVendor != nil && storedVendor != vendor
            if !isRestoredCopy {
                // Installs from before the check learn their vendor ID now.
                if storedVendor == nil, let vendor {
                    defaults.set(vendor, forKey: AppStorageKey.statsInstallationVendorID)
                }
                return stored
            }
        }
        let value = UUID().uuidString
        defaults.set(value, forKey: AppStorageKey.statsInstallationID)
        if let vendor {
            defaults.set(vendor, forKey: AppStorageKey.statsInstallationVendorID)
        }
        return value
    }

    func loadReadingContributions() -> ReadingContributions {
        if let cached = cacheReadingContributions { return cached }
        var decoded: ReadingContributions = loadJSON(key: Defaults.keyReadingContributions, default: [:])
        if decoded.isEmpty {
            let legacy = loadJSON(key: Defaults.keyDailyTotalsByBook, default: [String: [String: Int]]())
            for (day, books) in legacy {
                for (book, seconds) in books where seconds > 0 {
                    decoded[day, default: [:]][book, default: [:]][Self.legacyContributionDevice, default: 0] = seconds
                }
            }
            if !decoded.isEmpty {
                saveJSON(decoded, key: Defaults.keyReadingContributions)
            }
        }
        cacheReadingContributions = decoded
        return decoded
    }

    func addReadingTime(bookName: String, seconds: Int, on date: Date, calendar: Calendar = .autoupdatingCurrent) {
        guard seconds > 0, !bookName.isEmpty else { return }
        var contributions = loadReadingContributions()
        let day = Self.isoDateString(date, calendar: calendar)
        contributions[day, default: [:]][bookName, default: [:]][installationID, default: 0] += seconds
        cacheReadingContributions = contributions
        saveJSON(contributions, key: Defaults.keyReadingContributions)
        cacheHasReadingContributions = true
        iCloudSyncCoordinator.shared.pushKey(Defaults.keyReadingContributions)
        AppDataChanges.shared.bibleStatsChanged()
    }

    /// Saves contributions merged from other devices. Nothing is pushed back: each device
    /// publishes only its own record.
    func saveReadingContributionsFromSync(_ contributions: ReadingContributions) {
        cacheReadingContributions = contributions
        saveJSON(contributions, key: Defaults.keyReadingContributions)
        AppDataChanges.shared.bibleStatsChanged()
    }

    /// Seconds per book per day, summed across devices. Cached until the contributions change.
    func derivedDailyTotalsByBook() -> [String: [String: Int]] {
        let contributions = loadReadingContributions()
        if let cached = cacheDerivedDailyTotalsByBook { return cached }
        let totals = contributions.mapValues { books in
            books.mapValues { devices in devices.values.reduce(0) { $0 + max(0, $1) } }
        }
        cacheDerivedDailyTotalsByBook = totals
        return totals
    }

    /// Seconds per day, summed across books and devices. Cached until the contributions change.
    func derivedDailyTotals() -> [String: Int] {
        let byBook = derivedDailyTotalsByBook()
        if let cached = cacheDerivedDailyTotals { return cached }
        let totals = byBook.mapValues { books in
            books.values.reduce(0) { $0 + max(0, $1) }
        }
        cacheDerivedDailyTotals = totals
        return totals
    }
}
