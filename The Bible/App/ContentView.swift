//
//  ContentView.swift
//  The Bible
//
//  Shows the Books list on launch.
//

import CoreData
import SwiftData
import SwiftUI
import UIKit
import UserNotifications

// Tab reselection lives in TabReselection.swift, game time in GamePlayTimeSession.swift,
// and widget/custom URL parsing in AppDeepLink.swift.
struct ContentView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.modelContext) var modelContext
    @Environment(\.persistenceStoreMode) private var persistenceStoreMode
    // Separate coordinators per tab to avoid path leakage/corruption
    @State var homeCoordinator = NavigationCoordinator()
    @State var bibleCoordinator = NavigationCoordinator()
    var bibleStore = BibleStore.shared
    @State var prayerPath = NavigationPath()
    @State var gamesPath = NavigationPath()
    /// A WORD puzzle opened from a friend's link. It plays over the app, apart from the Games
    /// tab, so it counts toward no game stats, not even game time.
    @State var wordChallenge: WordChallenge?
    /// Prayer requests someone sent, waiting to be added.
    @State var receivedPrayerRequests: ReceivedPrayerRequests?
    @State var prayerRequestsReadError: String?
    @State var morePath: [MoreDestination] = []
    @State var prayerSessions = PrayerSessionPresenter.shared
    @State private var prayerLaunchRequests = GuidedPrayerLaunchRequests.shared

    @State var selectedTab: AppTab = .home
    @State var tabViewRecoveryID = 0
    @State var bibleSearchRequestID: Int = 0
    @State var bibleStudyRequestID: Int = 0
    @State var bibleStudyDestination: AppRouter.StudyDestination?
    /// A plan screen for the iPad Bible tab to show, from a Study page.
    @State var biblePlanRequest: BibleSplitView.PlanRequest?
    @State var launchBibleLocation: BibleReaderLocation?
    
    @AppStorage(AppStorageKey.colorSchemePreference) private var colorSchemePreferenceRaw: String = ColorSchemePreference.system.rawValue
    /// Settings > Games > Color-Blind Colors.
    @AppStorage(AppStorageKey.gameColorBlindMode) private var gameColorBlindMode = false
    
    // One-time cleanup flag for deprecated app time keys
    @AppStorage(AppStorageKey.didCleanupAppTimeKeys) var didCleanupAppTimeKeys: Bool = false
    // One-time cleanup for deprecated keepScreenOn setting
    @AppStorage(AppStorageKey.didCleanupKeepScreenOnKey) var didCleanupKeepScreenOnKey: Bool = false

    @Environment(\.scenePhase) var scenePhase

    // Game time is counted only while a game screen is open in the foreground.
    @State var gameTime = GamePlayTimeSession()

    private var preferredScheme: ColorScheme? { (ColorSchemePreference(rawValue: colorSchemePreferenceRaw) ?? .system).colorScheme }
    var usesWideLayout: Bool { horizontalSizeClass == .regular }

    // Track previous tab to detect leaving Games
    @State var previousTab: AppTab = .home
    @State var didOpenLaunchBible = false

    let router = AppRouter.shared
    /// The last router request performed, so none is handled twice.
    @State var handledRequestID: UUID?
    @State private var deduplicationTask: Task<Void, Never>?

    init() {
        let launchTab = LaunchTabPreference.currentDeviceSelection()
        _selectedTab = State(initialValue: launchTab)
        _previousTab = State(initialValue: launchTab)
    }
    
    var tabs: some View {
        TabView(selection: $selectedTab) {
            HomeTabView(path: $homeCoordinator.path, coordinator: homeCoordinator)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)

            if usesWideLayout {
                BibleSplitView(
                    searchRequestID: bibleSearchRequestID,
                    studyRequestID: bibleStudyRequestID,
                    studyDestination: bibleStudyDestination,
                    initialReaderLocation: launchBibleLocation,
                    planRequest: biblePlanRequest
                )
                    .toolbarVisibility(bibleTabBarVisibility, for: .tabBar)
                    .tabItem { Label("Bible", systemImage: "book") }
                    .tag(AppTab.bible)
            } else {
                NavigationStack(path: $bibleCoordinator.path) {
                    BooksView(books: bibleStore.books)
                        .appDestinations(coordinator: bibleCoordinator)
                }
                .environment(bibleCoordinator)
                .toolbarVisibility(bibleTabBarVisibility, for: .tabBar)
                .tabItem { Label("Bible", systemImage: "book") }
                .tag(AppTab.bible)
            }

            NavigationStack(path: $prayerPath) {
                PrayerListView()
            }
            .tabItem { Label("Prayer", systemImage: "hands.sparkles") }
            .tag(AppTab.prayer)

            NavigationStack(path: $gamesPath) {
                GamesView(path: $gamesPath)
            }
            .tabItem { Label("Games", systemImage: "gamecontroller") }
            .tag(AppTab.games)

            NavigationStack(path: $morePath) {
                MoreView()
            }
            .tabItem { Label("More", systemImage: "ellipsis.circle") }
            .tag(AppTab.more)
        }
        .id(tabViewRecoveryID)
        // On iPad, TabView renders the app's top-level navigation as a floating
        // top tab bar. Keep it visible while a nested searchable view focuses
        // its field and presents the keyboard.
        .toolbarVisibility(bibleTabBarVisibility, for: .tabBar)
        .background {
            TabReselectionObserver { tabIndex in
                guard let tab = AppTab(rawValue: tabIndex), tab == selectedTab else { return }
                handleTabReselection(tab)
            }
            // Lets study and game time stop counting while the app sits untouched.
            UserActivityCaptureView()
            // Keeps what's due in flashcards current for Daily Steps and the reminder.
            FlashcardReviewMonitor()
        }
    }

    /// Verse by Verse hides the tab bar and status bar with its controls, only while the Bible
    /// tab is showing, so no other tab is left without them.
    private var hidesBarsForVerseByVerse: Bool {
        VerseByVerseTabBar.shared.isHidden && selectedTab == .bible
    }

    private var bibleTabBarVisibility: Visibility {
        hidesBarsForVerseByVerse ? .hidden : .visible
    }

    var body: some View {
        tabs
        .statusBarHidden(hidesBarsForVerseByVerse)
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                StoreFallbackBanner(mode: persistenceStoreMode)
                // The running timer stays in view on every tab; tapping it opens the full timer.
                AppPrayerTimerBanner(isWide: usesWideLayout)
            }
            .animation(.snappy, value: PrayerTimerController.shared.isRunning)
        }
        .modifier(AppPrayerTimerPresentations())
        .modifier(GuidedPrayerWidgetSync())
        // Once after the update that counts days instead of minutes, when nothing covers the app.
        .modifier(StatsChangeNotice(canShow: prayerSessions.activeSession == nil
            && prayerSessions.setupRequest == nil && wordChallenge == nil && receivedPrayerRequests == nil))
        // Behind a closing Prepare to Pray sheet, so the screen under it isn't seen before the
        // prayer screen opens.
        .overlay {
            if let handoff = prayerSessions.handoff {
                PrayerSceneBackground(scene: handoff.scene, time: handoff.timeOfDay)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
        .background(AppBackgroundView(tab: selectedTab.backgroundPage))
        // Show Me's intro for Verse by Verse, over everything else.
        .overlay { VerseByVerseShowMeIntro() }
        // Apply your preferred color scheme even on the Settings tab so it updates in place.
        .preferredColorScheme(preferredScheme)
        .onAppear { handleAppear() }
        .onChange(of: selectedTab) { oldValue, newValue in
            handleSelectedTabChange(from: oldValue, to: newValue)
        }
        .onOpenURL { url in handleOpenURL(url) }
        // The Start Prayer control's intent, which may arrive before this view is on screen.
        .onChange(of: prayerLaunchRequests.pending, initial: true) { _, launch in
            guard let launch else { return }
            prayerLaunchRequests.pending = nil
            handleGuidedPrayerLaunch(launch)
        }
        // Every app-wide navigation request is performed here.
        .onChange(of: router.latest) { _, request in
            if let request { handle(request) }
        }
        .onChange(of: scenePhase) { _, newValue in
            handleScenePhaseChange(newValue)
        }
        // Notes lives in More, so time there is tracked from More's stack.
        .onChange(of: morePath) { _, _ in
            updateMindfulMinutesTracking()
        }
        .onChange(of: gamesPath) { _, _ in
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        }
        .onChange(of: wordChallenge) { _, _ in
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        }
        .fullScreenCover(item: $wordChallenge) { challenge in
            NavigationStack {
                WordleView(challenge: challenge)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { wordChallenge = nil }
                        }
                    }
            }
        }
        // The prayer screen covers the whole app, wherever it was started.
        .fullScreenCover(item: $prayerSessions.activeSession) { plan in
            PrayerSessionView(plan: plan)
        }
        // A prayer reminder with nothing to pray through today opens setup instead.
        .sheet(item: $prayerSessions.setupRequest, onDismiss: {
            PrayerSessionPresenter.shared.presentQueued()
        }) { request in
            PrayerTimerSetupView(fixedMode: .guided, initialMinutes: request.minutes) { choice in
                PrayerSessionLauncher.startFromSetup(choice, context: modelContext)
            }
            .presentationDetents([.large])
        }
        // Prayer requests someone sent: choose which to add, and to which list.
        .sheet(item: $receivedPrayerRequests) { received in
            NavigationStack {
                PrayerImportView(shared: received.shared)
            }
        }
        .alert(
            "Can’t Open Prayer Requests",
            isPresented: Binding(get: { prayerRequestsReadError != nil }, set: { if !$0 { prayerRequestsReadError = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(prayerRequestsReadError ?? "")
        }
        // CloudKit imports can deliver a favorite or note for a verse that already has
        // one from this device; resolve those duplicates after each import settles.
        .onNotification(.NSPersistentStoreRemoteChange) {
            scheduleDeduplication()
        }
        // Every game, and every sheet above, reads its right and wrong colors from this.
        .environment(\.gameColorBlindMode, gameColorBlindMode)
    }

    /// Runs the deduplicator 2 seconds after the last remote change in a burst.
    private func scheduleDeduplication() {
        deduplicationTask?.cancel()
        deduplicationTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            SwiftDataDeduplicator.run(in: modelContext)
            await SavedConnectionTakeawayMigration.run(in: modelContext)
        }
    }
}

private struct HomeTabView: View {
    @Binding var path: [Route]
    let coordinator: NavigationCoordinator

    var body: some View {
        NavigationStack(path: $path) {
            HomeView()
                .appDestinations(coordinator: coordinator)
        }
        .environment(coordinator)
    }
}

#Preview {
    ContentView()
}

/// Prayer requests opened from a file, for the sheet that adds them.
struct ReceivedPrayerRequests: Identifiable {
    let id = UUID()
    let shared: SharedPrayerRequests
}
