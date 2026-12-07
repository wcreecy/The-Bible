import Foundation

/// Stable identifiers for values persisted in `UserDefaults` or the shared app-group defaults.
///
/// Keep these values unchanged once released. Renaming a Swift property is safe; changing its
/// value requires an explicit migration so existing devices and iCloud sync retain their data.
nonisolated enum AppStorageKey {
    // Appearance and reading
    static let colorSchemePreference = "colorSchemePreference"
    static let fontFamilyPreference = "fontFamilyPreference"
    static let readerFontSize = "readerFontSize"
    /// Text size used only by the Verse by Verse reader.
    static let verseByVerseFontSize = "verseByVerseFontSize"
    static let readerShowsFullReferences = "readerShowsFullReferences"
    static let contextualTipsEnabled = "contextualTipsEnabled"
    static let focusReadingEnabled = "focusReadingEnabled"
    static let keepScreenOn = "keepScreenOn"
    /// A new name when the hint gained "Hold and drag to jump", so everyone sees it once more.
    static let hasSeenVerseByVerseHintV2 = "hasSeenVerseByVerseHintV2"
    /// How many hold-and-drag jumps have shown their tips; they stop after a few.
    static let verseByVerseDragTipCount = "verseByVerseDragTipCount"
    static let showsVerseMarkers = "showVerseMarkers"
    static let showsBookmarkMarkers = "showBookmarkMarkers"
    static let showsPinnedVerseMarker = "showPinnedVerseMarker"
    static let showsFavoriteMarkers = "showFavoriteMarkers"
    static let showsNoteMarkers = "showNoteMarkers"
    static let showsCrossReferenceMarkers = "showCrossReferenceMarkers"
    static let showsReadVerseCheckmarks = "showReadVerseCheckmarks"
    /// The active Bible translation's `BibleTranslation` raw value, in the shared app-group
    /// defaults so the widgets show the same translation.
    static let bibleTranslation = "bibleTranslation"

    // Navigation, search, and study
    static let bibleRecentSearches = "bibleRecentSearches"
    static let bibleBooksSortAlphabetical = "bibleBooksSortAlphabetical"
    static let studyBooksSortAlphabetical = "studyBooksSortAlphabetical"
    static let lastStudiedBook = "lastStudiedBook"
    /// Word Study hides articles, conjunctions, and the Hebrew object marker when on.
    static let wordStudyHidesSmallWords = "wordStudyHidesSmallWords"
    static let lastStudiedChapter = "lastStudiedChapter"
    static let bookStoryProgress = "bookStoryProgress"
    static let statsSelectedMode = "statsSelectedMode"
    static let chapterListLayout = "chapterListLayout"
    static let noteEditorTextSizeStep = "noteEditorTextSizeStep"
    static let verseOfDayWidth = "verseOfDayWidth"
    /// Whether a finger (not only Apple Pencil) draws on a verse image.
    static let verseImageInkWithFinger = "verseImageInkWithFinger"

    // Reading and saved verses
    static let readerPositionBook = "readerPositionBook"
    static let readerPositionChapter = "readerPositionChapter"
    static let readerPositionVerse = "readerPositionVerse"
    static let lastReadBook = "lastReadBook"
    static let lastReadChapter = "lastReadChapter"
    static let lastReadVerse = "lastReadVerse"
    static let lastReadText = "lastReadText"
    static let bookmarkBook = "bookmarkBook"
    static let bookmarkChapter = "bookmarkChapter"
    static let bookmarkVerse = "bookmarkVerse"
    static let bookmarkText = "bookmarkText"
    static let bookmarkTranslation = "bookmarkTranslation"
    static let pinnedVerseBook = "pinnedVerseBook"
    static let pinnedVerseChapter = "pinnedVerseChapter"
    static let pinnedVerseNumber = "pinnedVerseNumber"
    static let pinnedVerseText = "pinnedVerseText"
    static let pinnedVerseTranslation = "pinnedVerseTranslation"
    static let verseOfDayBook = "verseOfDayBook"
    static let verseOfDayChapter = "verseOfDayChapter"
    static let verseOfDayNumber = "verseOfDayNumber"
    static let verseOfDayText = "verseOfDayText"
    static let pendingVerseOfDayNotification = "pendingVerseOfDayNotification"
    /// When the Verse of the Day last changed, so the widget can feature a new verse for a few hours.
    static let verseOfDayChangedAt = "verseOfDayChangedAt"
    /// Flashcard practice settings, stored as raw values: `FlashcardMode`, `FlashcardWordsHidden`,
    /// and `FlashcardSessionSize`.
    static let flashcardsMode = "flashcardsMode"
    static let flashcardsWordsHidden = "flashcardsWordsHidden"
    static let flashcardsSessionSize = "flashcardsSessionSize"
    /// Whether flashcards ask for a typed answer, where the mode allows one.
    static let flashcardsTypesAnswer = "flashcardsTypesAnswer"
    /// Whether a flashcard has been graded by swiping, after which the swipe lesson stops.
    static let flashcardsHasSwiped = "flashcardsHasSwiped"
    /// `FlashcardNewPerDay`'s raw value: how many new verses Due & New starts each day.
    static let flashcardsNewPerDay = "flashcardsNewPerDay"
    /// The optional reminder when verses are due (`FlashcardReminderScheduler`).
    static let flashcardsReminderEnabled = "flashcardsReminderEnabled"
    static let flashcardsReminderHour = "flashcardsReminderHour"
    static let flashcardsReminderMinute = "flashcardsReminderMinute"
    /// This device's copy of when practiced verses fall due (`FlashcardReviewSnapshot`), for
    /// Daily Steps and the reminder, which run away from the Flashcards screens.
    static let flashcardsReviewSnapshot = "flashcardsReviewSnapshot"

    // Widget mirrors, written by the app to the shared app-group defaults
    /// What the Continue Reading widget shows: "bookmark" or "reading".
    static let continueReadingKind = "continueReadingKind"
    static let continueReadingBook = "continueReadingBook"
    static let continueReadingChapter = "continueReadingChapter"
    static let continueReadingVerse = "continueReadingVerse"
    static let continueReadingText = "continueReadingText"
    static let continueReadingTranslation = "continueReadingTranslation"
    static let continueReadingBookmarkReference = "continueReadingBookmarkReference"
    static let continueReadingBookmarkText = "continueReadingBookmarkText"
    /// The Reading Plan widget's JSON snapshot.
    static let readingPlanWidget = "readingPlanWidget"
    /// The Guided Prayer widget's JSON snapshot.
    static let guidedPrayerWidget = "guidedPrayerWidget"

    // Focus and activity
    static let focusTitle = "focusTitle"
    static let focusBody = "focusBody"
    static let focusSavedAt = "focusSavedAt"
    static let appActiveStart = "appActiveStart"
    static let appTotalActiveSeconds = "appTotalActiveSeconds"
    static let lastBackgroundedAt = "lastBackgroundedAt"
    static let didCleanupAppTimeKeys = "didCleanupAppTimeKeys"
    static let didCleanupKeepScreenOnKey = "didCleanupKeepScreenOnKey"

    // Settings
    static let verseOfDayScope = "verseOfDayScope"
    static let verseOfDayRefreshFrequency = "votdRefreshFrequency"
    static let verseOfDayRefreshNotificationsEnabled = "votdRefreshNotificationsEnabled"
    static let timerSoundSelection = "timerSoundSelection"
    static let favoritesSortOrder = "favoritesSortOrder"
    static let verseOfDayRefresh1Hour = "votdRefresh1Hour"
    static let verseOfDayRefresh1Minute = "votdRefresh1Minute"
    static let verseOfDayRefresh2Hour = "votdRefresh2Hour"
    static let verseOfDayRefresh2Minute = "votdRefresh2Minute"
    static let verseOfDaySpecificBook = "verseOfDaySpecificBook"
    static let verseOfDayPaused = "verseOfDayPaused"
    static let liveActivitiesEnabled = "liveActivitiesEnabled"
    static let healthKitMindfulMinutesEnabled = "healthKitMindfulMinutesEnabled"
    static let didRequestNotifications = "didRequestNotifications"
    /// Earlier versions' own Prayer List lock, now removed. Read once by `PrayerPrivacy` to tell
    /// people who used it, then deleted.
    static let retiredLocksPrayerList = "locksPrayerList"
    static let prayerPrivacyNoteDismissed = "prayerPrivacyNoteDismissed"
    static let prayerLockRemovalNoticePending = "prayerLockRemovalNoticePending"
    static let showsPrayerTitlesOnGlanceableSurfaces = "showsPrayerTitlesOnGlanceableSurfaces"
    /// This device only, like the titles setting: whether prayer reminders say their name,
    /// such as "Morning Prayer", on the Lock Screen instead of only "Time to Pray".
    static let namesPrayerRemindersInNotifications = "namesPrayerRemindersInNotifications"

    // Games
    static let debugAutoWinEnabled = "debugAutoWinEnabled"
    static let wordleHardModeEnabled = "wordleHardModeEnabled"
    /// Color-blind colors in every game. Began as a WORD option, so it keeps that saved name.
    static let gameColorBlindMode = "wordleColorBlindMode"
    /// The on-screen game keyboards (WORD, Hangman, Crossword) share one A–Z or QWERTY choice.
    static let gameKeyboardUsesABCLayout = "gameKeyboardUsesABCLayout"
    static let wordleDailyCompletedDay = "wordleDailyCompletedDay"
    static let wordleDailyTarget = "wordleDailyTarget"
    static let wordleDailyProgress = "wordleDailyProgress"
    static let wordlePracticeProgress = "wordlePracticeProgress"
    static let wordleDailyResultMap = "wordleDailyResultMap"
    static let wordlePracticeWordBag = "wordlePracticeWordBag"
    static let wordleLastPracticeWord = "wordleLastPracticeWord"
    static let gameQuestionRecency = "gameQuestionRecency"
    static let bookOrderDifficulty = "bookOrderDifficulty"
    static let bookOrderSource = "bookOrderSource"
    static let bookOrderBookLastSeen = "bookOrderBookLastSeen"
    static let bookOrderSavedPuzzles = "bookOrderSavedPuzzles"
    static let bookOrderMode = "bookOrderMode"
    static let quizDifficulty = "quizDifficulty"
    static let triviaDifficulty = "triviaDifficulty"
    static let triviaTopic = "triviaTopic"
    static let quizSections = "quizSections"
    static let quizScope = "quizScope"
    static let beatTheClockDifficulty = "beatTheClockDifficulty"
    static let beatTheClockCategory = "beatTheClockCategory"
    static let beatTheClockMode = "beatTheClockMode"
    static let whoAmIDifficulty = "whoamiDifficulty"
    static let hangmanTheme = "hangmanTheme"
    static let hangmanDifficulty = "hangmanDifficulty"
    static let scrambleDifficulty = "scrambleDifficulty"
    static let crosswordDifficulty = "crosswordDifficulty"
    static let wordSearchDifficulty = "wordsearchDifficulty"
    // Shared Quiz pool; retain the stored key to preserve existing preferences.
    static let quizVersePool = "versematchPool"
    static let gameRecommendationPromptDayV1 = "gameRecommendationPromptDayV1"
    static let gameRecommendationPromptedRoutesV1 = "gameRecommendationPromptedRoutesV1"
    /// WORD's last mode, daily or practice.
    static let wordleMode = "wordleMode"

    // One-time migrations and maintenance
    static let didMigrateReadingPositionV1 = "didMigrateReadingPositionV1"
    static let didCleanSavedVerseTextV1 = "didCleanSavedVerseTextV1"
    static let didKeepPreviousReaderDefaultsV1 = "didKeepPreviousReaderDefaultsV1"
    static let didKeepPreviousReaderMarkerDefaultsV2 = "didKeepPreviousReaderMarkerDefaultsV2"
    static let didKeepPreviousHomeVisibilityV1 = "didKeepPreviousHomeVisibilityV1"
    static let didKeepPreviousHomeLayoutV2 = "didKeepPreviousHomeLayoutV2"
    static let homeTodayVisibilityMigratedV1 = "homeTodayVisibilityMigratedV1"

    // Reading statistics
    static let bookReadingTimes = "bookReadingTimes"
    static let dailyReadingTimes = "dailyReadingTimes"
    static let dailyReadingTimesByBook = "dailyReadingTimesByBook"
    static let visitedChapters = "visitedChapters"
    static let lastReadEntry = "lastReadEntry"
    static let seenVersesByChapter = "seenVersesByChapter"
    static let chapterCompletionDates = "chapterCompletionDates"
    static let readingTimeContributionsV2 = "readingTimeContributionsV2"
    static let chapterResetDates = "chapterResetDates"
    static let seenVersesUpdatedAt = "seenVersesUpdatedAt"
    static let readingHistoryArchiveV1 = "readingHistoryArchiveV1"
    static let readingLedgerPublishedV1 = "readingLedgerPublishedV1"
    static let timeLedgerPublishedV1 = "timeLedgerPublishedV1"
    static let statsInstallationID = "readingStatsInstallationID"
    static let statsInstallationVendorID = "readingStatsInstallationVendorID"
    static let didMigrateDailyKeysToLocal = "didMigrateDailyKeysToLocal"

    // Days read and prayed (`ActivityDayStore`), synced. The keys above them hold the time
    // older versions counted; they're only read, to bring that history in as days.
    static let readingDaysV1 = "readingDaysV1"
    static let prayerDaysV1 = "prayerDaysV1"
    /// This device only: today's time so far, until it reaches a minute and the day counts.
    static let readingDayProgressV1 = "readingDayProgressV1"
    static let prayerDayProgressV1 = "prayerDayProgressV1"
    /// This device only: whether this device's own time history has been brought in as days.
    static let didImportLocalStatsHistoryV1 = "didImportLocalStatsHistoryV1"
    /// This device only: set when that import found history, so the update's one-time note
    /// about days instead of minutes shows once (`StatsChangeNotice`). New installs never see it.
    static let statsChangeNoticePendingV1 = "statsChangeNoticePendingV1"

    // Today challenges
    static let todayChallengesSnapshotV1 = "todayChallengesSnapshotV1"
    static let todayChallengesSnapshotV2 = "todayChallengesSnapshotV2"
    static let todayChallengesHistoryV1 = "todayChallengesHistoryV1"

    // Statistics ledger
    static let gameStatsLedgerOwnPayloadV1 = "gameStatsLedgerOwnPayload_v1"
    static let gameStatsLedgerOwnInstallationV1 = "gameStatsLedgerOwnInstallation_v1"
    static let gameStatsLedgerSnapshotV1 = "gameStatsLedgerSnapshot_v1"
    /// When this device last saw each other installation's game ledger change.
    static let gameStatsLedgerActivityV1 = "gameStatsLedgerActivity_v1"
    static let gameStatsResetEpoch = "gameStatsResetEpoch"
    static let gameStatsLastSeenResetEpoch = "gameStatsLastSeenResetEpoch"
    static let gameStatsLedgerInstallationID = "gameStatsLedgerInstallationID"
    static let gameStatsLedgerInstallationVendorID = "gameStatsLedgerInstallationVendorID"

    // Home
    static let homeCardOrder = "homeCardOrder"
    static let homeCardHidden = "homeCardHidden"
    static let homeQuickSearchVisible = "homeQuickSearchVisible"
    static let homeCustomizeButtonVisible = "homeCustomizeButtonVisible"
    static let homeSavedVersePinID = "homeSavedVersePinID"
    static let homeSavedVersePinDay = "homeSavedVersePinDay"
    /// Set once the Welcome card has handed its place on Home to Daily Steps, so it only does so once.
    static let homeDailyStepsHandoffDone = "homeDailyStepsHandoffDone"
    static let streakCelebratedMilestone = "streakCelebratedMilestone"
    static let readingPlansNewTipDismissed = "readingPlansNewTipDismissed"
    static let focusLiveActivitiesHintDismissed = "focusLiveActivitiesHintDismissed"

    // Explore the App (this device only; not synced)
    /// The Explore topics this device has used, comma-separated, for their checkmarks.
    static let exploreTriedTopics = "exploreTriedTopics"
    /// The features whose "Add to Home?" question has been answered, comma-separated.
    static let exploreHomeCardAsked = "exploreHomeCardAsked"

    // Notes
    static let notesTabSortField = "notesTabSortField"
    static let notesTabSortAscending = "notesTabSortAscending"
    static let notesTabListColumnFraction = "notesTabListColumnFraction"

    // Stats
    static let statsSelectedGame = "statsSelectedGame"

    // Prayer Timer
    static let prayerTimerActiveKind = "prayerTimerActiveKind"
    static let prayerTimerRunning = "prayerTimerRunning"
    static let prayerTimerPaused = "prayerTimerPaused"
    static let prayerTimerStartDate = "prayerTimerStartDate"
    static let prayerTimerEndDate = "prayerTimerEndDate"
    static let prayerTimerTotalSeconds = "prayerTimerTotalSeconds"
    static let prayerTimerRemainingWhenPaused = "prayerTimerRemainingWhenPaused"
    /// The verse about prayer shown while the current (or last) prayer timer runs.
    static let prayerTimerVerseReference = "prayerTimerVerseReference"
    static let prayerSessionSeconds = "prayerSessionSeconds"
    static let prayerSegmentStartDate = "prayerSegmentStartDate"

    // Prayer List
    /// The last "Pray through" choice (`PrayThroughSelection`, JSON), reused by the timer presets.
    static let prayThroughSelection = "prayThroughSelection"
    /// The timer length Begin on the Home card uses: what the last guided setup chose, in
    /// minutes, or 0 to begin without a timer.
    static let guidedBeginMinutes = "guidedBeginMinutes"
    /// Whether the prayer screen hides the countdown, showing only the timer icon.
    static let prayerSessionHidesTimer = "prayerSessionHidesTimer"
    /// This device only: how many times the prayer screen's arrow has bounced on the welcome
    /// page to show that the pages scroll. It stops after a few.
    static let prayerSessionArrowHintCount = "prayerSessionArrowHintCount"
    /// Whether the timer presets and the Today challenge open the prayer screen. On by default;
    /// it only applies once there are prayer topics.
    static let guidedPrayerPresets = "guidedPrayerPresets"
    /// Whether a guided prayer has a quiet "Be Still" page before the closing. On by default;
    /// synced like the other guided prayer choices.
    static let prayerSessionTimeToListen = "prayerSessionTimeToListen"

    // Debug
    static let debugForcedStoreMode = "debugForcedStoreMode"
    /// Logs how scripture references in notes are detected and linked.
    static let linkifyDebugEnabled = "linkifyDebugEnabled"
}
