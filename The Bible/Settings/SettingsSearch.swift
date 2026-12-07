import SwiftUI

/// Everything Settings search can find: each settings page, described by the settings it holds,
/// plus the Tips switch, which lives directly on the Settings page.
enum SettingsSearchItem: CaseIterable, Identifiable {
    case appearance
    case homeLayout
    case launchPage
    case contextualTips
    case bibleReader
    case dailyGoal
    case verseOfTheDay
    case prayerTimer
    case prayerReminders
    case prayerPrivacy
    case games
    case notifications
    case permissions
    case iCloud
    case resetData
    case feedback
    case acknowledgements

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .appearance: "Appearance"
        case .homeLayout: "Home Layout"
        case .launchPage: "Launch Page"
        case .contextualTips: "Tips"
        case .bibleReader: "Bible Reader"
        case .dailyGoal: "Daily Goal"
        case .verseOfTheDay: "Verse of the Day"
        case .prayerTimer: "Prayer Timer"
        case .prayerReminders: "Prayer Reminders"
        case .prayerPrivacy: "Prayer Privacy"
        case .games: "Games"
        case .notifications: "Notifications"
        case .permissions: "Permissions"
        case .iCloud: "iCloud Sync"
        case .resetData: "Delete Data"
        case .feedback: "Share Feedback"
        case .acknowledgements: "Acknowledgements"
        }
    }

    var systemImage: String {
        switch self {
        case .appearance: "paintbrush"
        case .homeLayout: "rectangle.grid.1x2"
        case .launchPage: "rectangle.on.rectangle"
        case .contextualTips: "lightbulb"
        case .bibleReader: "book"
        case .dailyGoal: "target"
        case .verseOfTheDay: "book.pages"
        case .prayerTimer: "timer"
        case .prayerReminders: "bell"
        case .prayerPrivacy: "eye.slash"
        case .games: "gamecontroller"
        case .notifications: "bell.badge"
        case .permissions: "hand.raised"
        case .iCloud: "icloud"
        case .resetData: "trash"
        case .feedback: "envelope"
        case .acknowledgements: "heart.text.square"
        }
    }

    /// The settings on the page, in the words people are likely to search for.
    /// The first few also serve as the result's subtitle when only the title matches.
    var keywords: [LocalizedStringResource] {
        switch self {
        case .appearance:
            ["Light", "Dark", "System", "Background", "Photo Background", "Theme", "Color"]
        case .homeLayout:
            ["Home Cards", "Reorder", "Hide Cards", "Columns", "Favorite Layout", "Dashboard"]
        case .launchPage:
            ["Start Page", "Opening Tab", "Home", "Bible", "Prayer", "Prayer List", "Games"]
        case .contextualTips:
            ["Hints", "Help", "Contextual Tips", "Reset Tips"]
        case .bibleReader:
            ["Translation", "Verse Markers", "Bookmark", "Pinned Verse", "Favorites", "Notes", "Scripture Connections", "Cross-References", "Read Progress", "Verse by Verse", "Focus Mode", "Supplied Words", "Italics", "KJV"]
        case .dailyGoal:
            ["Reading Minutes", "Streak", "Streak Reminder", "Goal"]
        case .verseOfTheDay:
            ["Old Testament", "New Testament", "Book", "Favorites", "Auto-Refresh", "Refresh Times", "Verse Notifications"]
        case .prayerTimer:
            ["Timer Sound", "Time to Listen", "Alarms", "Live Activities", "Mindful Minutes", "Health", "Guided Prayer", "Be Still"]
        case .prayerReminders:
            ["Reminders", "Guided Prayer", "Schedule", "Prayer Time"]
        case .prayerPrivacy:
            ["Lock", "Require Face ID", "Face ID", "Touch ID", "Passcode", "Request Titles", "Widgets"]
        case .games:
            ["Color-Blind Colors", "Colorblind", "Keyboard Layout", "QWERTY", "A–Z", "WORD", "Hard Mode"]
        case .notifications:
            ["Alerts", "Verse of the Day", "Streak Reminder", "Reading Plan Reminder", "Prayer Reminders", "Timer Alarms"]
        case .permissions:
            ["Photos", "Photo Access", "Notification Access"]
        case .iCloud:
            ["Sync", "CloudKit", "Stats Sync", "Devices", "Backup"]
        case .resetData:
            ["Reset Data", "Reset Statistics", "Erase", "Delete All Data", "Notes", "Highlights", "Favorites", "Bookmarks", "Prayer List", "Reading Stats", "Reading Data", "Reading Plans", "Prayer Time", "Study Time", "Game Stats", "Game Data", "Delete All Stats", "Stats", "Recent Searches", "Clear"]
        case .feedback:
            ["Contact", "Report a Problem", "Bug", "Suggestion", "Email"]
        case .acknowledgements:
            ["Credits", "Licenses", "OpenBible", "STEPBible", "Bible Translations", "Version"]
        }
    }

    @ViewBuilder
    var destination: some View {
        switch self {
        case .appearance: SettingsAppearanceDetailView()
        case .homeLayout: SettingsHomeLayoutSection()
        case .launchPage: SettingsLaunchTabDetailView()
        case .contextualTips: EmptyView()
        case .bibleReader: SettingsBibleReaderDetailView()
        case .dailyGoal: SettingsDailyGoalDetailView()
        case .verseOfTheDay: SettingsVerseOfTheDayDetailView()
        case .prayerTimer: SettingsTimerDetailView()
        case .prayerReminders: PrayerRemindersView()
        case .prayerPrivacy: SettingsPrayerPrivacyDetailView()
        case .games: SettingsGamesDetailView()
        case .notifications: SettingsNotificationsDetailView()
        case .permissions: SettingsPermissionsDetailView()
        case .iCloud: SettingsiCloudDetailView()
        case .resetData: SettingsDeleteDataDetailView()
        case .feedback: FeedbackView()
        case .acknowledgements: AcknowledgementsView()
        }
    }

    /// The keywords to show under a result, or nil when the item doesn't match the query.
    /// A title match shows the page's first few settings; otherwise the matching ones.
    func matchingKeywords(for query: String) -> [String]? {
        let keywords = keywords.map { String(localized: $0) }
        if String(localized: title).localizedStandardContains(query) {
            return Array(keywords.prefix(4))
        }
        let matches = keywords.filter { $0.localizedStandardContains(query) }
        return matches.isEmpty ? nil : matches
    }
}

/// Settings search results: one row per matching page, opening that page.
struct SettingsSearchResults: View {
    let query: String

    private var results: [(item: SettingsSearchItem, keywords: [String])] {
        SettingsSearchItem.allCases.compactMap { item in
            item.matchingKeywords(for: query).map { (item, $0) }
        }
    }

    var body: some View {
        let results = results
        if results.isEmpty {
            ContentUnavailableView.search(text: query)
                .listRowBackground(Color.clear)
        } else {
            Section {
                ForEach(results, id: \.item) { result in
                    row(for: result.item, keywords: result.keywords)
                }
            }
        }
    }

    @ViewBuilder
    private func row(for item: SettingsSearchItem, keywords: [String]) -> some View {
        if item == .contextualTips {
            // A switch rather than a page, so it can be turned on right from the results.
            ContextualTipsToggle()
        } else {
            NavigationLink {
                item.destination
            } label: {
                SettingsNavigationRow(
                    title: item.title,
                    verbatimSubtitle: keywords.formatted(.list(type: .and, width: .narrow)),
                    systemImage: item.systemImage
                )
            }
        }
    }
}
