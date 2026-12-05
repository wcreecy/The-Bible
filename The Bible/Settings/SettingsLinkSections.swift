import SwiftUI
import UserNotifications

struct SettingsAppLinksSection: View {
    @AppStorage(AppStorageKey.colorSchemePreference) private var colorSchemePreferenceRaw = ColorSchemePreference.system.rawValue
    @AppStorage(LaunchTabPreference.defaultsKey) private var launchTabRaw = LaunchTabPreference.home.rawValue
    @State private var homeVisibleCardCount = 0
    @State private var homeHiddenCardCount = 0

    var body: some View {
        Section {
            NavigationLink {
                SettingsAppearanceDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Appearance",
                    subtitle: appearanceSummary,
                    systemImage: "paintbrush"
                )
            }

            NavigationLink {
                SettingsHomeLayoutSection()
            } label: {
                SettingsNavigationRow(
                    title: "Home Layout",
                    subtitle: homeLayoutSummary,
                    systemImage: "rectangle.grid.1x2"
                )
            }

            NavigationLink {
                SettingsLaunchTabDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Launch Page",
                    subtitle: launchPageSummary,
                    systemImage: "rectangle.on.rectangle"
                )
            }

            ContextualTipsToggle()
        } header: {
            Text("App")
        } footer: {
            Text("Tips appear near features such as favorites, reader gestures, verse actions, stats, widgets, timers, Health, and Home customization.")
        }
        .onAppear(perform: updateHomeLayoutSummary)
        .onReceive(NotificationCenter.default.publisher(for: .homeLayoutChanged)) { _ in
            updateHomeLayoutSummary()
        }
    }

    private var homeLayoutSummary: LocalizedStringResource {
        LocalizedStringResource(
            "\(homeVisibleCardCount) cards shown · \(homeHiddenCardCount) hidden",
            comment: "Home Layout summary; the values are the number of visible and hidden Home cards."
        )
    }

    private func updateHomeLayoutSummary() {
        let layout = HomeLayoutStore().load()
        homeVisibleCardCount = layout.order.count - layout.hidden.count
        homeHiddenCardCount = layout.hidden.count
    }

    private var appearanceSummary: LocalizedStringResource {
        switch ColorSchemePreference(rawValue: colorSchemePreferenceRaw) ?? .system {
        case .system: "System appearance"
        case .light: "Light appearance"
        case .dark: "Dark appearance"
        }
    }

    private var launchPageSummary: LocalizedStringResource {
        switch LaunchTabPreference(rawValue: launchTabRaw) ?? .home {
        case .home: "Opens to Home"
        case .bible: "Opens to Bible"
        case .prayer: "Opens to Prayer"
        case .games: "Opens to Games"
        }
    }
}

/// Turns tips on or off; turning them back on brings back every dismissed tip. Shown in the App section and in Settings search results.
struct ContextualTipsToggle: View {
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false

    var body: some View {
        Toggle(isOn: $contextualTipsEnabled) {
            // Laid out like the navigation rows; a toggle doesn't pick up the list's label style.
            SettingsNavigationRow(
                title: "Tips",
                subtitle: "Helpful hints as you explore. Turn off and back on to see every tip again.",
                systemImage: "lightbulb"
            )
        }
        .accessibilityIdentifier("contextualTipsToggle")
        .onChange(of: contextualTipsEnabled) { _, isEnabled in
            // Turning tips on brings back the ones already dismissed.
            AppTips.setEnabled(isEnabled)
        }
    }
}

struct SettingsBibleLinksSection: View {
    @AppStorage(ReaderDisplaySettings.showsReadProgressKey) private var showsReadProgress = false
    @AppStorage(AppStorageKey.focusReadingEnabled) private var focusReadingEnabled = false
    @AppStorage(AppStorageKey.dailyGoalMinutes) private var dailyGoalMinutes = 30
    @AppStorage(AppStorageKey.verseOfDayScope) private var verseScopeRaw = "whole"

    var body: some View {
        Section("Bible & Reading") {
            NavigationLink {
                SettingsBibleReaderDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Bible Reader",
                    subtitle: bibleReaderSummary,
                    systemImage: "book"
                )
            }

            NavigationLink {
                SettingsDailyGoalDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Daily Goal",
                    subtitle: LocalizedStringResource(
                        "\(dailyGoalMinutes) minutes of reading per day",
                        comment: "Daily Goal summary; the value is the configured number of reading minutes."
                    ),
                    systemImage: "target"
                )
            }

            NavigationLink {
                SettingsVerseOfTheDayDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Verse of the Day",
                    subtitle: verseOfTheDaySummary,
                    systemImage: "book.pages"
                )
            }
        }
    }

    private var bibleReaderSummary: LocalizedStringResource {
        if focusReadingEnabled {
            "Opens verse by verse"
        } else if showsReadProgress {
            "Reading progress on"
        } else {
            "Standard reading view"
        }
    }

    private var verseOfTheDaySummary: LocalizedStringResource {
        switch verseScopeRaw {
        case "old": "Old Testament"
        case "new": "New Testament"
        case "book": "A selected book"
        case "favorites": "Saved favorite verses"
        default: "Whole Bible"
        }
    }
}

struct SettingsPrayerLinksSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKey.timerSoundSelection) private var timerSoundSelection = TimerSound.default.rawValue
    @AppStorage(AppStorageKey.liveActivitiesEnabled) private var liveActivitiesEnabled = true
    @AppStorage(AppStorageKey.healthKitMindfulMinutesEnabled) private var mindfulMinutesEnabled = false
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false
    @AppStorage(AppStorageKey.namesPrayerRemindersInNotifications) private var namesReminders = false
    @State private var timerAlarmsAllowed = false

    private var reminderStore: PrayerReminderStore { .shared }

    var body: some View {
        Section("Prayer") {
            NavigationLink {
                SettingsTimerDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Prayer & Study",
                    verbatimSubtitle: prayerTimerSummary,
                    systemImage: "timer"
                )
            }

            NavigationLink {
                PrayerRemindersView()
            } label: {
                SettingsNavigationRow(
                    title: "Prayer Reminders",
                    subtitle: prayerRemindersSummary,
                    systemImage: "bell"
                )
            }
            .accessibilityIdentifier("prayerRemindersLink")

            NavigationLink {
                SettingsPrayerPrivacyDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Prayer Privacy",
                    subtitle: prayerPrivacySummary,
                    systemImage: "eye.slash"
                )
            }
            .accessibilityIdentifier("prayerPrivacyLink")
        }
        .task {
            timerAlarmsAllowed = PrayerTimerAlarmScheduler.authorizationStatus() == .authorized
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            timerAlarmsAllowed = PrayerTimerAlarmScheduler.authorizationStatus() == .authorized
        }
    }

    /// The sound, then whichever of alarms, Live Activities, and Mindful Minutes are on,
    /// e.g. "Bell sound · Alarms · Live Activities".
    private var prayerTimerSummary: String {
        let sound = TimerSound(rawValue: timerSoundSelection) ?? .default
        var parts = [String(localized: "\(sound.title) sound", comment: "Timer summary; the value is the timer sound's name.")]
        if timerAlarmsAllowed { parts.append(String(localized: "Alarms")) }
        if liveActivitiesEnabled { parts.append(String(localized: "Live Activities")) }
        if mindfulMinutesEnabled { parts.append(String(localized: "Mindful Minutes")) }
        return parts.joined(separator: " · ")
    }

    private var prayerRemindersSummary: LocalizedStringResource {
        switch reminderStore.enabledCount {
        case 0: "No reminders on"
        case 1: "1 reminder on"
        case let count: LocalizedStringResource(
            "\(count) reminders on",
            comment: "Prayer Reminders summary; the value is how many reminders are turned on."
        )
        }
    }

    private var prayerPrivacySummary: LocalizedStringResource {
        switch (showsTitles, namesReminders) {
        case (false, false): "Request titles and reminder names hidden"
        case (true, false): "Request titles shown on Home & widgets"
        case (false, true): "Reminder names shown in notifications"
        case (true, true): "Request titles and reminder names shown"
        }
    }
}

struct SettingsReadingProgressSection: View {
    @AppStorage(ReaderDisplaySettings.showsVerseMarkersKey) private var showsVerseMarkers = true
    @AppStorage(ReaderDisplaySettings.showsBookmarkMarkersKey) private var showsBookmarkMarkers = true
    @AppStorage(ReaderDisplaySettings.showsPinnedVerseMarkerKey) private var showsPinnedVerseMarker = true
    @AppStorage(ReaderDisplaySettings.showsFavoriteMarkersKey) private var showsFavoriteMarkers = true
    @AppStorage(ReaderDisplaySettings.showsNoteMarkersKey) private var showsNoteMarkers = true
    @AppStorage(ReaderDisplaySettings.showsCrossReferenceMarkersKey) private var showsCrossReferenceMarkers = true
    @AppStorage(ReaderDisplaySettings.showsReadProgressKey) private var showsReadProgress = false
    @AppStorage(AppStorageKey.focusReadingEnabled) private var focusReadingEnabled = false
    @AppStorage(RedLetterText.suppliedWordsInItalicsKey) private var italicizesSuppliedWords = false

    var body: some View {
        Section {
            TranslationSettingsPicker()

            SettingsVerseMarkersCard(
                showsVerseMarkers: $showsVerseMarkers,
                showsBookmarkMarkers: $showsBookmarkMarkers,
                showsPinnedVerseMarker: $showsPinnedVerseMarker,
                showsFavoriteMarkers: $showsFavoriteMarkers,
                showsNoteMarkers: $showsNoteMarkers,
                showsCrossReferenceMarkers: $showsCrossReferenceMarkers
            )

            Toggle(isOn: $showsReadProgress) {
                SettingsNavigationRow(
                    title: "Read Progress",
                    subtitle: "Mark verses you've read with a faint edge",
                    systemImage: "checkmark.circle"
                )
            }
            .accessibilityIdentifier("readVerseCheckmarksToggle")

            // Also on the chapter screen and in the reader's menu; all three share the setting.
            Toggle(isOn: $focusReadingEnabled) {
                SettingsNavigationRow(
                    title: "Always Open Verse by Verse",
                    subtitle: "Start the reader one verse at a time",
                    systemImage: "arrow.up.left.and.arrow.down.right"
                )
            }
            .accessibilityIdentifier("focusReadingToggle")

            Toggle(isOn: $italicizesSuppliedWords) {
                SettingsNavigationRow(
                    title: "Supplied Words in Italics",
                    subtitle: "Italicize words the KJV translators added for clarity (KJV only)",
                    systemImage: "italic"
                )
            }
            .accessibilityIdentifier("suppliedWordsItalicsToggle")
        } header: {
            // Not "Bible Reader", which the page's title already says.
            Text("Reading View")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Choose which bookmark, pinned verse, favorite, note, and Scripture connection icons appear beside each verse reference. Tap a note or Scripture connection icon to open it; tap any other icon for that verse's actions.")
                Text("Read progress reflects your reading statistics and disappears when they are reset.")
                Text("Printed King James Bibles set supplied words in italics, such as “ye *are* the branches.”")
            }
        }
    }
}

struct SettingsVerseMarkersCard: View {
    @Binding private var showsVerseMarkers: Bool
    @Binding private var showsBookmarkMarkers: Bool
    @Binding private var showsPinnedVerseMarker: Bool
    @Binding private var showsFavoriteMarkers: Bool
    @Binding private var showsNoteMarkers: Bool
    @Binding private var showsCrossReferenceMarkers: Bool

    init(
        showsVerseMarkers: Binding<Bool>,
        showsBookmarkMarkers: Binding<Bool>,
        showsPinnedVerseMarker: Binding<Bool>,
        showsFavoriteMarkers: Binding<Bool>,
        showsNoteMarkers: Binding<Bool>,
        showsCrossReferenceMarkers: Binding<Bool>
    ) {
        _showsVerseMarkers = showsVerseMarkers
        _showsBookmarkMarkers = showsBookmarkMarkers
        _showsPinnedVerseMarker = showsPinnedVerseMarker
        _showsFavoriteMarkers = showsFavoriteMarkers
        _showsNoteMarkers = showsNoteMarkers
        _showsCrossReferenceMarkers = showsCrossReferenceMarkers
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $showsVerseMarkers) {
                SettingsNavigationRow(
                    title: "Verse Markers",
                    subtitle: "Show your bookmark, pinned verse, favorites, notes, and Scripture connections beside each reference",
                    systemImage: "bookmark"
                )
            }
            .accessibilityIdentifier("verseMarkersToggle")

            Divider()
                .padding(.leading, 36)

            // Each toggle shows its marker as it looks in the reader, so this list doubles as
            // the legend for those icons.
            VStack(spacing: 10) {
                Toggle(isOn: $showsBookmarkMarkers) {
                    markerLabel("Bookmark", systemImage: "bookmark.fill", color: .bookmarkTint)
                }
                .accessibilityIdentifier("bookmarkMarkerToggle")

                Toggle(isOn: $showsPinnedVerseMarker) {
                    markerLabel("Pinned Verse", systemImage: "widget.small", color: .orange)
                }
                .accessibilityIdentifier("pinnedVerseMarkerToggle")

                Toggle(isOn: $showsFavoriteMarkers) {
                    markerLabel("Favorites", systemImage: "heart.fill", color: .red)
                }
                .accessibilityIdentifier("favoriteMarkerToggle")

                Toggle(isOn: $showsNoteMarkers) {
                    markerLabel("Notes", systemImage: "note.text", color: .blue)
                }
                .accessibilityIdentifier("noteMarkerToggle")

                Toggle(isOn: $showsCrossReferenceMarkers) {
                    markerLabel("Scripture Connections", systemImage: "arrow.triangle.branch", color: .accentColor)
                }
                .accessibilityIdentifier("crossReferenceMarkerToggle")
            }
            .padding(.leading, 36)
            .disabled(!showsVerseMarkers)
        }
        .padding(.vertical, 4)
    }

    private func markerLabel(_ title: LocalizedStringKey, systemImage: String, color: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
                .opacity(showsVerseMarkers ? 1 : 0.4)
        }
    }
}

struct SettingsNotificationsAndPermissionsSection: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKey.verseOfDayRefreshNotificationsEnabled) private var verseNotificationsEnabled = false
    @AppStorage(StreakReminderScheduler.enabledKey) private var streakNotificationsEnabled = false
    @State private var notificationsDenied = false
    @State private var timerAlarmsAllowed = false

    private var prayerRemindersEnabled: Bool { PrayerReminderStore.shared.enabledCount > 0 }

    var body: some View {
        Section("Notifications & Access") {
            NavigationLink {
                SettingsNotificationsDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Notifications",
                    subtitle: notificationSummary,
                    systemImage: "bell.badge"
                )
            }
            .accessibilityIdentifier("notificationsSettingsLink")

            NavigationLink {
                SettingsPermissionsDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Permissions",
                    subtitle: "Notifications and photo access",
                    systemImage: "hand.raised"
                )
            }
        }
        .task {
            await updateAccessStatus()
        }
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else { return }
            Task {
                await updateAccessStatus()
            }
        }
    }

    private var notificationSummary: LocalizedStringResource {
        let remindersOn = verseNotificationsEnabled || streakNotificationsEnabled || prayerRemindersEnabled
        // Reminders can't be delivered while notifications are denied, so say that instead of a
        // count. Timer alarms use AlarmKit, which doesn't need notification access.
        if notificationsDenied && remindersOn {
            return "Notifications are off in iOS Settings"
        }
        let enabledCount = [verseNotificationsEnabled, streakNotificationsEnabled, prayerRemindersEnabled, timerAlarmsAllowed]
            .filter { $0 }
            .count
        switch enabledCount {
        case 0: return "No alerts on"
        case 1: return "1 alert on"
        default: return LocalizedStringResource(
            "\(enabledCount) alerts on",
            comment: "Notifications summary; the value is how many of Verse of the Day, streak reminder, prayer reminders, and timer alarms are on."
        )
        }
    }

    private func updateAccessStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsDenied = settings.authorizationStatus == .denied
        timerAlarmsAllowed = PrayerTimerAlarmScheduler.authorizationStatus() == .authorized
    }
}

struct SettingsDataManagementLinksSection: View {
    @Environment(CloudKitManager.self) private var cloudKitManager
    @Environment(\.persistenceStoreMode) private var persistenceStoreMode
    @State private var lastSyncActivity: Date?

    var body: some View {
        Section("Data & Privacy") {
            NavigationLink {
                SettingsiCloudDetailView()
            } label: {
                // Re-rendered each minute so "Synced 5 min ago" stays true while the page is open.
                TimelineView(.everyMinute) { context in
                    SettingsNavigationRow(
                        title: "iCloud Sync",
                        subtitle: iCloudSubtitle(now: context.date),
                        systemImage: "icloud"
                    )
                }
            }

            NavigationLink {
                SettingsBackupView()
            } label: {
                SettingsNavigationRow(
                    title: "Back Up & Restore",
                    subtitle: "Save your notes, prayer list, and more to a file",
                    systemImage: "externaldrive"
                )
            }
            .accessibilityIdentifier("backupSettingsLink")

            // Last, and neutral: the destructive buttons (and their hold to confirm) are on the detail page.
            NavigationLink {
                SettingsDeleteDataDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Delete Data",
                    subtitle: "Choose what to delete, or delete everything",
                    systemImage: "trash"
                )
            }

            if let url = URL(string: "https://medium.com/@williamcreecy/privacy-policy-a46d78662bb7") {
                SettingsExternalLinkRow(
                    url: url,
                    title: "Privacy Policy",
                    subtitle: "How the app handles your data",
                    systemImage: "lock.shield"
                )
                .accessibilityIdentifier("privacyPolicyLink")
            }
        }
        .task {
            updateLastSyncActivity()
            for await _ in NotificationCenter.default.notifications(
                named: UserDefaults.didChangeNotification
            ) {
                updateLastSyncActivity()
            }
        }
    }

    private func iCloudSubtitle(now: Date) -> LocalizedStringResource {
        // A fallback store means nothing syncs, even if the iCloud account is fine.
        if persistenceStoreMode != .cloudKit {
            return "Not syncing on this device"
        }
        switch cloudKitManager.accountState {
        case .available:
            guard let lastSyncActivity else { return "Available · No sync activity yet" }
            let elapsed = lastSyncActivity.formatted(.relative(presentation: .named, unitsStyle: .abbreviated))
            return LocalizedStringResource(
                "Available · Synced \(elapsed)",
                comment: "iCloud Sync summary; the value is a relative time such as “5 min. ago” or “yesterday”."
            )
        case .noAccount:
            return "No iCloud account"
        case .restricted:
            return "iCloud restricted"
        case .couldNotDetermine:
            return "iCloud unavailable"
        case .unknown:
            return "Checking iCloud status"
        }
    }

    private func updateLastSyncActivity() {
        let coordinator = iCloudSyncCoordinator.shared
        lastSyncActivity = [coordinator.lastPushDate, coordinator.lastMergeDate]
            .compactMap { $0 }
            .max()
    }
}
