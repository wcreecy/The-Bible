import Foundation

/// Assigns deterministic badge values to locally scheduled Verse of the Day and prayer
/// notifications. Local notification content can set an absolute badge value, but cannot
/// increment it when the app is not running. Ordering the day's scheduled notifications gives
/// the second delivered reminder a badge of 2 without requiring a server.
enum LocalNotificationBadge {
    static func count(for hour: Int, minute: Int) -> NSNumber {
        let defaults = UserDefaults.standard
        var times: [(hour: Int, minute: Int)] = []

        if defaults.bool(forKey: AppStorageKey.verseOfDayRefreshNotificationsEnabled),
           !defaults.bool(forKey: AppStorageKey.verseOfDayPaused) {
            let frequency = VOTDRefreshFrequency(
                rawValue: defaults.string(forKey: AppStorageKey.verseOfDayRefreshFrequency) ?? ""
            ) ?? .custom
            let first = (
                storedInt(AppStorageKey.verseOfDayRefresh1Hour, default: 6, defaults: defaults),
                storedInt(AppStorageKey.verseOfDayRefresh1Minute, default: 0, defaults: defaults)
            )
            let second = (
                storedInt(AppStorageKey.verseOfDayRefresh2Hour, default: 18, defaults: defaults),
                storedInt(AppStorageKey.verseOfDayRefresh2Minute, default: 0, defaults: defaults)
            )

            switch frequency {
            case .hourly:
                times.append(contentsOf: (0..<24).map { ($0, 0) })
            case .daily:
                times.append(first)
            case .custom:
                times.append(first)
                times.append(second)
            }
        }

        if defaults.object(forKey: PrayerReminderStore.remindsOnThisDeviceKey) as? Bool ?? true,
           let data = defaults.data(forKey: PrayerReminderStore.storageKey),
           let reminders = try? JSONDecoder().decode([PrayerReminder].self, from: data) {
            times.append(contentsOf: reminders.filter(\.isEnabled).map { ($0.hour, $0.minute) })
        }

        let current = hour * 60 + minute
        let badgeCount = times.filter { $0.hour * 60 + $0.minute <= current }.count
        return NSNumber(value: max(badgeCount, 1))
    }

    private static func storedInt(_ key: String, default fallback: Int, defaults: UserDefaults) -> Int {
        defaults.object(forKey: key) == nil ? fallback : defaults.integer(forKey: key)
    }
}

extension Notification.Name {
    // MARK: - Data sync / stats

    // Posted when KVS merges BibleStats-related keys; UI can refresh.
    static let bibleStatsExternallyUpdated = Notification.Name("bibleStatsExternallyUpdated")

    // Posted when game counters merge via KVS; UI scoreboards can refresh.
    static let gameStatsExternallyUpdated = Notification.Name("gameStatsExternallyUpdated")

    // Posted when foreground study time changes, so the usage comparison can refresh.
    static let studyTimeUpdated = Notification.Name("studyTimeUpdated")

    // Posted when chapter read/verse progress changes anywhere in the app.
    static let chapterProgressChanged = Notification.Name("chapterProgressChanged")

    // Posted when Settings > Delete Data clears the recent Bible searches.
    static let recentSearchesCleared = Notification.Name("recentSearchesCleared")

    // Navigation requests go through `AppRouter`, not notifications.

    // MARK: - Home layout

    // Posted when the Home layout order/visibility changes.
    static let homeLayoutChanged = Notification.Name("homeLayoutChanged")

    // Posted by the debug settings reset to stop an active prayer timer.
    static let resetPrayerTimer = Notification.Name("resetPrayerTimer")
}
