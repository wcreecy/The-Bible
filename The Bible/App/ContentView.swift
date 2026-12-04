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
    @Environment(\.modelContext) private var modelContext
    @Environment(\.persistenceStoreMode) private var persistenceStoreMode
    // Separate coordinators per tab to avoid path leakage/corruption
    @State private var homeCoordinator = NavigationCoordinator()
    @State private var bibleCoordinator = NavigationCoordinator()
    private var bibleStore = BibleStore.shared
    @State private var notesPath = NavigationPath()
    @State private var gamesPath = NavigationPath()
    /// A WORD puzzle opened from a friend's link. It plays over the app, apart from the Games
    /// tab, so it counts toward no game stats, not even game time.
    @State private var wordChallenge: WordChallenge?
    /// Prayer requests someone sent, waiting to be added.
    @State private var receivedPrayerRequests: ReceivedPrayerRequests?
    @State private var prayerRequestsReadError: String?
    @State private var morePath: [MoreDestination] = []
    @State private var prayerSessions = PrayerSessionPresenter.shared
    @State private var prayerPrivacyLock = PrayerPrivacyLock.shared
    @State private var prayerLaunchRequests = GuidedPrayerLaunchRequests.shared

    @State private var selectedTab: AppTab = .home
    @State private var tabViewRecoveryID = 0
    @State private var bibleSearchRequestID: Int = 0
    @State private var bibleStudyRequestID: Int = 0
    @State private var bibleStudyDestination: AppRouter.StudyDestination?
    /// A plan screen for the iPad Bible tab to show, from a Study page.
    @State private var biblePlanRequest: BibleSplitView.PlanRequest?
    @State private var launchBibleLocation: BibleReaderLocation?
    
    @AppStorage(AppStorageKey.colorSchemePreference) private var colorSchemePreferenceRaw: String = ColorSchemePreference.system.rawValue
    /// Settings > Games > Color-Blind Colors.
    @AppStorage(AppStorageKey.gameColorBlindMode) private var gameColorBlindMode = false
    
    // One-time cleanup flag for deprecated app time keys
    @AppStorage(AppStorageKey.didCleanupAppTimeKeys) private var didCleanupAppTimeKeys: Bool = false
    // One-time cleanup for deprecated keepScreenOn setting
    @AppStorage(AppStorageKey.didCleanupKeepScreenOnKey) private var didCleanupKeepScreenOnKey: Bool = false

    @Environment(\.scenePhase) private var scenePhase

    // Game time is counted only while a game screen is open in the foreground.
    @State private var gameTime = GamePlayTimeSession()

    private var preferredScheme: ColorScheme? { (ColorSchemePreference(rawValue: colorSchemePreferenceRaw) ?? .system).colorScheme }
    private var usesWideLayout: Bool { horizontalSizeClass == .regular }

    // Track previous tab to detect leaving Games
    @State private var previousTab: AppTab = .home
    @State private var didOpenLaunchBible = false

    private let router = AppRouter.shared
    /// The last router request performed, so none is handled twice.
    @State private var handledRequestID: UUID?
    @State private var deduplicationTask: Task<Void, Never>?

    init() {
        let launchTab = LaunchTabPreference.currentDeviceSelection()
        _selectedTab = State(initialValue: launchTab)
        _previousTab = State(initialValue: launchTab)
    }
    
    private var tabs: some View {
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
                    .tabItem { Label("Bible", systemImage: "book") }
                    .tag(AppTab.bible)
            } else {
                NavigationStack(path: $bibleCoordinator.path) {
                    BooksView(books: bibleStore.books)
                        .appDestinations(coordinator: bibleCoordinator)
                }
                .environment(bibleCoordinator)
                .tabItem { Label("Bible", systemImage: "book") }
                .tag(AppTab.bible)
            }

            NavigationStack(path: $notesPath) {
                NotesView()
            }
            .tabItem { Label("Notes", systemImage: "highlighter") }
            .tag(AppTab.notes)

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
        .toolbarVisibility(.visible, for: .tabBar)
        .background {
            TabReselectionObserver { tabIndex in
                guard let tab = AppTab(rawValue: tabIndex), tab == selectedTab else { return }
                handleTabReselection(tab)
            }
            // Lets study and game time stop counting while the app sits untouched.
            UserActivityCaptureView()
        }
    }

    var body: some View {
        tabs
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
        // Behind a closing Prepare to Pray sheet, so the screen under it isn't seen before the
        // prayer screen opens.
        .overlay {
            if let handoff = prayerSessions.handoff {
                PrayerSceneBackground(scene: handoff.scene, time: handoff.timeOfDay)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
        .background(AppBackgroundView(tab: selectedTab))
        .overlay {
            if scenePhase != .active && (prayerPrivacyLock.isLockEnabled && !prayerPrivacyLock.isUnlocked || prayerPrivacyLock.protectedScreenCount > 0) {
                Rectangle()
                    .fill(.regularMaterial)
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
        }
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
            PrayerStudyTimerSetupView(fixedMode: .guided, initialMinutes: request.minutes) { choice in
                PrayerSessionLauncher.startFromSetup(choice, kind: .prayer, context: modelContext)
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

    // MARK: - Body event handlers
    // Kept out of `body` so the modifier chain type-checks quickly.

    private func handleAppear() {
        // The only place iCloud key-value sync starts; stats pull and merge on launch.
        iCloudSyncCoordinator.shared.start()
        clearAppIconBadge()
        ReadingSessionsStore.shared.prewarm()

        // One-time cleanup of deprecated keys
        UserDefaults.standard.removeObject(forKey: AppStorageKey.fontFamilyPreference)

        if !didCleanupAppTimeKeys {
            UserDefaults.standard.removeObject(forKey: AppStorageKey.appTotalActiveSeconds)
            UserDefaults.standard.removeObject(forKey: AppStorageKey.appActiveStart)
            didCleanupAppTimeKeys = true
        }
        if !didCleanupKeepScreenOnKey {
            UserDefaults.standard.removeObject(forKey: AppStorageKey.keepScreenOn)
            didCleanupKeepScreenOnKey = true
        }

        bibleStore.ensureLoaded()
        // Seeds the single reading position from the records it replaced (runs once).
        ReadingPositionStore.shared.migrateIfNeeded(modelContext: modelContext)
        // Brings a bookmark that arrived through iCloud to the Continue Reading widget.
        Bookmark.mirrorToWidget(in: modelContext)
        openBibleReaderAtLaunchIfNeeded()
        scheduleInitialDataMaintenance()

        Task.detached {
            _ = await BibleReferenceLinker.linkify("")
        }

        Task { @MainActor in
            await Task.yield()
            if selectedTab == .home {
                PrayerTimerActivityController.shared.ensureSavedFocusIfNeeded()
            }
        }

        UserDefaults.standard.removeObject(forKey: AppStorageKey.lastBackgroundedAt)
        updateGameTimeTracking()
        updateMindfulMinutesTracking()

        // Initialize previousTab at launch
        previousTab = selectedTab
        handlePendingVerseOfDayNotification()

        // A request made before this view existed (for example a notification tapped
        // at launch) is still waiting in the router.
        if let pending = router.latest {
            handle(pending)
        }
    }

    /// SwiftData cleanup can fetch every saved record. It is important for data quality,
    /// but should not compete with the first screen's content on launch.
    private func scheduleInitialDataMaintenance() {
        Task { @MainActor in
            await Task.yield()
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            _ = await BibleRepository.shared.loadAllBooks()
            guard !Task.isCancelled else { return }
            AppPerformance.measure("InitialDataMaintenance") {
                SwiftDataDeduplicator.run(in: modelContext)
            }
            await SavedConnectionTakeawayMigration.run(in: modelContext)
            PrayerTopic.archivePastEvents(in: modelContext)
        }
    }

    // MARK: - Routing

    private func handle(_ request: AppRouter.Request) {
        guard request.id != handledRequestID else { return }
        handledRequestID = request.id

        switch request.destination {
        case .tab(let tab):
            selectedTab = tab
        case .favorites:
            showMore(.favorites)
        case .prayerList:
            showMore(.prayerList)
        case .prayerReminder(let id, let kind):
            PrayerReminderLauncher.start(reminderID: id, kind: kind, context: modelContext)
        case .settings:
            showMore(.settings)
        case .stats(let page):
            UserDefaults.standard.set(page.rawValue, forKey: AppStorageKey.statsSelectedMode)
            showMore(.stats)
        case .bibleReference(let location):
            openBibleReference(location)
        case .bibleSearch:
            openBibleSearch()
        case .bibleStudy:
            openBibleStudy()
        case .bibleStudyDestination(let destination):
            openBibleStudy(destination: destination)
        case .verseOfDayNotification:
            handlePendingVerseOfDayNotification()
        case .gameStart:
            // GamesView opens the requested game once it sees this request.
            selectedTab = .games
        case .readingPlan(let planID):
            selectedTab = .home
            DispatchQueue.main.async {
                homeCoordinator.path = planID.map { [.readingPlans, .readingPlan(id: $0)] } ?? [.readingPlans]
            }
        case let .readingPlanReading(planID, day, location):
            openReadingPlanReading(planID: planID, day: day, location: location)
        case let .readingPlanDay(planID, day):
            openReadingPlanDay(planID: planID, day: day)
        case .readingPlanInBible(let route):
            selectedTab = .bible
            if usesWideLayout {
                biblePlanRequest = BibleSplitView.PlanRequest(route: route)
            } else {
                // In place of what was open, so Back returns to the book list.
                DispatchQueue.main.async {
                    bibleCoordinator.path = [route]
                }
            }
        case .readingPlanBuilder(let book):
            selectedTab = .home
            DispatchQueue.main.async {
                homeCoordinator.path = [.readingPlans, .customReadingPlanBuilder(book: book)]
            }
        case .scripturePreview:
            // Shown by the open note editor.
            break
        }
    }

    private func openBibleStudy(destination: AppRouter.StudyDestination? = nil) {
        selectedTab = .bible
        if usesWideLayout {
            bibleStudyDestination = destination
            bibleStudyRequestID += 1
        } else {
            bibleCoordinator.path = [.study(destination)]
        }
    }

    private func showMore(_ destination: MoreDestination) {
        selectedTab = .more
        DispatchQueue.main.async {
            morePath = [destination]
        }
    }

    private func handleSelectedTabChange(from oldValue: AppTab, to newValue: AppTab) {
        updateGameTimeTracking()
        updateMindfulMinutesTracking()

        // Leaving Games ends any active round and returns its navigation stack to the game list.
        if oldValue == .games && newValue != .games {
            returnToGameSelection()

            // Notify listeners that game stats context changed so Home card can animate if visible
            AppDataChanges.shared.gameStatsChanged()
        }

        if newValue == .home {
            Task { @MainActor in
                await Task.yield()
                PrayerTimerActivityController.shared.ensureSavedFocusIfNeeded()
            }
        }
        // Update previousTab for next transition detection
        previousTab = newValue
    }

    private func handleOpenURL(_ url: URL) {
        // Prayer requests someone sent, opened from Messages, Mail, AirDrop, or Files.
        if url.isFileURL {
            if url.pathExtension.lowercased() == SharedPrayerRequests.fileExtension {
                do {
                    receivedPrayerRequests = ReceivedPrayerRequests(shared: try SharedPrayerRequests.read(from: url))
                } catch {
                    prayerRequestsReadError = (error as? LocalizedError)?.errorDescription
                        ?? SharedPrayerRequests.ReadError.unreadable.errorDescription
                }
            }
            return
        }
        // Handle taps from widgets and other custom links.
        switch AppDeepLink(url: url) {
        case .home:
            selectedTab = .home
        case let .open(book, chapter, verse):
            router.openBibleReference(book: book, chapter: chapter, verse: verse)
        case let .readingPlan(planID, opensReading):
            if opensReading, let planID, ReadingPlanStore.shared.enrollment(for: planID)?.isActive == true {
                ReadingPlanStore.shared.continuePlan(planID)
            } else {
                router.open(.readingPlan(planID))
            }
        case let .wordChallenge(challenge):
            wordChallenge = challenge
        case let .guidedPrayer(launch):
            handleGuidedPrayerLaunch(launch)
        case nil:
            break
        }
    }

    /// Starts what the Guided Prayer widget or the Start Prayer control asked for.
    private func handleGuidedPrayerLaunch(_ launch: GuidedPrayerLaunch) {
        // A session already on screen stays as it is.
        guard prayerSessions.activeSession == nil else { return }
        // The widget says "In session" while one is open, so return to it.
        if prayerSessions.resumableSession != nil {
            prayerSessions.returnToSession()
            return
        }
        // A timer is already running: show it rather than replacing it.
        if launch != .setup, PrayerTimerController.shared.isRunning {
            selectedTab = .home
            return
        }

        switch launch {
        case .setup:
            prayerSessions.requestSetup(minutes: nil)
        case let .guided(minutes):
            let topics = (try? modelContext.fetch(FetchDescriptor<PrayerTopic>())) ?? []
            let selection = PrayerSessionLauncher.guidedSelection()
            // With nothing to pray through, setup offers the starter prayer.
            guard !PrayerSessionBuilder.topics(for: selection, from: topics).isEmpty else {
                prayerSessions.requestSetup(minutes: minutes)
                return
            }
            if let minutes {
                PrayerSessionLauncher.startTimer(minutes: minutes, kind: .prayer, selection: selection, context: modelContext)
            } else {
                PrayerSessionLauncher.beginGuided(context: modelContext)
            }
        case let .timer(minutes):
            var selection = PrayThroughSelection.saved
            selection.mode = .timerOnly
            PrayerSessionLauncher.startTimer(minutes: minutes, kind: .prayer, selection: selection, context: modelContext)
            selectedTab = .home
        case let .topic(id):
            var descriptor = FetchDescriptor<PrayerTopic>(predicate: #Predicate { $0.identifier == id })
            descriptor.fetchLimit = 1
            if let topic = try? modelContext.fetch(descriptor).first, topic.isActive {
                PrayerSessionPresenter.shared.discardResumable()
                PrayerSessionLauncher.begin(with: topic)
            } else {
                prayerSessions.requestSetup(minutes: nil)
            }
        }
    }

    /// Opens a plan reading in the Bible tab. Reading there keeps verse and time tracking
    /// running, and on iPhone the plan and day sit behind the reader so Back returns to them.
    /// A plan screen already in the Bible tab just gains the reader; a reader for the day's
    /// previous reading is replaced.
    private func openReadingPlanReading(planID: String, day: Int, location: BibleReaderLocation) {
        guard !usesWideLayout,
              let book = bibleStore.books.first(where: { $0.name == location.bookName }),
              let chapter = book.chapters.first(where: { $0.number == location.chapterNumber }) else {
            openBibleReference(location)
            return
        }
        let reader = Route.reader(book: book, chapter: chapter, startVerse: location.verseNumber)
        let dayRoute = Route.readingPlanDay(planID: planID, day: day)

        var path = selectedTab == .bible ? bibleCoordinator.path : []
        if case .reader = path.last { path.removeLast() }
        if !path.contains(dayRoute) && !path.contains(.readingPlan(id: planID)) {
            path = [.readingPlan(id: planID), dayRoute]
        }
        path.append(reader)

        selectedTab = .bible
        DispatchQueue.main.async {
            var transaction = Transaction()
            transaction.disablesAnimations = path.count > bibleCoordinator.path.count + 1
            withTransaction(transaction) {
                bibleCoordinator.path = path
            }
        }
    }

    /// Returns to a plan day: popping back to it when it's behind the Bible tab's reader,
    /// otherwise opening it in the Home tab.
    private func openReadingPlanDay(planID: String, day: Int) {
        let dayRoute = Route.readingPlanDay(planID: planID, day: day)
        if !usesWideLayout, selectedTab == .bible, let index = bibleCoordinator.path.firstIndex(of: dayRoute) {
            bibleCoordinator.path = Array(bibleCoordinator.path.prefix(through: index))
            return
        }
        if !usesWideLayout, selectedTab == .bible {
            bibleCoordinator.path.append(dayRoute)
            return
        }
        selectedTab = .home
        DispatchQueue.main.async {
            homeCoordinator.path = [.readingPlans, .readingPlan(id: planID), dayRoute]
        }
    }

    private func openBibleReference(_ location: BibleReaderLocation) {
        let bookName = location.bookName
        let chapterNum = location.chapterNumber
        let verseNum = location.verseNumber

        if usesWideLayout {
            // Store the route in ContentView so a newly created split view
            // can consume it after the tab switch. A transient notification
            // could arrive before that view is in the hierarchy.
            launchBibleLocation = BibleReaderLocation(
                bookName: bookName,
                chapterNumber: chapterNum,
                verseNumber: verseNum
            )
            selectedTab = .bible

            // Search focus can cause iPadOS to dismiss the floating tab
            // bar. Recreate only the TabView container after this cross-tab
            // handoff so the system restores its top-level controls.
            DispatchQueue.main.async {
                tabViewRecoveryID &+= 1
            }
        } else {
            // Switch to Bible tab first
            selectedTab = .bible
            // iPhone: push a Route.reader on the Bible NavigationStack
            guard
                let book = bibleStore.books.first(where: { $0.name == bookName }),
                let chapter = book.chapters.first(where: { $0.number == chapterNum })
            else { return }

            // Ensure we’re on the Bible tab before pushing; reset the stack to avoid stacking multiple readers
            DispatchQueue.main.async {
                // Replace the stack in one unanimated step (also prevents duplicate stacked
                // readers). Animating a pop and push while the tab switch is still settling
                // briefly lays the reader out at a transitional width, shifting the card left.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    bibleCoordinator.path = [.reader(
                        book: book,
                        chapter: chapter,
                        startVerse: verseNum,
                        requestID: location.id
                    )]
                }
                // Safety net: Ensure the reading tracker is running even if the inner view's onAppear is delayed.
                ReadingTimeTracker.shared.start(bookName: book.name, chapter: chapter.number)
                ReadingTimeTracker.shared.setCurrentLocation(bookName: book.name, chapter: chapter.number)
                ReadingTimeTracker.shared.resume()
            }
        }
    }

    private func handleScenePhaseChange(_ newValue: ScenePhase) {
        switch newValue {
        case .active:
            // A Verse of the Day badge represents a notification received while away.
            clearAppIconBadge()
            // Returning to the app counts as activity, so time counts before the first touch.
            UserActivityMonitor.shared.recordInteraction()
            // Pull and merge stats changed on other devices while the app was away.
            iCloudSyncCoordinator.shared.refreshAfterReturningToForeground()
            // Topics set to archive after their date move to Archived once it has passed.
            PrayerTopic.archivePastEvents(in: modelContext)
            // Duplicates only arrive with CloudKit imports, which post
            // NSPersistentStoreRemoteChange; that runs the deduplicator off this path.
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        case .inactive:
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
        case .background:
            updateGameTimeTracking()
            updateMindfulMinutesTracking()
            ReadingPositionStore.shared.flush()
            // An open game stays open: switching apps or taking a call pauses it, and the
            // player comes back to the same round.
        @unknown default:
            break
        }
    }

    // MARK: - Daily usage tracking

    private func returnToGameSelection() {
        guard !gamesPath.isEmpty else { return }
        gamesPath = NavigationPath()
    }

    private func openBibleReaderAtLaunchIfNeeded() {
        guard selectedTab == .bible, !didOpenLaunchBible else { return }
        didOpenLaunchBible = true

        Task {
            let books = await BibleRepository.shared.loadAllBooks()
            guard selectedTab == .bible else { return }

            // The same place Continue Reading on Home goes: the bookmark, or the chapter last
            // read once the reader has moved on from it.
            var newestBookmark = FetchDescriptor<Bookmark>(sortBy: [SortDescriptor(\Bookmark.createdAt, order: .reverse)])
            newestBookmark.fetchLimit = 1
            let bookmark = (try? modelContext.fetch(newestBookmark))?.first
            let savedLocation = ContinueReadingTarget.resolve(
                bookmark: bookmark.map(ContinueReadingTarget.BookmarkPoint.init),
                reading: ReadingPositionStore.shared.current.map(ContinueReadingTarget.ReadingPoint.init)
            )?.destination
            guard let start = BibleLaunchPosition.resolve(in: books, saved: savedLocation) else { return }

            if usesWideLayout {
                launchBibleLocation = start.location
            } else {
                bibleCoordinator.reset()
                bibleCoordinator.push(.reader(book: start.book, chapter: start.chapter, startVerse: start.verse))
                ReadingTimeTracker.shared.start(bookName: start.book.name, chapter: start.chapter.number)
                ReadingTimeTracker.shared.setCurrentLocation(bookName: start.book.name, chapter: start.chapter.number)
                ReadingTimeTracker.shared.resume()
            }
        }
    }

    private func openBibleSearch() {
        selectedTab = .bible
        if usesWideLayout {
            bibleSearchRequestID &+= 1
        } else {
            DispatchQueue.main.async {
                bibleCoordinator.reset()
                bibleCoordinator.push(.search)
            }
        }
    }

    private func handlePendingVerseOfDayNotification() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppStorageKey.pendingVerseOfDayNotification) else { return }
        defaults.set(false, forKey: AppStorageKey.pendingVerseOfDayNotification)

        let verseCardIsVisible = !HomeLayoutStore().load().hidden.contains(.verseOfDay)
        if verseCardIsVisible {
            homeCoordinator.reset()
            selectedTab = .home
            return
        }

        let book = defaults.string(forKey: AppStorageKey.verseOfDayBook) ?? ""
        let chapter = defaults.integer(forKey: AppStorageKey.verseOfDayChapter)
        let verse = defaults.integer(forKey: AppStorageKey.verseOfDayNumber)
        guard !book.isEmpty, chapter > 0, verse > 0 else {
            homeCoordinator.reset()
            selectedTab = .home
            return
        }

        openBibleReference(BibleReaderLocation(bookName: book, chapterNumber: chapter, verseNumber: verse))
    }

    // MARK: - Game time

    private var isPlayingGame: Bool {
        scenePhase == .active && selectedTab == .games && !gamesPath.isEmpty && wordChallenge == nil
    }

    private var isOnBibleTab: Bool {
        scenePhase == .active && selectedTab == .bible
    }

    /// Writing study notes and highlights counts as study time.
    private var isOnNotesTab: Bool {
        scenePhase == .active && selectedTab == .notes
    }

    /// Keeps Health mindful-session tracking in sync with foreground Bible and game activity.
    private func updateMindfulMinutesTracking() {
        StudyTimeTracker.shared.setApplicationActive(scenePhase == .active)

        if isOnBibleTab {
            MindfulMinutesTracker.shared.start(.bibleTab)
        } else {
            MindfulMinutesTracker.shared.stop(.bibleTab)
        }

        if isOnNotesTab {
            MindfulMinutesTracker.shared.start(.notesTab)
        } else {
            MindfulMinutesTracker.shared.stop(.notesTab)
        }

        if isPlayingGame {
            MindfulMinutesTracker.shared.start(.game)
        } else {
            MindfulMinutesTracker.shared.stop(.game)
        }
    }

    /// Call after any change to the scene phase, selected tab, or Games navigation.
    private func updateGameTimeTracking() {
        gameTime.update(isPlaying: isPlayingGame)
    }

    // MARK: - Tab reselection

    private func handleTabReselection(_ tab: AppTab) {
        let returnedToRoot: Bool

        switch tab {
        case .home:
            returnedToRoot = !homeCoordinator.path.isEmpty
            homeCoordinator.reset()
        case .bible:
            returnedToRoot = !usesWideLayout && !bibleCoordinator.path.isEmpty
            if !usesWideLayout {
                bibleCoordinator.reset()
            }
        case .notes:
            returnedToRoot = !notesPath.isEmpty
            if returnedToRoot {
                notesPath.removeLast(notesPath.count)
            }
        case .games:
            returnedToRoot = !gamesPath.isEmpty
            if returnedToRoot {
                gamesPath.removeLast(gamesPath.count)
            }
        case .more:
            returnedToRoot = !morePath.isEmpty
            morePath.removeAll()
        }

        guard !returnedToRoot else { return }

        DispatchQueue.main.async {
            TabBarScrollToTop.scrollSelectedTab()
        }
    }

    // MARK: - Helpers

    /// A Verse of the Day badge only indicates that the app has not been opened since it arrived.
    private func clearAppIconBadge() {
        Task {
            try? await UNUserNotificationCenter.current().setBadgeCount(0)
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
private struct ReceivedPrayerRequests: Identifiable {
    let id = UUID()
    let shared: SharedPrayerRequests
}
