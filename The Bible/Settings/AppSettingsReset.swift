import SwiftUI
import UIKit
import UserNotifications
import WidgetKit

/// Puts every setting back to its default. Used by Delete All Data and Developer Tools.
@MainActor
enum AppSettingsReset {
    /// What each setting is reset to: every preference's default, plus the timer and
    /// onboarding state that a fresh install starts without.
    static var defaultValues: [String: Any] {
        AppSettingsDefaults.preferences.merging(runtimeStateDefaults) { preference, _ in preference }
    }

    private static var runtimeStateDefaults: [String: Any] {
        [
            "streakCelebratedMilestone": 0,
            "didRequestNotifications": false,
            "bibleRecentSearches": "",
            "debugAutoWinEnabled": false,
            "debugForcedStoreMode": "",
            "prayerTimerRunning": false,
            "prayerTimerPaused": false,
            "prayerTimerTotalSeconds": 0,
            "prayerTimerRemainingWhenPaused": 0,
            "prayerTimerEndDate": 0.0,
            "prayerTimerStartDate": 0.0,
            PrayerTimerController.lastMinutesKey: 0,
            "prayerTimerActiveKind": PrayerTimerKind.prayer.rawValue,
            "prayerSegmentStartDate": 0.0,
            "prayerSessionSeconds": 0,
            "mindfulSessionStartDate": 0.0,
            AppStorageKey.exploreTriedTopics: "",
            AppStorageKey.exploreHomeCardAsked: "",
            AppStorageKey.flashcardsHasSwiped: false
        ]
    }

    static func perform() {
        let defaults = UserDefaults.standard

        for (key, value) in defaultValues {
            defaults.set(value, forKey: key)
        }
        // TipKit keeps its own copy of the Tips setting; turning it on also brings
        // back dismissed tips, as on a fresh install.
        AppTips.setEnabled(defaults.bool(forKey: AppStorageKey.contextualTipsEnabled))

        let homeLayoutKeys = [
            "homeCardOrder",
            "homeCardHidden",
            "homeCardMain",
            "homeShowMoreVisible",
            "homeCardFavoriteOrder",
            "homeCardFavoriteHidden",
            "homeCardFavoriteMain",
            "homeCardFavoriteShowMoreVisible",
            HomeLayoutStore.keyColumns,
            HomeLayoutStore.keyFavColumns
        ] + HomeLayoutStore.retiredReaderPanelKeys
        homeLayoutKeys.forEach(defaults.removeObject(forKey:))

        for tab in AppBackgroundPage.allCases {
            defaults.set(
                AppBackgroundMode.defaultStyle.rawValue,
                forKey: AppBackgroundStorage.modeKey(for: tab)
            )
            defaults.set("#F2F2F7", forKey: AppBackgroundStorage.colorKey(for: tab))
            defaults.set("", forKey: AppBackgroundStorage.photoKey(for: tab))
        }
        AppBackgroundStorage.removeUnusedPhotos(defaults: defaults)

        NotificationCenter.default.post(name: .resetPrayerTimer, object: nil)
        NotificationCenter.default.post(name: .homeLayoutChanged, object: nil)
        VOTDNotificationScheduler.cancel()
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
        PrayerTimerAlarmScheduler.cancel()
        PrayerTimerActivityController.shared.cancel()
        iCloudSyncCoordinator.shared.pushKey("dailyGoalMinutes")
        WidgetCenter.shared.reloadAllTimelines()
        Haptics.success()
    }

    static func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
