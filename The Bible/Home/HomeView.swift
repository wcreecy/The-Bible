import SwiftUI
import SwiftData
import UIKit
import Foundation

// Card arrangement state lives in HomeLayoutModel.swift; the Edit Home hint, reader edit
// controls, and minimal-home actions live in HomeDashboardChrome.swift.
struct HomeView: View {
    @State var showPrayerStudySheet: Bool = false
    @State var prayerSetupMinutes: Int?

    var timerController = PrayerTimerController.shared
    @Environment(\.modelContext) private var modelContext

    @Environment(NavigationCoordinator.self) var coordinator

    @State private var showCopyToast: Bool = false
    @State private var verseActionToastSymbol: String = "doc.on.doc"
    @State private var verseActionToastText: String = "Copied to Clipboard"
    @State private var verseActionToastTint: Color = .accentColor
    @State var isLandscape = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var isEvening: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 18 || hour < 5
    }

    var verseCardTitle: String { isEvening ? "Word of the Night" : "Verse of the Day" }
    var verseCardIcon: String { isEvening ? "moon.stars" : "sun.max.fill" }

    /// A landscape iPhone can report a regular horizontal size class, but the customizable
    /// three-column dashboard is designed for iPad's wider canvas.
    var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// Synced devices can briefly hold more than one bookmark; Home shows only the newest,
    /// so it fetches just that one.
    private static var newestBookmarkDescriptor: FetchDescriptor<Bookmark> {
        var descriptor = FetchDescriptor<Bookmark>(sortBy: [SortDescriptor(\Bookmark.createdAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return descriptor
    }
    @Query(HomeView.newestBookmarkDescriptor) private var bookmarks: [Bookmark]
    @Query(sort: [SortDescriptor(\Favorite.createdAt, order: .reverse)]) private var favorites: [Favorite]

    #if DEBUG
    @AppStorage(DeveloperTools.resumeReadingPreviewKey) private var resumeReadingPreview = DeveloperTools.ResumeReadingPreview.actual.rawValue
    #endif

    /// The verse the reader bookmarked.
    var bookmark: Bookmark? {
        bookmarks.first
    }

    /// Watched so Continue Reading follows the reading position as it changes.
    @State private var readingPosition = ReadingPositionStore.shared

    /// Where Continue Reading goes: the bookmark, or the chapter last read once the reader has
    /// moved on from it. The Bible tab opens by the same rule.
    @MainActor var continueReadingTarget: ContinueReadingTarget? {
        #if DEBUG
        if let preview = DeveloperTools.ResumeReadingPreview(rawValue: resumeReadingPreview),
           let previewDate = preview.date {
            return .resolve(
                bookmark: .init(
                    bookName: "Matthew",
                    chapterNumber: 6,
                    verseNumber: 9,
                    verseText: "After this manner therefore pray ye: Our Father which art in heaven, Hallowed be thy name.",
                    savedAt: previewDate
                ),
                reading: nil
            )
        }
        #endif
        return .resolve(
            bookmark: bookmark.map(ContinueReadingTarget.BookmarkPoint.init),
            reading: readingPosition.current.map(ContinueReadingTarget.ReadingPoint.init)
        )
    }

    // Verse-of-the-Day: configurable times and scheduler (delegated to VM, keep keys observed)
    @AppStorage(AppStorageKey.verseOfDayRefreshFrequency) private var votdRefreshFrequency: String = VOTDRefreshFrequency.custom.rawValue
    @AppStorage(AppStorageKey.verseOfDayRefresh1Hour) private var votdRefresh1Hour: Int = 6
    @AppStorage(AppStorageKey.verseOfDayRefresh1Minute) private var votdRefresh1Minute: Int = 0
    @AppStorage(AppStorageKey.verseOfDayRefresh2Hour) private var votdRefresh2Hour: Int = 18
    @AppStorage(AppStorageKey.verseOfDayRefresh2Minute) private var votdRefresh2Minute: Int = 0

    // Bible store for async/on-demand loading
    var bibleStore = BibleStore.shared

    @State var votdVM = VerseOfDayViewModel()
    @State var focusVM = FocusViewModel()

    // Bind Live Activities setting directly so Home tracks Settings in real time.
    @AppStorage(AppStorageKey.liveActivitiesEnabled) var liveActivitiesEnabled: Bool = true

    @State var layout = HomeLayoutModel()
    /// Edit Home mode on the iPad dashboard: cards are arranged in place.
    @State var isEditingLayout = false
    /// Whether the two-column dashboard (rather than the single column) is on screen.
    @State var isShowingDashboard = false
    /// Set by the Welcome card's Make Home Yours step.
    @State var showsSetupLayoutEditor = false
    /// The card Home scrolled to for a Try It or notification, ringed for a few seconds.
    @State var spotlightedCard: HomeCardID?
    @State var showsEditHomeOnboardingCue = false
    @State var isEditHomeCueDismissalEnabled = false
    @State var editHomeCueCircleProgress: CGFloat = 0
    @State var editHomeCueArrowProgress: CGFloat = 0
    @AppStorage(AppStorageKey.homeCustomizeButtonVisible) var customizeButtonVisible = true
    @AppStorage(AppStorageKey.homeQuickSearchVisible) var quickSearchVisible = true

    // MARK: - Body
    // Built in stages (layout and toolbar, presentations, lifecycle) so each stage is
    // type-checked on its own instead of as one long modifier chain.

    var body: some View {
        homeWithPresentations
            .onAppear {
                AppPerformance.measure("HomeCardPreparation") {
                    layout.load()
                    bibleStore.ensureLoaded()

                    // Verse-of-the-Day initial handling moved to VM
                    votdVM.handleAppear(favorites: favorites)

                    // Focus initial load
                    focusVM.loadFromStorage()

                    // Controllers
                    timerController.onAppear()
                }
            }
            .onNotification(.homeLayoutChanged) {
                layout.load()
            }
            .onChange(of: FeatureSpotlight.shared.homeCard, initial: true) { _, card in
                guard let card else { return }
                FeatureSpotlight.shared.homeCard = nil
                spotlightedCard = card
            }
            .task(id: spotlightedCard) {
                guard spotlightedCard != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                withAnimation { spotlightedCard = nil }
            }
            .onDisappear {
                isEditingLayout = false
                votdVM.clearManualRefreshHistory()
            }
            .onChange(of: scenePhase) { _, newPhase in
                switch newPhase {
                case .active:
                    votdVM.handleScenePhaseChange(newPhase, favorites: favorites)
                    timerController.onSceneBecameActive()
                case .inactive, .background:
                    timerController.onSceneBecameInactiveOrBackground()
                @unknown default:
                    break
                }
            }
            // Score the Bible for the Verse of the Day as soon as it has loaded.
            .onChange(of: bibleStore.isReady, initial: true) { _, isReady in
                if isReady { votdVM.warmSelectionPool() }
            }
            .onChange(of: bibleStore.translation) { _, _ in
                votdVM.translationChanged()
            }
            // Forward VOTD schedule changes to the VM
            .onChange(of: votdRefreshFrequency) { _, _ in votdVM.refreshScheduleChanged() }
            .onChange(of: votdRefresh1Hour) { _, _ in votdVM.refreshScheduleChanged() }
            .onChange(of: votdRefresh1Minute) { _, _ in votdVM.refreshScheduleChanged() }
            .onChange(of: votdRefresh2Hour) { _, _ in votdVM.refreshScheduleChanged() }
            .onChange(of: votdRefresh2Minute) { _, _ in votdVM.refreshScheduleChanged() }
            .onChange(of: favorites.count) { _, _ in votdVM.updateFavorites(favorites) }
    }

    private var homeLayout: some View {
        GeometryReader { proxy in
            // Three narrow dashboard columns cannot preserve readable card content at
            // accessibility text sizes, so use the already-supported single-column flow.
            let usesDashboard = isPad && proxy.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize
            let horizontalPadding: CGFloat = usesDashboard ? 24 : 16
            let contentWidth = max(0, proxy.size.width - (horizontalPadding * 2))

            HomeScrollContent(
                usesDashboard: usesDashboard,
                contentWidth: contentWidth,
                availableHeight: proxy.size.height,
                horizontalPadding: horizontalPadding,
                dismissCue: { dismissEditHomeOnboardingCue() },
                scrollTarget: spotlightedCard,
                dashboard: {
                    dashboardContent(width: contentWidth, availableHeight: proxy.size.height)
                        .accessibilityIdentifier("homeDashboardContent")
                },
                compact: {
                    compactHomeContent
                        .accessibilityIdentifier("homeCompactContent")
                }
            )
        }
        .onGeometryChange(for: Bool.self) { proxy in
            proxy.size.width > proxy.size.height
        } action: { isLandscape = $0 }
        .onGeometryChange(for: Bool.self) { proxy in
            isPad && proxy.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize
        } action: { showsDashboard in
            isShowingDashboard = showsDashboard
            // Edit Home arranges the dashboard; leave it if the dashboard goes away.
            if !showsDashboard {
                isEditingLayout = false
                dismissEditHomeOnboardingCue(force: true)
            }
        }
        .background(AppBackgroundView(tab: .home))
        .accessibilityIdentifier("homeView")
        .navigationTitle("")
        .toolbar { homeToolbar }
    }

    private var homeWithPresentations: some View {
        homeLayout
            .navigationDestination(isPresented: $showsSetupLayoutEditor) {
                layoutEditor(usesDashboard: isPad)
            }
            .appToast(
                isPresented: $showCopyToast,
                symbol: verseActionToastSymbol,
                text: verseActionToastText,
                tint: verseActionToastTint
            )
            .sheet(isPresented: $showPrayerStudySheet, onDismiss: {
                PrayerSessionPresenter.shared.presentQueued()
            }) {
                PrayerStudyTimerSetupView(fixedMode: prayerSetupMinutes == nil ? nil : .guided, initialMinutes: prayerSetupMinutes, onStart: { choice in
                    PrayerSessionLauncher.startFromSetup(choice, kind: prayerSetupMinutes == nil ? nil : .prayer, context: modelContext)
                    showPrayerStudySheet = false
                })
                .presentationDetents([.medium, .large])
            }
            // The timer banner's full timer, opened from any tab, shows this Verse of the Day.
            .onChange(of: votdVM.verse.map { "\($0.bookName) \($0.chapterNumber):\($0.verseNumber)" }, initial: true) {
                PrayerTimerBannerState.shared.verseOfDay = votdVM.verse
            }
    }

    @ToolbarContentBuilder
    private var homeToolbar: some ToolbarContent {
        if isPad && isShowingDashboard {
            ToolbarItem(placement: .topBarTrailing) {
                if isEditingLayout {
                    Button("Done", systemImage: "checkmark", role: .confirm) {
                        withAnimation(.snappy) { isEditingLayout = false }
                    }
                    .accessibilityIdentifier("homeEditDoneButton")
                } else {
                    EditHomeToolbarButton(
                        showsCue: showsEditHomeOnboardingCue,
                        circleProgress: editHomeCueCircleProgress,
                        arrowProgress: editHomeCueArrowProgress,
                        action: beginEditingHomeLayout
                    )
                }
            }
        }
    }

    // MARK: - Actions

    /// Starts the prayer timer from a Today challenge and confirms it with a toast.
    func startPrayerChallengeTimer(minutes: Int) {
        if timerController.isRunning {
            verseActionToastSymbol = "timer"
            verseActionToastText = "A prayer timer is already running"
            verseActionToastTint = .orange
        } else {
            // The challenge is to pray, so it always starts a prayer session, opening the
            // prayer screen when the saved "Pray through" choice calls for it.
            if PrayerSessionLauncher.guidedPresetsEnabled {
                prayerSetupMinutes = minutes
                showPrayerStudySheet = true
                return
            }
            PrayerSessionLauncher.startPreset(minutes: minutes, kind: .prayer, context: modelContext)
            verseActionToastSymbol = "timer"
            verseActionToastText = "Prayer timer started · \(minutes) min"
            verseActionToastTint = .green
        }

        withAnimation(.spring()) {
            showCopyToast = true
        }
    }

    /// Refreshes the Verse of the Day. A kept verse doesn't refresh, so say why.
    func refreshVerseOfDay() {
        guard !votdVM.paused else {
            Haptics.warning()
            verseActionToastSymbol = "lock.fill"
            verseActionToastText = "Resume auto-refresh to get a new verse"
            verseActionToastTint = .orange
            withAnimation(.spring()) {
                showCopyToast = true
            }
            return
        }

        withAnimation(.easeInOut(duration: 0.25)) {
            votdVM.refreshNow(favorites: favorites)
        }
    }

    func handleVerseActionFeedback(_ feedback: VerseActionFeedback) {
        verseActionToastSymbol = feedback.toastSymbol
        verseActionToastText = feedback.toastText
        verseActionToastTint = feedback.toastTint

        withAnimation(.spring()) {
            showCopyToast = true
        }
    }
}
