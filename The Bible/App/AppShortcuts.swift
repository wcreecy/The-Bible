import AppIntents

/// Opens one of the app's features. Used by the App Shortcuts below and available in the
/// Shortcuts app with any feature chosen.
struct OpenAppFeatureIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Feature"
    static let description = IntentDescription("Opens a feature of The Bible, such as your prayer list or where you left off reading.")
    static var supportedModes: IntentModes { .foreground }

    @Parameter(title: "Feature")
    var target: AppFeature

    init() {}

    init(target: AppFeature) {
        self.target = target
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        // Counts toward Siri & Shortcuts on Explore the App, as well as the feature itself.
        ExploreProgress.markTried(.shortcuts)
        AppFeatureLauncher.open(target)
        return .result()
    }
}

/// What Siri, Spotlight, and the Action button offer without any setup. At most 10 are
/// allowed. Phrases are what people say to Siri: add new ones freely, but renaming or
/// removing a shipped phrase breaks it for people who use it.
struct BibleAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenGuidedPrayerIntent(target: .session),
            phrases: [
                "Pray with \(.applicationName)",
                "Start guided prayer in \(.applicationName)"
            ],
            shortTitle: "Guided Prayer",
            systemImageName: "hands.sparkles.fill"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .continueReading),
            phrases: [
                "Continue reading in \(.applicationName)",
                "Resume reading \(.applicationName)"
            ],
            shortTitle: "Continue Reading",
            systemImageName: "bookmark"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .verseOfDay),
            phrases: [
                "Show the verse of the day in \(.applicationName)",
                "Today's verse in \(.applicationName)"
            ],
            shortTitle: "Verse of the Day",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .prayerList),
            phrases: [
                "Open my prayer list in \(.applicationName)",
                "Show my prayer requests in \(.applicationName)"
            ],
            shortTitle: "Prayer List",
            systemImageName: "hands.sparkles"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .readingPlans),
            phrases: [
                "Open my reading plan in \(.applicationName)",
                "Show today's reading in \(.applicationName)"
            ],
            shortTitle: "Reading Plan",
            systemImageName: "calendar.badge.checkmark"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .verseByVerse),
            phrases: [
                "Read verse by verse in \(.applicationName)"
            ],
            shortTitle: "Verse by Verse",
            systemImageName: "arrow.up.left.and.arrow.down.right"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .search),
            phrases: [
                "Search in \(.applicationName)"
            ],
            shortTitle: "Search",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: OpenAppFeatureIntent(target: .games),
            phrases: [
                "Play a game in \(.applicationName)",
                "Play Bible games in \(.applicationName)"
            ],
            shortTitle: "Games",
            systemImageName: "gamecontroller"
        )
    }
}
