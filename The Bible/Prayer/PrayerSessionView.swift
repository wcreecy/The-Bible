import SwiftData
import SwiftUI
import UIKit

/// The full-screen prayer session: a welcome, one page per topic, and a closing blessing,
/// scrolled through at the person's own pace.
///
/// The session's topics and what's been prayed for live in `PrayerSessionProgress`; this view
/// keeps the screen's own state and saves the changes. The pages are in `+Pages`, and the top
/// bar, menu, summary, and sheets in `+Chrome`.
struct PrayerSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKey.prayerSessionHidesTimer) var hidesTimer = false
    /// Bounces of the next-page arrow so far; also what triggers the bounce.
    @AppStorage(AppStorageKey.prayerSessionArrowHintCount) var arrowHintCount = 0
    /// A quiet "Be Still" page before the closing (Settings › Prayer Timer).
    @AppStorage(AppStorageKey.prayerSessionTimeToListen) var timeToListen = false
    /// On the Be Still page, the arrow waits a moment before it appears, so it doesn't hurry
    /// anyone on. VoiceOver users get it straight away.
    @State var listenArrowIsReady = false
    @Environment(\.accessibilityVoiceOverEnabled) var isVoiceOverRunning
    /// The pages are moving, so the arrow steps out of the way.
    @State var isScrolling = false

    let plan: PrayerSessionPlan

    let timer = PrayerTimerController.shared
    let catalog = PrayerScriptureCatalog.shared

    @State var progress: PrayerSessionProgress
    @State var currentPage: String?
    @State var books: [Book] = []
    @State private var phase: Phase = .praying
    @State private var showsTimeUp = false
    @State var sheet: SessionSheet?
    @State var isConfirmingEnd = false
    /// A verse opened in verse by verse, read in context without leaving the session.
    @State var readingLocation: FocusVerseLocation?
    /// The screen's height; every page is at least this tall.
    @State var pageHeight: CGFloat = 0
    /// Each page's measured height by page ID, for snapping. Long pages are taller than the screen.
    @State var pageHeights: [String: CGFloat] = [:]
    /// Counts prayer time while no timer is running.
    @State private var clock = PrayerSessionClock()
    /// This prayer's time and today's, read as it ends, once the timer and clock have recorded.
    @State var summarySecondsPrayed = 0
    @State var summarySecondsToday = 0
    /// Lets the screen sleep once the session has gone untouched for `screenAwakeLimit`.
    @State private var screenSleepTask: Task<Void, Never>?
    /// The page to return to when reopening a session, scrolled to once pages have a size.
    @State var pendingScrollPage: String?

    /// Where the top bar (close, timer, and menu) ends, measured from the top of the screen.
    @State var topBarBottom: CGFloat = 0

    /// After the Prepare to Pray sheet, the scene is shown alone for a moment before the text
    /// fades in. Sessions started any other way show their text right away.
    @State private var showsContent = PrayerSessionPresenter.shared.handoff == nil || UITestSupport.isActive
    private let sceneOnlyDuration: Duration = .seconds(0.9)
    /// After the Start Praying ripple, the words start fading in this soon after the water
    /// stills, while the overlay above them is still fading away.
    private let stillnessDuration: Duration = .seconds(0)

    @State private var persistenceFailure: PersistenceFailure?

    init(plan: PrayerSessionPlan) {
        self.plan = plan
        _progress = State(initialValue: PrayerSessionProgress(plan: plan))
    }

    private enum Phase {
        case praying
        case summary
    }

    enum Page: Identifiable {
        case welcome
        case topic(PrayerTopic, index: Int)
        /// Quiet, after the last topic: time to be still and listen.
        case listen
        case closing

        var id: String {
            switch self {
            case .welcome: "welcome"
            case .topic(let topic, _): topic.identifier
            case .listen: "listen"
            case .closing: "closing"
            }
        }
    }

    enum SessionSheet: Identifiable {
        case add
        case edit(PrayerTopic)
        case list
        case answered
        case reminder
        case passage(PassageReference)
        /// A prayer note: a new one, written on a topic's page or not, or one to open again.
        case reflection(UserNote?, topic: PrayerTopic?)

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let topic): "edit-\(topic.identifier)"
            case .list: "list"
            case .answered: "answered"
            case .reminder: "reminder"
            case .passage(let reference): "passage-\(reference.id)"
            case .reflection(let note, let topic):
                "reflection-\(note.map { "\($0.persistentModelID)" } ?? topic?.identifier ?? "session")"
            }
        }
    }

    var pages: [Page] {
        let listen: [Page] = timeToListen && !progress.topics.isEmpty ? [.listen] : []
        return [.welcome] + progress.topics.enumerated().map { .topic($1, index: $0) } + listen + [.closing]
    }

    var currentTopic: PrayerTopic? {
        progress.topics.first { $0.identifier == currentPage }
    }

    /// The prayer timer, when it's this session's.
    var showsTimer: Bool { timer.isRunning && timer.kind == .prayer }

    var body: some View {
        ZStack {
            PrayerSceneBackground(scene: progress.scene, time: progress.timeOfDay)
                .ignoresSafeArea()

            Group {
                switch phase {
                case .praying:
                    pagesView
                case .summary:
                    summaryView
                        .transition(.opacity)
                }
            }
            .opacity(showsContent ? 1 : 0)
            .allowsHitTesting(showsContent)
        }
        .accessibilityHidden(readingLocation != nil)
        .overlay(alignment: .top) {
            if phase == .praying {
                topBar
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { maxY in
                        topBarBottom = maxY
                    }
                    .accessibilityHidden(readingLocation != nil)
                    .opacity(showsContent ? 1 : 0)
                    .allowsHitTesting(showsContent)
            }
        }
        // Over the session rather than a full-screen cover, which would make the session
        // disappear and end. The session keeps the screen on and counts the time as prayer.
        .overlay {
            if let readingLocation {
                FocusReadingView(
                    initialLocation: readingLocation,
                    // The reader's own place stays where it was.
                    onLocationChange: { _ in },
                    onVisibleVerseChange: { _ in noteActivity() },
                    onExit: closeReading,
                    managesScreenSleep: false
                )
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 12) {
                if showsTimeUp {
                    timeUpBanner
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                // Not over verse by verse, which this overlay sits above.
                if phase == .praying && hasNextPage && readingLocation == nil {
                    nextPageArrow
                        .opacity(showsContent ? 1 : 0)
                        .allowsHitTesting(showsContent)
                        .transition(.opacity)
                }
            }
            .padding(.bottom, 8)
            .animation(.easeInOut(duration: 0.25), value: hasNextPage)
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .statusBarHidden(phase == .praying)
        .task {
            books = await BibleRepository.shared.loadAllBooks()
        }
        .onAppear(perform: begin)
        .onAppear {
            PrayerSessionPresenter.shared.sessionDidAppear()
            ExploreProgress.markTried(.guidedPrayer)
            // While the Start Praying ripple is still covering this screen, wait for it instead.
            guard !showsContent, !PrayerSessionPresenter.shared.isLaunchTransitionActive else { return }
            revealContent(after: sceneOnlyDuration, fade: 0.9)
        }
        .onChange(of: PrayerSessionPresenter.shared.isLaunchTransitionActive) { _, isActive in
            guard !isActive, !showsContent else { return }
            revealContent(after: stillnessDuration, fade: 2.2)
        }
        .onDisappear(perform: end)
        // Any tap counts as the person still being here, not just a page change.
        .simultaneousGesture(TapGesture().onEnded { keepScreenAwake() })
        .task(id: currentPage) {
            await hintAtScrollingIfNeeded()
        }
        .task(id: currentPage) {
            listenArrowIsReady = false
            guard currentPage == Page.listen.id else { return }
            try? await Task.sleep(for: .seconds(Self.listenArrowDelay))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 1.2)) { listenArrowIsReady = true }
        }
        .task(id: currentPage) {
            noteActivity()
            if let currentTopic {
                progress.noteViewed(currentTopic)
            }
        }
        // Untimed time counts only on the prayer pages, in the foreground, with no timer running.
        .onChange(of: showsTimer) { _, isTimerRunning in
            if isTimerRunning {
                clock.pause()
            } else if phase == .praying && scenePhase == .active {
                clock.resume()
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                // Back from another app or the Lock Screen: keep the screen on again.
                keepScreenAwake()
                if phase == .praying && !showsTimer { clock.resume() }
            } else {
                clock.pause()
            }
        }
        .onChange(of: timer.guidedFinishCount) {
            withAnimation(.snappy) { showsTimeUp = true }
            Task {
                try? await Task.sleep(for: .seconds(8))
                withAnimation(.easeOut) { showsTimeUp = false }
            }
        }
        .sheet(item: $sheet, onDismiss: {
            addNewTopics()
            progress.redealEditedTopics()
        }) { sheet in
            sheetContent(sheet)
        }
        .persistenceFailureAlert(failure: $persistenceFailure)
        .confirmationDialog("End your prayer time?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End Prayer Time") { finish() }
            Button("Close and Keep Timer Running") { closeKeepingTimer() }
        } message: {
            Text("The timer is still running.")
        }
    }

    // MARK: Session

    /// Fades in the words over the scene after a pause.
    private func revealContent(after delay: Duration, fade: Double) {
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            // Eases out at the end, so the words settle rather than snap into place.
            withAnimation(.easeInOut(duration: fade)) { showsContent = true }
        }
    }

    private func begin() {
        guard progress.begin(timerIsRunning: showsTimer) else { return }
        pendingScrollPage = progress.resumedPage
        if !showsTimer {
            clock.resume()
        }
        timer.setGuidedSessionOpen(true)
        noteActivity()
    }

    /// Closes the screen but keeps the session, so the timer card can bring it back.
    private func closeKeepingTimer() {
        PrayerSessionPresenter.shared.keepForReturn(progress.resumePlan(currentPage: currentPage))
        dismiss()
    }

    private func end() {
        // A session without a timer becomes the "last session"; a timer records its own.
        clock.finish(recordsSession: !progress.startedWithTimer)
        timer.setGuidedSessionOpen(false)
        screenSleepTask?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        modelContext.saveLoggingErrors()
    }

    /// Opens a verse in verse by verse over the session, or the passage preview when verse by
    /// verse can't place it.
    func readInContext(_ reference: PassageReference) {
        let location = FocusVerseLocation(
            bookName: reference.bookName,
            chapterNumber: reference.startChapter,
            verseNumber: reference.startVerse ?? 1
        )
        guard FocusPageMap.current().index(of: location) != nil else {
            sheet = .passage(reference)
            return
        }
        withAnimation(.easeInOut(duration: 0.35)) { readingLocation = location }
        noteActivity()
    }

    private func closeReading() {
        withAnimation(.easeInOut(duration: 0.35)) { readingLocation = nil }
        noteActivity()
    }

    /// On the welcome page, the arrow bounces once if the person hasn't moved on after a few
    /// seconds, for their first few prayers, to show that the pages scroll.
    private func hintAtScrollingIfNeeded() async {
        guard phase == .praying, currentPageIndex == 0,
              arrowHintCount < Self.arrowHintLimit else { return }
        try? await Task.sleep(for: .seconds(4))
        guard !Task.isCancelled, phase == .praying, showsContent, currentPageIndex == 0 else { return }
        arrowHintCount += 1
    }

    private static let arrowHintLimit = 3

    /// How long the Be Still page stays still before the arrow appears.
    static let listenArrowDelay: Double = 10

    /// How long the screen stays on with no page change or tap: long enough to pray without
    /// touching the phone, short enough that one set down and forgotten doesn't stay lit
    /// until the battery runs out.
    static let screenAwakeLimit: TimeInterval = 60 * 60

    /// A page change. Prayer time stops counting after the clock's shorter idle limit, so a
    /// forgotten phone doesn't count toward stats.
    private func noteActivity() {
        clock.noteActivity()
        keepScreenAwake()
    }

    /// Keeps the screen on for `screenAwakeLimit` from now. `end()` lets it sleep right away.
    private func keepScreenAwake() {
        UIApplication.shared.isIdleTimerDisabled = true
        screenSleepTask?.cancel()
        screenSleepTask = Task {
            try? await Task.sleep(for: .seconds(Self.screenAwakeLimit))
            guard !Task.isCancelled else { return }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// Saves right away, counting the topic as prayed for too: the badge changes only once the
    /// save succeeds, and a failed save says so.
    func markAnswered(_ topic: PrayerTopic) {
        let wasPrayed = progress.isPrayed(topic)
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                if !wasPrayed { topic.markPrayed() }
                topic.markAnswered()
                try modelContext.save()
            },
            onSuccess: {
                Haptics.success()
                withAnimation {
                    progress.noteAnswered(topic)
                }
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Takes the topic out of this session. "Skip Today" also keeps it out of sessions until
    /// tomorrow; "Skip for Now" lets it come back in the next one.
    func skip(_ topic: PrayerTopic, untilTomorrow: Bool = false) {
        Haptics.selection()
        if untilTomorrow {
            topic.skipToday()
            modelContext.saveLoggingErrors()
        }
        withAnimation(.snappy) {
            progress.remove(topic)
        }
    }

    /// Stops praying for the topic, keeping its history, and takes it out of this session.
    func archive(_ topic: PrayerTopic) {
        Haptics.selection()
        topic.archive()
        modelContext.saveLoggingErrors()
        withAnimation(.snappy) {
            progress.remove(topic)
        }
    }

    /// Topics added from the menu join the session just before the closing.
    private func addNewTopics() {
        guard !plan.isStarter else { return }
        let descriptor = FetchDescriptor<PrayerTopic>(
            predicate: #Predicate { $0.answeredAt == nil && $0.archivedAt == nil },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        progress.addTopicsCreatedDuringSession(from: (try? modelContext.fetch(descriptor)) ?? [])
    }

    /// Ends praying: stops this session's timer, counts every topic reached as prayed for,
    /// then shows the summary. Closing before reaching a topic just closes.
    func finish() {
        // Ended here, so there's nothing for the timer card to return to.
        PrayerSessionPresenter.shared.discardResumable()
        if showsTimer {
            timer.stop(allowsUndo: false)
        }
        guard PrayerSessionWrapUp.showsSummary(prayed: progress.prayedIDs, viewed: progress.viewedIDs) else {
            dismiss()
            return
        }
        // Praying is over; the summary isn't counted.
        clock.pause()
        summarySecondsPrayed = progress.secondsPrayed
        summarySecondsToday = PrayerStatsStore.shared.secondsToday()
        let reached = progress.topicsToCount
        guard !plan.isStarter, !reached.isEmpty else {
            // The starter prayer's topics aren't saved, so there's nothing to record.
            progress.didCount(reached)
            showSummary()
            return
        }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                // Moves each to the back of the rotation, clears Next Time, and archives
                // Pray Once topics.
                reached.forEach { $0.markPrayed() }
                try modelContext.save()
            },
            onSuccess: {
                progress.didCount(reached)
                showSummary()
            },
            onFailure: { failure in
                // The prayer still ended; the alert says the topics weren't recorded.
                persistenceFailure = failure
                showSummary()
            }
        )
    }

    private func showSummary() {
        withAnimation(.easeInOut) { phase = .summary }
    }

    /// Everything was saved as the session ended, and Keep Praying saves as it's tapped.
    func closeSummary() {
        dismiss()
    }
}

/// Sample topics for the preview, kept for the preview's whole life: the screen saves as it
/// closes, after a preview built inline would have released its store.
@MainActor
private enum PrayerSessionPreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(
            for: PrayerList.self, PrayerTopic.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let family = PrayerList(name: "Family")
        container.mainContext.insert(family)
        let surgery = PrayerTopic(title: "Mom's surgery", notes: "Knee replacement on Tuesday.", category: .health, list: family)
        let spouse = PrayerTopic(title: "My spouse", category: .family, list: family)
        spouse.isPinned = true
        [surgery, spouse].forEach(container.mainContext.insert)
        return container
    }()

    static var topics: [PrayerTopic] {
        ((try? container.mainContext.fetch(FetchDescriptor<PrayerTopic>())) ?? []).sorted { $0.title < $1.title }
    }
}

#Preview {
    PrayerSessionView(plan: PrayerSessionPlan(topics: PrayerSessionPreviewData.topics))
        .modelContainer(PrayerSessionPreviewData.container)
}
