import Foundation
import UIKit

/// The default for every app preference, in one place. Registered at launch, so these win over
/// the inline default on any `@AppStorage` or plain `UserDefaults` read of the same key, and
/// the debug "Reset Permissions & Settings" restores them.
///
/// Game settings are stored as the raw value of their enum, so each must be a real raw value;
/// `DeveloperSettingsResetTests` checks this against `AppSettingsReset`.
enum AppSettingsDefaults {
    static var preferences: [String: Any] {
        [
            AppStorageKey.colorSchemePreference: "system",
            LaunchTabPreference.defaultsKey: LaunchTabPreference.home.rawValue,
            AppShare.includesLinkKey: true,
            AppStorageKey.dailyGoalMinutes: 30,
            StreakReminderScheduler.enabledKey: false,
            StreakReminderScheduler.hourKey: StreakReminderScheduler.defaultHour,
            StreakReminderScheduler.minuteKey: 0,
            "timerSoundSelection": TimerSound.default.rawValue,
            "verseOfDayScope": "whole",
            "verseOfDaySpecificBook": "",
            "votdRefreshFrequency": VOTDRefreshFrequency.custom.rawValue,
            "votdRefresh1Hour": 6,
            "votdRefresh1Minute": 0,
            "votdRefresh2Hour": 18,
            "votdRefresh2Minute": 0,
            "votdRefreshNotificationsEnabled": false,
            "verseOfDayPaused": false,
            "liveActivitiesEnabled": true,
            "healthKitMindfulMinutesEnabled": false,
            AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces: false,
            AppStorageKey.namesPrayerRemindersInNotifications: false,
            AppStorageKey.prayerSessionTimeToListen: false,
            AppStorageKey.contextualTipsEnabled: true,
            AppStorageKey.readerFontSize: 17.0,
            AppStorageKey.verseByVerseFontSize: 17.0,
            AppStorageKey.readerShowsFullReferences: false,
            ReaderDisplaySettings.showsReadProgressKey: false,
            ReaderDisplaySettings.showsVerseMarkersKey: true,
            ReaderDisplaySettings.showsNoteMarkersKey: true,
            ReaderDisplaySettings.showsCrossReferenceMarkersKey: true,
            ReaderDisplaySettings.showsBookmarkMarkersKey: true,
            ReaderDisplaySettings.showsFavoriteMarkersKey: true,
            ReaderDisplaySettings.showsPinnedVerseMarkerKey: true,
            AppStorageKey.focusReadingEnabled: false,
            RedLetterText.suppliedWordsInItalicsKey: false,
            AppStorageKey.homeQuickSearchVisible: true,
            AppStorageKey.homeCustomizeButtonVisible: true,
            AppStorageKey.flashcardsMode: FlashcardMode.verse.rawValue,
            AppStorageKey.flashcardsWordsHidden: FlashcardWordsHidden.some.rawValue,
            AppStorageKey.flashcardsSessionSize: FlashcardSessionSize.twenty.rawValue,
            AppStorageKey.flashcardsTypesAnswer: false,
            AppStorageKey.flashcardsNewPerDay: FlashcardNewPerDay.five.rawValue,
            AppStorageKey.flashcardsReminderEnabled: false,
            AppStorageKey.flashcardsReminderHour: FlashcardReminderScheduler.defaultHour,
            AppStorageKey.flashcardsReminderMinute: 0,
            "noteEditorTextSizeStep": 0,
            "notesTabSortField": "modified",
            "notesTabSortAscending": false,
            "bibleBooksSortAlphabetical": false,
            "statsSelectedMode": "Reading Stats",
            "statsSelectedGame": "All Games",
            AppStorageKey.beatTheClockCategory: BeatTheClockCategory.people.rawValue,
            AppStorageKey.beatTheClockDifficulty: BeatTheClockDifficulty.normal.rawValue,
            AppStorageKey.beatTheClockMode: BeatTheClockMode.survival.rawValue,
            AppStorageKey.bookOrderMode: BookOrderMode.tapInOrder.rawValue,
            AppStorageKey.whoAmIDifficulty: WhoAmIGameViewModel.Difficulty.normal.rawValue,
            AppStorageKey.hangmanDifficulty: HangmanDifficulty.normal.rawValue,
            AppStorageKey.hangmanTheme: HangmanTheme.all.rawValue,
            "scrambleDifficulty": "normal",
            "crosswordDifficulty": "normal",
            // Both start off.
            "crosswordShowsMistakesAsYouType": false,
            "crosswordShowsVerseAfterAnswer": false,
            "quizDifficulty": "normal",
            AppStorageKey.triviaDifficulty: BibleTriviaDifficulty.normal.rawValue,
            AppStorageKey.triviaTopic: BibleTriviaTopic.mixed.rawValue,
            "quizScope": "whole",
            "quizSections": "",
            "wordleHardModeEnabled": false,
            AppStorageKey.gameColorBlindMode: false,
            AppStorageKey.gameKeyboardUsesABCLayout: false,
        ]
    }

    /// `domainName` is where `defaults` stores its values: the app's bundle identifier for
    /// `.standard`, or the suite name for a suite.
    static func register(
        in defaults: UserDefaults = .standard,
        domainName: String? = Bundle.main.bundleIdentifier
    ) {
        keepPreviousReaderDefaultsIfNeeded(in: defaults, domainName: domainName)
        keepPreviousReaderMarkerDefaultsIfNeeded(in: defaults, domainName: domainName)
        keepPreviousHomeVisibilityIfNeeded(in: defaults, domainName: domainName)
        keepPreviousHomeLayoutIfNeeded(in: defaults, domainName: domainName)
        PrayerPrivacy.retireAppLockIfNeeded(in: defaults)
        defaults.register(defaults: preferences)
    }

    /// The reader's verse row defaults before they were made quieter. Registered defaults
    /// apply to anyone who never changed a setting, so without this, existing readers would
    /// see their verse rows change too.
    static let previousReaderDefaults: [String: Bool] = [
        AppStorageKey.readerShowsFullReferences: true,
        ReaderDisplaySettings.showsBookmarkMarkersKey: true,
        ReaderDisplaySettings.showsFavoriteMarkersKey: true,
        ReaderDisplaySettings.showsPinnedVerseMarkerKey: true
    ]

    /// Once, on an install that has opened the app before, saves the previous verse row
    /// defaults for any setting the person never changed, so only new installs get the
    /// quieter defaults. Only values stored on the device count as a choice; registered
    /// defaults are shared by the whole process, so they're ignored.
    static func keepPreviousReaderDefaultsIfNeeded(in defaults: UserDefaults, domainName: String?) {
        guard !defaults.bool(forKey: AppStorageKey.didKeepPreviousReaderDefaultsV1) else { return }
        defaults.set(true, forKey: AppStorageKey.didKeepPreviousReaderDefaultsV1)

        // Set the first time the app opens, so a new install hasn't set it yet.
        guard defaults.bool(forKey: AppStorageKey.didCleanupAppTimeKeys) else { return }
        let stored = domainName.flatMap(defaults.persistentDomain(forName:)) ?? [:]
        for (key, value) in previousReaderDefaults where stored[key] == nil {
            defaults.set(value, forKey: key)
        }
    }

    /// Preserve the immediately preceding marker defaults for existing installs that never
    /// saved an explicit choice. The earlier V1 migration runs first and retains its values.
    static func keepPreviousReaderMarkerDefaultsIfNeeded(in defaults: UserDefaults, domainName: String?) {
        guard !defaults.bool(forKey: AppStorageKey.didKeepPreviousReaderMarkerDefaultsV2) else { return }
        defaults.set(true, forKey: AppStorageKey.didKeepPreviousReaderMarkerDefaultsV2)
        guard defaults.bool(forKey: AppStorageKey.didCleanupAppTimeKeys) else { return }

        let stored = domainName.flatMap(defaults.persistentDomain(forName:)) ?? [:]
        let markerKeys = [
            ReaderDisplaySettings.showsBookmarkMarkersKey,
            ReaderDisplaySettings.showsFavoriteMarkersKey,
            ReaderDisplaySettings.showsPinnedVerseMarkerKey
        ]
        for key in markerKeys where stored[key] == nil {
            defaults.set(false, forKey: key)
        }
    }

    /// Existing default Home layouts keep the cards that were visible before this update.
    /// A saved layout already contains its own visibility and is never changed here.
    static func keepPreviousHomeVisibilityIfNeeded(in defaults: UserDefaults, domainName: String?) {
        guard !defaults.bool(forKey: AppStorageKey.didKeepPreviousHomeVisibilityV1) else { return }
        defaults.set(true, forKey: AppStorageKey.didKeepPreviousHomeVisibilityV1)
        guard defaults.bool(forKey: AppStorageKey.didCleanupAppTimeKeys) else { return }

        let stored = domainName.flatMap(defaults.persistentDomain(forName:)) ?? [:]
        guard stored[AppStorageKey.homeCardHidden] == nil else { return }
        var hidden: [HomeCardID] = [.savedVerses, .study, .streaks, .dailyFocus]
        if UIDevice.current.userInterfaceIdiom != .pad {
            hidden.append(.timer)
        }
        guard let data = try? JSONEncoder().encode(hidden.map(\.rawValue)),
              let raw = String(data: data, encoding: .utf8) else { return }
        defaults.set(raw, forKey: AppStorageKey.homeCardHidden)
        defaults.set(true, forKey: AppStorageKey.homeTodayVisibilityMigratedV1)
    }

    /// Once, on an install that has opened the app before, saves the Home layout that was the
    /// default before the Welcome setup, for any part of it the person never saved. Only new
    /// installs start with Welcome; a saved order, hidden set, or iPad columns is left alone.
    static func keepPreviousHomeLayoutIfNeeded(in defaults: UserDefaults, domainName: String?) {
        guard !defaults.bool(forKey: AppStorageKey.didKeepPreviousHomeLayoutV2) else { return }
        defaults.set(true, forKey: AppStorageKey.didKeepPreviousHomeLayoutV2)
        guard defaults.bool(forKey: AppStorageKey.didCleanupAppTimeKeys) else { return }

        let stored = domainName.flatMap(defaults.persistentDomain(forName:)) ?? [:]
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let previousOrder: [HomeCardID] = isPad
            ? [.verseOfDay, .setup, .resumeReading, .today, .timer, .readingPlan, .streaks, .savedVerses, .study, .dailyFocus]
            : [.setup, .verseOfDay, .resumeReading, .readingPlan, .today, .savedVerses, .study, .streaks, .timer, .dailyFocus]
        let previousHidden = HomeCardID.allCases.filter { ![.setup, .verseOfDay, .resumeReading].contains($0) }

        func encoded(_ ids: [HomeCardID]) -> String? {
            guard let data = try? JSONEncoder().encode(ids.map(\.rawValue)) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        // A saved order without saved columns already builds its own columns from the order.
        let hadSavedOrder = stored[AppStorageKey.homeCardOrder] != nil
        if !hadSavedOrder, let raw = encoded(previousOrder) {
            defaults.set(raw, forKey: AppStorageKey.homeCardOrder)
        }
        if stored[AppStorageKey.homeCardHidden] == nil, let raw = encoded(previousHidden) {
            defaults.set(raw, forKey: AppStorageKey.homeCardHidden)
            defaults.set(true, forKey: AppStorageKey.homeTodayVisibilityMigratedV1)
        }
        if isPad, !hadSavedOrder, stored[HomeLayoutStore.keyColumns] == nil {
            let previousColumns = HomeColumnLayout(
                left: [.verseOfDay, .setup, .timer, .savedVerses],
                middle: [.resumeReading, .readingPlan, .study],
                right: [.today, .streaks, .dailyFocus],
                verseOfDayWidth: .allColumns
            )
            defaults.set(previousColumns.storageString, forKey: HomeLayoutStore.keyColumns)
        }
    }
}
