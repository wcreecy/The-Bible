import SwiftData
import SwiftUI
import UIKit

/// Whether Verse by Verse in the Bible tab wants the tab bar and status bar out of the way.
/// ContentView applies it only while the Bible tab is selected: hiding the tab bar from inside a
/// tab once left it hidden in whichever tab came next.
@Observable
final class VerseByVerseTabBar {
    static let shared = VerseByVerseTabBar()
    var isHidden = false
}

struct FocusReadingView: View {
    let initialLocation: FocusVerseLocation
    @AppStorage(AppStorageKey.verseByVerseFontSize) private var verseByVerseFontSize = 17.0
    let onLocationChange: (FocusVerseLocation) -> Void
    /// The verse on screen, or `nil` while a chapter title page is shown.
    let onVisibleVerseChange: (FocusVerseLocation?) -> Void
    let onExit: () -> Void
    /// Shows the whole chapter in the regular reader. Nil where there's no reader to return to.
    let onShowFullChapter: (() -> Void)?
    /// True in the reader, where leaving is the reader's Back (to the chapter grid) rather than ×.
    let exitsBack: Bool
    /// True in the Bible tab, where the tab bar comes and goes with the controls.
    let hidesTabBarWithControls: Bool
    /// False when the host keeps the screen awake itself (Guided Prayer), so leaving here
    /// doesn't let the host's screen sleep.
    let managesScreenSleep: Bool

    /// Index of the page on screen in `pageMap`.
    @State private var visiblePageIndex: Int?
    // Position is reported only once scrolling settles, not for every page passed mid-swipe.
    @State private var scrollPhase: ScrollPhase = .idle
    @State private var lastReportedPageIndex: Int?
    @State private var showsControls = false
    @State private var continuationButtonFrames: [CGRect] = []
    @State private var isLocationPickerPresented = false
    /// Owned here so the picker's query survives dismissing it with Cancel.
    @State private var locationSearchText = ""
    /// The action buttons' height, so the verse toast sits just above it at any text size.
    @State private var controlsHeight: CGFloat = 56
    @State private var chapterInsightsDismissal = StudySheetDismissal()
    @State private var verseToast = VerseActionToastState()
    @AppStorage(AppStorageKey.hasSeenVerseByVerseHintV2) private var hasSeenControlsHint = false
    @AppStorage(AppStorageKey.verseByVerseDragTipCount) private var dragTipCount = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Lets the screen sleep once the page has gone untouched for `screenAwakeLimit`.
    @State private var screenSleepTask: Task<Void, Never>?

    /// A jump made in code (opening, Go to Verse, or a scrub) that hasn't landed yet.
    /// False until the opening jump lands, so the first page isn't seen before the reader's verse.
    @State private var isPlaced = false
    /// Jumps scroll to a computed offset rather than a page's id. Every page is exactly one
    /// screen tall, so `index × pageHeight` is exact, where id-based scrolling (the
    /// `scrollPosition(id:)` binding or `ScrollViewProxy.scrollTo`) landed jumps off center.
    @State private var position = ScrollPosition()
    /// The page height and top inset, from the scroll view, for computing those offsets.
    @State private var pageMetrics = FocusPageMetrics()
    /// The first page in the scroll view. It holds a stretch of pages around the reader rather
    /// than the whole Bible: jumping tens of millions of points down one lazy stack (Revelation
    /// is page 32,000) stalled the screen for about a second and still landed hundreds of pages
    /// off. A far jump moves the stretch instead, so no scroll is ever longer than `windowRadius`.
    @State private var windowStart: Int
    @State private var jumpRequest: FocusJump?
    /// While holding and dragging to choose a verse, with edge holds to cross chapters.
    @State private var scrub: FocusScrub?
    /// Holding at an edge advances one verse at a time; nil pauses automatic movement.
    @State private var scrubEdgeDirection: Int?
    /// True once an edge hold has waited long enough to start moving on its own.
    @State private var isScrubEdgeAdvancing = false
    /// The bottom of the scrub window. Dragging stops short of it, so the finger never covers
    /// the reference it's choosing; the top edge hold starts just below it.
    @State private var scrubLabelBottom: CGFloat = 0
    /// True from the moment the hold is recognized until the finger lifts or the system
    /// cancels the gesture; its reset is what ends a scrub, so one can't be left half-open.
    @GestureState private var isHoldingToScrub = false
    /// When the last scrub ended. Lifting after a hold can also count as a tap, which shouldn't
    /// toggle the controls.
    @State private var scrubEndedAt: Date?
    /// The screen's height, which the whole chapter's scrub range is fitted to.
    @State private var screenHeight: CGFloat = 800
    /// Where the reader was before choosing somewhere else, offered for a few seconds after.
    @State private var returnPoint: FocusReturnPoint?

    /// How long the screen stays on with no page turn or tap: long enough to stay with one
    /// verse, short enough that a phone set down doesn't stay lit.
    static let screenAwakeLimit: TimeInterval = 30 * 60
    /// How many jumps show the drag tips under the scrub window.
    static let dragTipLimit = 3
    /// Pages kept on each side of the reader in the scroll view.
    static let windowRadius = 150
    /// How close to either end of the stretch the reader can get before it's re-centered.
    static let windowMargin = 40

    static func windowStart(centeredOn index: Int, pageCount: Int) -> Int {
        max(0, min(index - windowRadius, pageCount - (windowRadius * 2 + 1)))
    }

    /// The pages in the scroll view, by their number across the whole Bible.
    private var windowPages: Range<Int> {
        windowStart..<min(windowStart + Self.windowRadius * 2 + 1, pageMap.pageCount)
    }

    // Maps page numbers to Bible locations; pages themselves are built only when shown.
    private let pageMap: FocusPageMap

    init(
        initialLocation: FocusVerseLocation,
        onLocationChange: @escaping (FocusVerseLocation) -> Void,
        onVisibleVerseChange: @escaping (FocusVerseLocation?) -> Void,
        onExit: @escaping () -> Void,
        onShowFullChapter: (() -> Void)? = nil,
        exitsBack: Bool = false,
        hidesTabBarWithControls: Bool = false,
        managesScreenSleep: Bool = true
    ) {
        self.initialLocation = initialLocation
        self.onLocationChange = onLocationChange
        self.onVisibleVerseChange = onVisibleVerseChange
        self.onExit = onExit
        self.onShowFullChapter = onShowFullChapter
        self.exitsBack = exitsBack
        self.hidesTabBarWithControls = hidesTabBarWithControls
        self.managesScreenSleep = managesScreenSleep
        let pageMap = FocusPageMap.current()
        self.pageMap = pageMap
        let initialIndex = pageMap.index(of: initialLocation)
        _visiblePageIndex = State(initialValue: initialIndex)
        _windowStart = State(initialValue: Self.windowStart(centeredOn: initialIndex ?? 0, pageCount: pageMap.pageCount))
    }

    private var visiblePage: FocusPage? {
        visiblePageIndex.flatMap(pageMap.page(at:))
    }

    private var currentLocation: FocusVerseLocation {
        visiblePage?.location ?? initialLocation
    }

    private var currentVerse: FocusVerse? {
        guard case .verse(let verse) = visiblePage else { return nil }
        return verse
    }

    /// Reports the page the reader has settled on, once per page.
    private func reportSettledPage() {
        keepScreenAwake()
        guard visiblePageIndex != lastReportedPageIndex else { return }
        lastReportedPageIndex = visiblePageIndex
        guard let page = visiblePage else {
            onVisibleVerseChange(nil)
            return
        }
        onLocationChange(page.location)
        reportVisibleVerse(page)
    }

    private func reportVisibleVerse(_ page: FocusPage) {
        if case .verse(let verse) = page {
            onVisibleVerseChange(verse.location)
        } else {
            onVisibleVerseChange(nil)
        }
    }

    var body: some View {
        @Bindable var chapterInsightsDismissal = chapterInsightsDismissal

        ZStack(alignment: .bottom) {
            // The background steps back behind the controls, so the glass buttons stand out
            // against a busy background. The verse itself stays at full strength.
            if showsControls {
                Color.black.opacity(0.12)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            ScrollView {
                FocusPageList(pageMap: pageMap, pages: windowPages, readerFontSize: verseByVerseFontSize)
                    .equatable()
                    // Read through the environment, so only the pages on screen update.
                    .environment(\.focusShowsControls, showsControls)
                    // The verse steps back while scrubbing, so the chosen reference stands out.
                    .opacity(isPlaced ? (scrub == nil ? 1 : 0.12) : 0)
            }
            .scrollPosition($position)
            // Edge to edge in the reader, where the status bar and tab bar come and go with the
            // controls: pages stay one screen tall, so the verse doesn't move when they do.
            .ignoresSafeArea(.container, edges: hidesTabBarWithControls ? .vertical : [])
            // Snaps to the pages themselves, one per swipe. `.paging` snapped to a grid a little
            // larger than a page, and it also rounded jumps made in code onto that grid, so they
            // landed off center (or on the verse before).
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollIndicators(.hidden)
            .scrollDisabled(scrub != nil)
            .simultaneousGesture(scrubGesture)
            .onChange(of: isHoldingToScrub) { _, isHolding in
                if !isHolding { finishScrub() }
            }
            .onScrollPhaseChange { _, newPhase in
                scrollPhase = newPhase
                if newPhase == .idle {
                    reportSettledPage()
                    // Between swipes, so moving the stretch of pages can't interrupt one.
                    if jumpRequest == nil, let visiblePageIndex, !isComfortablyInWindow(visiblePageIndex) {
                        jump(to: visiblePageIndex)
                    }
                }
            }
            .onChange(of: visiblePageIndex) { _, _ in
                // Programmatic jumps land without a scroll phase change. While one is still
                // settling, the page under the center can briefly be a neighbor, so it reports
                // once it lands instead.
                if scrollPhase == .idle && jumpRequest == nil {
                    reportSettledPage()
                }
            }
            // The page on screen, worked out from the scroll offset. Every page is exactly one
            // screen tall, so this is exact. (`scrollPosition(id:)` was tried first, but setting
            // it placed jumps off center and then held them there.)
            .onScrollGeometryChange(for: FocusPageMetrics.self) { geometry in
                FocusPageMetrics(
                    height: geometry.containerSize.height,
                    topInset: geometry.contentInsets.top,
                    offset: geometry.contentOffset.y
                )
            } action: { _, metrics in
                pageMetrics = metrics
            }
            .onScrollGeometryChange(for: Int.self) { geometry in
                let pageHeight = geometry.containerSize.height
                guard pageHeight > 0 else { return 0 }
                return Int(((geometry.contentOffset.y + geometry.contentInsets.top) / pageHeight).rounded())
            } action: { _, index in
                // Before the opening jump lands, the offset still points at the first page.
                guard isPlaced else { return }
                let pages = windowPages
                visiblePageIndex = min(max(windowStart + index, pages.lowerBound), pages.upperBound - 1)
            }
            .task(id: jumpRequest) {
                guard let jumpRequest else { return }
                await settle(jumpRequest)
            }
            .onAppear {
                VerseByVerseTip().complete()
                FeatureSpotlight.shared.endVerseByVerseShowMe()
                ExploreProgress.markTried(.verseByVerse)
                // Opening lands on the reader's verse the same way a jump does, centered.
                if let visiblePageIndex {
                    jump(to: visiblePageIndex)
                } else {
                    reportSettledPage()
                }
            }
            // The controls stay up until the next tap on the page; there is no timer.
            // Simultaneous, because the hold-to-jump gesture above would otherwise claim the touch.
            .simultaneousGesture(SpatialTapGesture(coordinateSpace: .named("focusReading")).onEnded { value in
                // Continuation buttons are inside the scroll view. Their taps turn the
                // verse's text without also showing or hiding the reader controls.
                keepScreenAwake()
                guard !continuationButtonFrames.contains(where: { $0.contains(value.location) }) else { return }
                toggleControls()
            })
            // Up and down turn verses; left and right turn chapters.
            .simultaneousGesture(chapterSwipeGesture)
            .accessibilityAction(
                named: showsControls ? "Hide Controls" : "Show Controls",
                toggleControls
            )
            .accessibilityAction(named: "Next Chapter") { changeChapter(by: 1) }
            .accessibilityAction(named: "Previous Chapter") { changeChapter(by: -1) }
            .accessibilityAction(named: exitsBack ? "Back to Chapters" : "Exit Verse by Verse", onExit)
            .accessibilityAction(named: "Full Chapter") { onShowFullChapter?() }

            if let scrub, let page = pageMap.page(at: scrub.index) {
                VStack(spacing: 10) {
                    FocusScrubLabel(
                        page: page,
                        fraction: scrub.fraction,
                        originFraction: scrub.originFraction,
                        isAtOrigin: scrub.index == scrub.originIndex,
                        isFine: scrub.isFine,
                        edgeDirection: scrubEdgeDirection,
                        isEdgeAdvancing: isScrubEdgeAdvancing
                    )
                    .onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .named("focusReading")).maxY }) {
                        scrubLabelBottom = $0
                    }
                    // The finer points, for the first few jumps. Below the window, so they don't
                    // move the edge the drag stops at.
                    if dragTipCount < Self.dragTipLimit {
                        FocusDragTip()
                    }
                }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                    .transition(.asymmetric(
                        insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -8)),
                        removal: .opacity
                    ))
            }

            // The way back hangs under the reference pill that made the jump, right-aligned with it.
            VStack(alignment: .trailing, spacing: 8) {
                if showsControls {
                    FocusTopBar(
                        location: currentLocation,
                        isOnVerse: currentVerse != nil,
                        fontSize: $verseByVerseFontSize,
                        onChooseLocation: {
                            isLocationPickerPresented = true
                        },
                        exitsBack: exitsBack,
                        onExit: onExit,
                        onShowFullChapter: onShowFullChapter
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if let returnPoint {
                    FocusReturnChip(reference: returnPoint.reference) {
                        returnToPreviousPlace(returnPoint)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .topTrailing)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .frame(maxHeight: .infinity, alignment: .top)
            .opacity(scrub == nil ? 1 : 0)
            .allowsHitTesting(scrub == nil)
            .accessibilityHidden(scrub != nil)

            if showsControls {
                FocusActionBar(
                    verse: currentVerse,
                    onShowChapterInsights: {
                        chapterInsightsDismissal.isPresented = true
                    }
                )
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { controlsHeight = $0 }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else if !hasSeenControlsHint {
                FocusControlsHint()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            guard height != screenHeight else { return }
            screenHeight = height
            // Every page is one screen tall, so a new height (the cover settling as it opens, or
            // rotating an iPad) moves every page; re-centering keeps the verse in place.
            if scrub == nil, let visiblePageIndex { jump(to: visiblePageIndex) }
        }
        .coordinateSpace(name: "focusReading")
        .onPreferenceChange(FocusContinuationButtonFrames.self) { continuationButtonFrames = $0 }
        .background { keyboardShortcutControls }
        // The same background the reader uses, from Settings.
        .background(AppBackgroundView(tab: .bible))
        .task(id: returnPoint?.id) {
            // Offered long enough to look around the new place, then it steps aside.
            guard returnPoint != nil else { return }
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { returnPoint = nil }
        }
        .task(id: scrubEdgeDirection) {
            isScrubEdgeAdvancing = false
            guard let direction = scrubEdgeDirection else { return }
            do {
                // A deliberate edge hold, rather than merely passing through the edge.
                try await Task.sleep(for: .milliseconds(650))
                isScrubEdgeAdvancing = true
                var stepsInChapter = 0
                while !Task.isCancelled, scrubEdgeDirection == direction, scenePhase == .active {
                    guard let crossedChapter = advanceScrub(by: direction) else { return }
                    if crossedChapter {
                        // A beat on arriving in a new chapter, so lifting can land right there,
                        // then slow again.
                        stepsInChapter = 0
                        try await Task.sleep(for: .milliseconds(700))
                    } else {
                        // Speeds up the longer the hold goes on within a chapter.
                        stepsInChapter += 1
                        let delay = stepsInChapter < 5 ? 300 : (stepsInChapter < 12 ? 180 : 100)
                        try await Task.sleep(for: .milliseconds(delay))
                    }
                }
            } catch { /* Lifting or moving away cancels the edge hold. */ }
        }
        .onDisappear(perform: allowScreenSleep)
        // The tab bar and status bar hide with the controls, so the page stays clear; tapping
        // brings them all back.
        .onChange(of: showsControls) { _, shows in
            if hidesTabBarWithControls { VerseByVerseTabBar.shared.isHidden = !shows }
        }
        // Again on coming back from another tab, which this view disappears for.
        .onAppear {
            if hidesTabBarWithControls { VerseByVerseTabBar.shared.isHidden = !showsControls }
        }
        .onDisappear {
            if hidesTabBarWithControls { VerseByVerseTabBar.shared.isHidden = false }
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from another app or the Lock Screen: keep the screen on again.
            if phase == .active { keepScreenAwake() }
            else { scrubEdgeDirection = nil }
        }
        // Sits above the action buttons, which is where the verse menu lives.
        .verseActionToast($verseToast, bottomPadding: controlsHeight + 28)
        .sheet(isPresented: $isLocationPickerPresented) {
            ReaderBookPickerSheet(
                searchText: $locationSearchText,
                currentBookName: currentLocation.bookName,
                currentChapterNumber: currentLocation.chapterNumber,
                onSelectBook: { book in
                    go(to: FocusVerseLocation(bookName: book.name, chapterNumber: book.chapters.first?.number ?? 1, verseNumber: 0))
                },
                onSelectChapter: { book, chapter in
                    // A chapter opens on its title page.
                    go(to: FocusVerseLocation(bookName: book.name, chapterNumber: chapter.number, verseNumber: 0))
                },
                onSelectReference: { reference in
                    go(to: FocusVerseLocation(
                        bookName: reference.book.name,
                        chapterNumber: reference.chapter.number,
                        verseNumber: reference.reference.startVerse
                    ))
                },
                onCancel: { isLocationPickerPresented = false }
            )
        }
        .sheet(isPresented: $chapterInsightsDismissal.isPresented) {
            ReaderChapterInsightsSheet(
                bookName: currentLocation.bookName,
                chapterNumber: currentLocation.chapterNumber,
                dismissal: chapterInsightsDismissal
            )
        }
    }

    /// Moving the scroll position reports the new location through onChange. A book alone
    /// (verse 0) opens on its first chapter's title page.
    private func go(to location: FocusVerseLocation) {
        if let index = pageMap.index(of: location) {
            if index != visiblePageIndex { offerReturn() }
            jump(to: index)
        }
        locationSearchText = ""
        isLocationPickerPresented = false
    }

    /// Offers the way back to the page showing now, before a jump somewhere else.
    private func offerReturn() {
        guard let current = visiblePageIndex else { return }
        withAnimation(.snappy) {
            returnPoint = FocusReturnPoint(index: current, reference: reference(forPage: current))
        }
    }

    private func returnToPreviousPlace(_ point: FocusReturnPoint) {
        withAnimation(.snappy) { returnPoint = nil }
        jump(to: point.index)
        Haptics.selection()
    }

    /// "John 3:16", or "John 3" for a chapter's title page.
    private func reference(forPage index: Int) -> String {
        switch pageMap.page(at: index) {
        case .chapter(let bookName, let chapterNumber, _):
            "\(bookName) \(chapterNumber)"
        case .verse(let verse):
            verse.location.reference
        case nil:
            currentLocation.reference
        }
    }

    // MARK: Chapters and verses

    /// A clearly sideways swipe turns the chapter. Mostly-vertical drags are left to the verse
    /// paging, so a slightly slanted verse swipe never changes the chapter.
    private var chapterSwipeGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let horizontal = value.translation.width
                let vertical = value.translation.height
                guard scrub == nil, abs(horizontal) > 70, abs(horizontal) > abs(vertical) * 2 else { return }
                // Swiping left brings the next chapter in, as turning a page does.
                changeChapter(by: horizontal < 0 ? 1 : -1)
            }
    }

    /// Opens the title page of the chapter `offset` chapters away. At either end of the
    /// Bible there is nowhere to go, so nothing happens.
    private func changeChapter(by offset: Int) {
        guard let current = visiblePageIndex,
              let target = pageMap.chapterTitlePage(from: current, offset: offset) else { return }
        jump(to: target)
        Haptics.selection()
        keepScreenAwake()
    }

    private func changeVerse(by offset: Int) {
        guard let current = visiblePageIndex else { return }
        let target = min(max(current + offset, 0), pageMap.pageCount - 1)
        guard target != current else { return }
        jump(to: target)
        keepScreenAwake()
    }

    /// Arrow keys and Go to Verse for a hardware keyboard, listed when Command is held.
    private var keyboardShortcutControls: some View {
        Group {
            Button("Previous Verse") { changeVerse(by: -1) }
                .keyboardShortcut(.upArrow, modifiers: [])
            Button("Next Verse") { changeVerse(by: 1) }
                .keyboardShortcut(.downArrow, modifiers: [])
            Button("Previous Chapter") { changeChapter(by: -1) }
                .keyboardShortcut(.leftArrow, modifiers: [])
            Button("Next Chapter") { changeChapter(by: 1) }
                .keyboardShortcut(.rightArrow, modifiers: [])
            Button("Go to Verse") { isLocationPickerPresented = true }
                .keyboardShortcut("l", modifiers: .command)
        }
        .disabled(isLocationPickerPresented || chapterInsightsDismissal.isPresented || scrub != nil)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func toggleControls() {
        if let scrubEndedAt, Date().timeIntervalSince(scrubEndedAt) < 0.5 { return }
        keepScreenAwake()
        withAnimation(.snappy) {
            showsControls.toggle()
        }
        hasSeenControlsHint = true
    }

    // MARK: Hold and drag to jump

    /// Hold still on the page, then drag up or down to move through the chapter's verses;
    /// lifting lands on the one shown. Sliding sideways slows it to one verse at a time.
    /// A quick swipe still turns one page, because the hold must finish before the finger moves.
    private var scrubGesture: some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            // Measured in the same space as the screen height and the scrub window's bottom.
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("focusReading")))
            .updating($isHoldingToScrub) { value, isHolding, _ in
                if case .second(true, _) = value { isHolding = true }
            }
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if scrub == nil { beginScrub() }
                if let drag {
                    moveScrub(by: drag.translation)
                    // The top edge starts below the scrub window; anything above it counts too.
                    scrubEdgeDirection = drag.location.y < scrubLabelBottom + scrubEdgeSize ? 1
                        : (drag.location.y > screenHeight - scrubEdgeSize ? -1 : nil)
                }
            }
    }

    /// How tall each edge-hold band is.
    private var scrubEdgeSize: CGFloat { min(72, screenHeight * 0.15) }

    private func beginScrub() {
        guard let current = visiblePageIndex,
              let verses = pageMap.versePages(inChapterContaining: current) else { return }
        // From a chapter's title page, the scrub starts at its first verse.
        let start = min(max(current, verses.lowerBound), verses.upperBound)
        withAnimation(.easeOut(duration: 0.2)) {
            scrub = FocusScrub(verses: verses, originIndex: start, startIndex: start, index: start)
        }
        Haptics.selection()
        keepScreenAwake()
    }

    /// Dragging up moves to later verses, as swiping up turns to the next one. The whole
    /// chapter fits between the scrub window and the bottom edge, so even Psalm 119 is one
    /// drag away. With the finger slid sideways, as in the video scrubber, each verse gets a
    /// comfortable distance instead, for landing on one exactly.
    private func moveScrub(by translation: CGSize) {
        guard var current = scrub else { return }
        let verticalTranslation = translation.height
        current.latestTranslation = verticalTranslation
        // A gap between turning fine on and off, so a finger near the line doesn't flicker.
        let sideways = abs(translation.width)
        let isFine = current.isFine ? sideways > 30 : sideways > 50
        if isFine != current.isFine {
            // Re-anchored, so changing speed keeps the verse shown.
            current.isFine = isFine
            current.startIndex = current.index
            current.startTranslation = verticalTranslation
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
        let dragSpan = max(screenHeight * 0.4, screenHeight - scrubLabelBottom - scrubEdgeSize * 2)
        let wholeChapterPointsPerVerse = min(36, max(2, dragSpan / CGFloat(current.verses.count)))
        let pointsPerVerse = isFine ? max(28, wholeChapterPointsPerVerse) : wholeChapterPointsPerVerse
        let steps = Int((-(verticalTranslation - current.startTranslation) / pointsPerVerse).rounded())
        let target = min(max(current.startIndex + steps, current.verses.lowerBound), current.verses.upperBound)
        let previous = current.index
        current.index = target
        scrub = current
        if target != previous {
            playScrubHaptic(from: previous, to: target, in: current, isDense: pointsPerVerse < 10)
        }
    }

    /// A firmer tap on the verse the scrub began on, so the way back can be felt. In long
    /// chapters a tick for every verse blurs into a buzz, so only every fifth verse and the
    /// chapter's first and last tick there.
    private func playScrubHaptic(from previous: Int, to target: Int, in scrub: FocusScrub, isDense: Bool) {
        if target == scrub.originIndex {
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            return
        }
        if isDense {
            let first = scrub.verses.lowerBound
            let isChapterEnd = target == first || target == scrub.verses.upperBound
            // Verse positions counted from 1, so this ticks on passing verse 5, 10, 15…
            let passedFifth = (previous - first + 1) / 5 != (target - first + 1) / 5
            guard isChapterEnd || passedFifth else { return }
        }
        Haptics.selection()
    }

    /// Keeps edge scrolling slow and predictable, including across chapter and book boundaries.
    /// Returns whether the step crossed into another chapter, or nil with nowhere left to go.
    private func advanceScrub(by direction: Int) -> Bool? {
        guard var current = scrub,
              let target = pageMap.adjacentVersePage(from: current.index, direction: direction),
              let verses = pageMap.versePages(inChapterContaining: target) else { return nil }
        let crossedChapter = verses != current.verses
        let previous = current.index
        current.verses = verses
        current.index = target
        // Re-anchor direct dragging to the current finger position after each automatic step,
        // so leaving the edge cannot snap back into the previous chapter.
        current.startIndex = target
        current.startTranslation = current.latestTranslation
        scrub = current
        if crossedChapter {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } else {
            playScrubHaptic(from: previous, to: target, in: current, isDense: false)
        }
        return crossedChapter
    }

    /// Lands on the chosen verse in one step, rather than paging through every verse between.
    private func finishScrub() {
        scrubEdgeDirection = nil
        guard let finished = scrub else { return }
        scrubEndedAt = Date()
        withAnimation(.easeOut(duration: 0.2)) {
            scrub = nil
        }
        dragTipCount = min(dragTipCount + 1, Self.dragTipLimit)
        guard finished.index != visiblePageIndex else { return }
        offerReturn()
        jump(to: finished.index)
    }

    // MARK: Jumps

    /// Moves straight to a page, without animating through the ones between.
    private func jump(to index: Int) {
        // Marked first, so the page change below waits to be reported until the jump lands.
        jumpRequest = FocusJump(index: index)
        visiblePageIndex = index
        guard !isComfortablyInWindow(index) else { return }
        // Moves the stretch of pages to center on the destination, scrolling in the same update
        // so the old offset never shows the new pages. `settle` then makes it exact.
        let newStart = Self.windowStart(centeredOn: index, pageCount: pageMap.pageCount)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            windowStart = newStart
            if pageMetrics.height > 0 {
                position.scrollTo(y: pageMetrics.offset(forPage: index - newStart))
            }
        }
    }

    /// Whether a page is in the scroll view and not near either end of it. The Bible's own
    /// first and last pages count as comfortable, since there's nothing beyond them.
    private func isComfortablyInWindow(_ index: Int) -> Bool {
        let pages = windowPages
        guard pages.contains(index) else { return false }
        let nearStart = pages.lowerBound > 0 && index < pages.lowerBound + Self.windowMargin
        let nearEnd = pages.upperBound < pageMap.pageCount && index >= pages.upperBound - Self.windowMargin
        return !nearStart && !nearEnd
    }

    /// Scrolls the page to fill the screen, at the offset paging itself would settle on.
    ///
    /// The scroll view doesn't always end up exactly where it's asked to after a long jump
    /// (each jump was off by a different amount), so this reads back where it actually landed
    /// and corrects by the measured difference until it lands on the page.
    private func settle(_ jump: FocusJump) async {
        // A jump can come before the scroll view's first layout, while its size is unknown.
        for _ in 0..<20 where pageMetrics.height <= 0 {
            try? await Task.sleep(for: .milliseconds(16))
            guard !Task.isCancelled else { return }
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        let localIndex = jump.index - windowStart
        let target = pageMetrics.offset(forPage: localIndex)
        var request = target
        var previousLanding: CGFloat?
        for _ in 0..<6 {
            withTransaction(transaction) {
                position.scrollTo(y: request)
            }
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
            let landing = pageMetrics.offset
            let error = target - landing
            if abs(error) < 1 { break }
            // Paging snaps to the page itself, which can sit a few points from the computed
            // offset (the top inset). Once the page is on screen and asking again doesn't move
            // it, it has landed; retrying only spent the remaining attempts.
            let landedPage = Int(((landing + pageMetrics.topInset) / pageMetrics.height).rounded())
            if landedPage == localIndex, let previousLanding, abs(landing - previousLanding) < 1 { break }
            previousLanding = landing
            request += error
        }
        // The first landing fades the verse in, which is all that's seen of opening.
        if !isPlaced {
            withAnimation(.easeOut(duration: 0.25)) { isPlaced = true }
        }
        jumpRequest = nil
        reportSettledPage()
    }

    /// Keeps the screen on for `screenAwakeLimit` from now. Leaving lets it sleep right away.
    private func keepScreenAwake() {
        guard managesScreenSleep else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        screenSleepTask?.cancel()
        screenSleepTask = Task {
            try? await Task.sleep(for: .seconds(Self.screenAwakeLimit))
            guard !Task.isCancelled else { return }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func allowScreenSleep() {
        guard managesScreenSleep else { return }
        screenSleepTask?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

/// The scroll view's page height and top inset, which together place every page exactly.
private struct FocusPageMetrics: Equatable {
    var height: CGFloat = 0
    var topInset: CGFloat = 0
    /// Where the scroll view actually is, to check a jump against.
    var offset: CGFloat = 0

    /// The offset that shows a page filling the screen, where paging itself would settle.
    func offset(forPage index: Int) -> CGFloat {
        CGFloat(index) * height - topInset
    }
}

/// The page the reader left by choosing a new place, and its reference for the chip.
private struct FocusReturnPoint: Equatable {
    let id = UUID()
    let index: Int
    let reference: String
}

/// "Back to John 3:16", offered for a few seconds after choosing a new place.
private struct FocusReturnChip: View {
    let reference: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Back to \(reference)", systemImage: "arrow.uturn.backward")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.primary)
        .buttonStyle(.glass)
        .controlSize(.small)
        .accessibilityHint("Returns to where you were before choosing a new place")
    }
}

/// One jump made in code. Each has its own identity, so jumping to the same page again re-aims.
private struct FocusJump: Equatable {
    let id = UUID()
    let index: Int
}

/// A scrub in progress: the chapter's verse pages, where it began, and the verse it's on now.
private struct FocusScrub: Equatable {
    var verses: ClosedRange<Int>
    /// The verse the scrub began on. Unlike `startIndex`, edge holds never move it.
    let originIndex: Int
    var startIndex: Int
    var index: Int
    var startTranslation: CGFloat = 0
    var latestTranslation: CGFloat = 0
    /// Slid sideways for one verse at a time.
    var isFine = false

    /// How far through the chapter the chosen verse is.
    var fraction: Double {
        Double(index - verses.lowerBound + 1) / Double(verses.count)
    }

    /// Where the scrub began, while it's still in that chapter.
    var originFraction: Double? {
        guard verses.contains(originIndex) else { return nil }
        return Double(originIndex - verses.lowerBound + 1) / Double(verses.count)
    }
}

/// The verse a scrub would land on, kept above the reader’s finger in the top safe area:
/// its reference and opening words, where it sits in the chapter (with a tick where the scrub
/// began), and whether an edge hold is about to move on its own. Every row keeps its space,
/// so the window's bottom, which the drag stops at, stays put.
private struct FocusScrubLabel: View {
    let page: FocusPage
    let fraction: Double
    let originFraction: Double?
    /// On the verse the scrub began on, so lifting would stay put.
    let isAtOrigin: Bool
    let isFine: Bool
    let edgeDirection: Int?
    let isEdgeAdvancing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var verseText: String {
        if case .verse(let verse) = page { verse.text } else { "" }
    }

    var body: some View {
        VStack(spacing: 10) {
            // The largest size the chapter's longest reference fits on one line, so the
            // reference neither wraps nor changes size as the verse number grows.
            ViewThatFits(in: .horizontal) {
                referenceText(font: .title)
                referenceText(font: .title2)
                referenceText(font: .title3)
                    .minimumScaleFactor(0.6)
            }
            Text(verseText)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
            FocusChapterProgress(
                fraction: fraction,
                width: 160,
                markerFraction: originFraction,
                isMarkerReached: isAtOrigin
            )
                .padding(.top, 4)
            statusRow
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 20)
        .frame(maxWidth: 360)
        .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(true)
    }

    /// The chapter's last verse reference, as wide as any in the chapter with even-width digits.
    private var widestReference: String {
        guard case .verse(let verse) = page, verse.lastVerseNumber > 0 else { return page.location.reference }
        return "\(verse.location.bookName) \(verse.location.chapterNumber):\(verse.lastVerseNumber)"
    }

    /// The reference, laid out over a hidden copy of the widest one so every verse in the
    /// chapter takes the same space.
    private func referenceText(font: Font) -> some View {
        ZStack {
            Text(widestReference)
                .hidden()
            Text(page.location.reference)
                .contentTransition(reduceMotion ? .identity : .numericText())
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: page.location.reference)
        }
        .font(font.weight(.semibold))
        .monospacedDigit()
        .lineLimit(1)
    }

    /// While the finger rests at an edge: first asking for a longer hold, then pulsing while
    /// verses advance on their own. Otherwise, whether it's moving one verse at a time.
    @ViewBuilder
    private var statusRow: some View {
        Group {
            if let edgeDirection {
                Label {
                    Text(isEdgeAdvancing ? (edgeDirection > 0 ? "Going on" : "Going back")
                         : (edgeDirection > 0 ? "Keep holding to go on" : "Keep holding to go back"))
                } icon: {
                    Image(systemName: edgeDirection > 0 ? "chevron.up" : "chevron.down")
                        .symbolEffect(.pulse, isActive: isEdgeAdvancing && !reduceMotion)
                }
            } else {
                Label("One verse at a time", systemImage: "arrow.left.and.right")
                    .opacity(isFine ? 1 : 0)
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .animation(.easeOut(duration: 0.15), value: edgeDirection)
        .animation(.easeOut(duration: 0.15), value: isFine)
    }
}

private struct FocusControlsHint: View {
    var body: some View {
        Text("Swipe up for the next verse, sideways for chapters\nTap for controls · Hold and drag to jump")
            .multilineTextAlignment(.center)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.thinMaterial, in: Capsule())
            .accessibilityHidden(true)
    }
}

/// The finer points of hold and drag, shown under the scrub window for the first few jumps.
private struct FocusDragTip: View {
    var body: some View {
        Text("Slide sideways for one verse at a time\nHold at the top or bottom to cross chapters")
            .multilineTextAlignment(.center)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.thinMaterial, in: Capsule())
            .accessibilityHidden(true)
    }
}

/// The reference, which opens Go to Verse, and the way out, along the top of the screen.
private struct FocusTopBar: View {
    let location: FocusVerseLocation
    /// False on a chapter's title page, which names the chapter alone.
    let isOnVerse: Bool
    @Binding var fontSize: Double
    let onChooseLocation: () -> Void
    /// Shows the reader's Back arrow rather than ×.
    let exitsBack: Bool
    let onExit: () -> Void
    var onShowFullChapter: (() -> Void)? = nil

    private var reference: String {
        isOnVerse ? location.reference : "\(location.bookName) \(location.chapterNumber)"
    }

    /// The reference with the book's short name ("Rev 22:21"), so long books fit beside the
    /// buttons. VoiceOver still reads the full name.
    private var shortReference: String {
        let book = BibleBookAbbreviation.short(for: location.bookName)
        return isOnVerse
            ? "\(book) \(location.chapterNumber):\(location.verseNumber)"
            : "\(book) \(location.chapterNumber)"
    }

    var body: some View {
        GlassEffectContainer {
            // Two groups, so the space between them is the only gap the spacer adds; as one row
            // the spacer cost a second gap the reference needed.
            HStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button(action: onExit) {
                        Image(systemName: exitsBack ? "chevron.backward" : "xmark")
                            .frame(width: 24, height: 24)
                    }
                    .buttonBorderShape(.circle)
                    .accessibilityLabel(exitsBack ? "Back to chapters" : "Exit Verse by Verse")

                    FocusTextSizeButton(fontSize: $fontSize)
                }

                Spacer(minLength: 12)

                HStack(spacing: 12) {
                    // With the reference, on the "where you are" side, rather than beside Back:
                    // both leave Verse by Verse, and side by side they were easy to mistake.
                    if let onShowFullChapter {
                        // The reverse of the reader's Verse by Verse button.
                        Button(action: onShowFullChapter) {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .frame(width: 24, height: 24)
                        }
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Full Chapter")
                        .accessibilityHint("Shows the whole chapter in the regular reader, at this verse")
                    }

                    Button(action: onChooseLocation) {
                        HStack(spacing: 6) {
                            Text(shortReference)
                                .monospacedDigit()
                                .lineLimit(1)
                                // The widest short references (1 Thess 5:28) need a little
                                // more room than an iPhone row has.
                                .minimumScaleFactor(0.85)
                            Image(systemName: "chevron.down")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(height: 24)
                    }
                    .buttonBorderShape(.capsule)
                    .accessibilityLabel("Choose book, chapter, and verse")
                    .accessibilityHint("Currently \(reference)")
                }
                // Ahead of the spacer, which otherwise shared the free width and cut the
                // reference short with room to spare.
                .layoutPriority(1)
            }
            .font(.headline)
            .foregroundStyle(.primary)
            .buttonStyle(.glass)
            .controlSize(.large)
        }
    }
}

/// The verse's actions, floating under the verse.
private struct FocusActionBar: View {
    let verse: FocusVerse?
    let onShowChapterInsights: () -> Void

    var body: some View {
        Group {
            if let verse, !verse.text.isEmpty {
                VerseActionMenu(
                    verse: VerseActionReference(
                        bookName: verse.location.bookName,
                        chapterNumber: verse.location.chapterNumber,
                        verseNumber: verse.location.verseNumber,
                        verseText: verse.text
                    ),
                    presentation: .focus,
                    onShowChapterInsights: onShowChapterInsights
                )
            } else {
                // A title page or an omitted verse has nothing to save, but the chapter
                // still has insights.
                Button(action: onShowChapterInsights) {
                    Image(systemName: "lightbulb")
                        .frame(width: 24, height: 24)
                }
                .foregroundStyle(.primary)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("Chapter Insights")
            }
        }
        .font(.headline)
    }
}

private struct FocusVersePage: View {
    let verse: FocusVerse
    let readerFontSize: Double

    @Query private var favorites: [Favorite]
    /// The chapter's notes; a note on several verses counts for each of them.
    @Query private var chapterNotes: [VerseNote]
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// The top bar shows the reference while the controls are up, so the page hides its own.
    @Environment(\.focusShowsControls) private var showsControls
    @ScaledMetric(relativeTo: .body) private var defaultReaderFontSize: CGFloat = 17
    @AppStorage(RedLetterText.suppliedWordsInItalicsKey) private var italicizesSuppliedWords = false

    @State private var footerHeight: CGFloat = 48
    /// The reading plan panel under the verse where a plan reading ends; 0 elsewhere.
    @State private var planPanelHeight: CGFloat = 0
    /// The KJV's note under a letter's last verse; 0 elsewhere.
    @State private var subscriptionHeight: CGFloat = 0

    init(verse: FocusVerse, readerFontSize: Double) {
        self.verse = verse
        self.readerFontSize = readerFontSize
        let bookName = verse.location.bookName
        let chapterNumber = verse.location.chapterNumber
        let verseNumber = verse.location.verseNumber
        _favorites = Query(filter: #Predicate<Favorite> {
            $0.bookName == bookName && $0.chapterNumber == chapterNumber && $0.verseNumber == verseNumber
        })
        _chapterNotes = Query(filter: #Predicate<VerseNote> {
            $0.bookName == bookName && $0.chapterNumber == chapterNumber
        })
    }

    private var focusFontAdjustment: CGFloat {
        horizontalSizeClass == .regular ? 4 : 0
    }

    private var isFavorite: Bool { !favorites.isEmpty }

    /// The notes covering this verse, a note starting here before one that only spans it,
    /// as the reader orders them.
    private var notes: [VerseNote] {
        let location = verse.location
        return chapterNotes
            .filter { $0.covers(bookName: location.bookName, chapterNumber: location.chapterNumber, verseNumber: location.verseNumber) }
            .sorted { ($0.verseNumber == location.verseNumber ? 0 : 1) < ($1.verseNumber == location.verseNumber ? 0 : 1) }
    }

    private var highlightColor: VerseHighlightColor? {
        notes.first { !$0.highlightColor.isEmpty }
            .flatMap { VerseHighlightColor(rawValue: $0.highlightColor) }
    }

    /// A note with writing of its own, not just a highlight.
    private var hasNote: Bool {
        notes.contains {
            let title = $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let content = $0.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return !title.isEmpty || (!content.isEmpty && content != $0.reference)
        }
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 24) {
                if verse.text.isEmpty {
                    Text(Verse.omittedNote(in: BibleRepository.shared.activeTranslation))
                        .font(.body)
                        .italic()
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    FocusVerseContinuation(
                        verse: verse,
                        fontSize: defaultReaderFontSize + CGFloat(readerFontSize - 17) + focusFontAdjustment,
                        availableSize: CGSize(
                            width: min(680, geometry.size.width) - 28,
                            height: geometry.size.height - footerHeight - 24 - 20
                                - (planPanelHeight > 0 ? planPanelHeight + 24 : 0)
                                - (subscriptionHeight > 0 ? subscriptionHeight + 24 : 0)
                        ),
                        italicizesSuppliedWords: italicizesSuppliedWords
                    )
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background((highlightColor?.color.opacity(0.24) ?? .clear), in: .rect(cornerRadius: 14))
                        .background {
                            HighlightPreviewWash(
                                bookName: verse.location.bookName,
                                chapterNumber: verse.location.chapterNumber,
                                verseNumber: verse.location.verseNumber
                            )
                            .clipShape(.rect(cornerRadius: 14))
                        }
                        .animation(.easeOut(duration: 0.2), value: highlightColor)
                }

                VStack(spacing: 10) {
                    HStack(spacing: 6) {
                        Text(verse.location.reference)
                        // Marks for what's saved, so a kept verse shows it without opening the menu.
                        if isFavorite {
                            Image(systemName: "heart.fill")
                                .foregroundStyle(.red)
                        }
                        if hasNote {
                            Image(systemName: "note.text")
                        }
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    // The controls show the reference and the verse's actions, so the whole line steps
                    // aside while they're up. Opacity keeps the verse from shifting.
                    .opacity(showsControls ? 0 : 1)

                    // How far through the chapter this verse is, so a long chapter's end is in sight.
                    if verse.lastVerseNumber > 1 {
                        FocusChapterProgress(
                            fraction: Double(verse.location.verseNumber) / Double(verse.lastVerseNumber)
                        )
                    }
                }
                .accessibilityHidden(true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { footerHeight = $0 }

                // After a letter's last verse, the KJV's note on where it was written.
                if let subscription = verse.subscription {
                    ReaderBookSubscription(text: subscription)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { subscriptionHeight = $0 }
                }

                // Where a plan reading ends: the same panel the regular reader shows after it,
                // with the next reading or finishing the day. It shows itself only on that verse
                // (the chapter's last verse stands for "the end of the chapter").
                ReadingPlanReaderPanel(
                    bookName: verse.location.bookName,
                    chapterNumber: verse.location.chapterNumber,
                    afterVerse: verse.location.verseNumber == verse.lastVerseNumber ? nil : verse.location.verseNumber
                )
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { planPanelHeight = $0 }
                // Its buttons are taps on the page, which would otherwise also show or hide the
                // controls.
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: FocusContinuationButtonFrames.self,
                            value: [geometry.frame(in: .named("focusReading"))]
                        )
                    }
                }
            }
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(32)
        .accessibilityElement(children: .contain)
        .accessibilityValue(accessibilityStatus)
    }

    private var accessibilityStatus: String {
        var statuses: [String] = []
        if verse.lastVerseNumber > 1 {
            statuses.append("Verse \(verse.location.verseNumber) of \(verse.lastVerseNumber)")
        }
        if let highlightColor { statuses.append(String(localized: "Highlighted \(highlightColor.name)")) }
        if isFavorite { statuses.append("Favorite") }
        if hasNote { statuses.append("Has note") }
        return statuses.joined(separator: ", ")
    }
}

private extension EnvironmentValues {
    /// Whether Verse by Verse is showing its controls.
    @Entry var focusShowsControls = false
}

struct FocusVerseLocation: Equatable {
    let bookName: String
    let chapterNumber: Int
    let verseNumber: Int

    var id: String {
        "verse-\(bookName)-\(chapterNumber)-\(verseNumber)"
    }

    /// "John 3:16".
    var reference: String {
        "\(bookName) \(chapterNumber):\(verseNumber)"
    }
}

enum FocusPage: Identifiable {
    case chapter(bookName: String, chapterNumber: Int, verseCount: Int)
    case verse(FocusVerse)

    var id: String {
        switch self {
        case .chapter(let bookName, let chapterNumber, _):
            "chapter-\(bookName)-\(chapterNumber)"
        case .verse(let verse):
            verse.location.id
        }
    }

    var location: FocusVerseLocation {
        switch self {
        case .chapter(let bookName, let chapterNumber, _):
            FocusVerseLocation(
                bookName: bookName,
                chapterNumber: chapterNumber,
                verseNumber: 1
            )
        case .verse(let verse):
            verse.location
        }
    }
}

/// The lazily built list of the Focus Mode pages around the reader. It is equatable so
/// changes elsewhere in Focus Mode (controls, scroll phase) skip re-evaluating the pages.
private struct FocusPageList: View, Equatable {
    let pageMap: FocusPageMap
    /// Page numbers across the whole Bible, which are also the pages' identities, so pages
    /// kept when the stretch moves stay the same views.
    let pages: Range<Int>
    let readerFontSize: Double

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.pageMap.pageCount == rhs.pageMap.pageCount && lhs.pages == rhs.pages
            && lhs.readerFontSize == rhs.readerFontSize
    }

    var body: some View {
        // SwiftUI creates only the pages near the screen.
        LazyVStack(spacing: 0) {
            ForEach(pages, id: \.self) { index in
                if let page = pageMap.page(at: index) {
                    FocusPageView(page: page, readerFontSize: readerFontSize)
                        .containerRelativeFrame(.vertical)
                }
            }
        }
        .scrollTargetLayout()
    }
}

/// Numbers every Focus Mode page across the Bible (a title page per chapter followed by
/// its verses) without building them. One entry per chapter locates any page number.
struct FocusPageMap {
    private struct ChapterEntry {
        let bookIndex: Int
        let chapterIndex: Int
        /// Page number of this chapter's title page; its verses follow it.
        let firstPage: Int
        let verseCount: Int
    }

    private let books: [Book]
    private let chapters: [ChapterEntry]
    private let chapterLookup: [String: Int]
    let pageCount: Int

    private static var cached: (translation: BibleTranslation, map: FocusPageMap)?

    /// The map for the active translation, built once rather than each time the reader
    /// redraws Focus Mode.
    static func current() -> FocusPageMap {
        let translation = BibleRepository.shared.activeTranslation
        if let cached, cached.translation == translation, cached.map.pageCount > 0 {
            return cached.map
        }
        let map = FocusPageMap(books: BibleData.books)
        cached = (translation, map)
        return map
    }

    init(books: [Book]) {
        self.books = books
        var chapters: [ChapterEntry] = []
        var lookup: [String: Int] = [:]
        var nextPage = 0
        for (bookIndex, book) in books.enumerated() {
            for (chapterIndex, chapter) in book.chapters.enumerated() {
                lookup[Self.key(book.name, chapter.number)] = chapters.count
                chapters.append(ChapterEntry(
                    bookIndex: bookIndex,
                    chapterIndex: chapterIndex,
                    firstPage: nextPage,
                    verseCount: chapter.verses.count
                ))
                nextPage += 1 + chapter.verses.count
            }
        }
        self.chapters = chapters
        chapterLookup = lookup
        pageCount = nextPage
    }

    func page(at index: Int) -> FocusPage? {
        guard let entry = entry(containing: index) else { return nil }
        let book = books[entry.bookIndex]
        let chapter = book.chapters[entry.chapterIndex]
        let offset = index - entry.firstPage
        guard offset > 0 else {
            return .chapter(bookName: book.name, chapterNumber: chapter.number, verseCount: chapter.verses.count)
        }
        let verse = chapter.verses[offset - 1]
        return .verse(FocusVerse(
            location: FocusVerseLocation(bookName: book.name, chapterNumber: chapter.number, verseNumber: verse.number),
            text: verse.text,
            redLetterRanges: verse.redLetterRanges,
            suppliedWordRanges: verse.suppliedWordRanges,
            lastVerseNumber: chapter.verses.last?.number ?? verse.number,
            // Only under the book's very last verse.
            subscription: entry.chapterIndex == book.chapters.count - 1 && offset == chapter.verses.count
                ? book.subscription
                : nil
        ))
    }

    /// The verse pages (not the title page) of the chapter that `index` is in.
    func versePages(inChapterContaining index: Int) -> ClosedRange<Int>? {
        guard let entry = entry(containing: index), entry.verseCount > 0 else { return nil }
        return (entry.firstPage + 1)...(entry.firstPage + entry.verseCount)
    }

    /// The next/previous verse, skipping chapter title pages and stopping at the Bible's ends.
    func adjacentVersePage(from index: Int, direction: Int) -> Int? {
        guard direction == 1 || direction == -1,
              let verses = versePages(inChapterContaining: index) else { return nil }
        let candidate = index + direction
        if verses.contains(candidate) { return candidate }
        guard let title = chapterTitlePage(from: index, offset: direction),
              let nextVerses = versePages(inChapterContaining: title) else { return nil }
        return direction > 0 ? nextVerses.lowerBound : nextVerses.upperBound
    }

    /// The title page of the chapter `offset` chapters from the one `index` is in, crossing
    /// into the next or previous book; nil past either end of the Bible.
    func chapterTitlePage(from index: Int, offset: Int) -> Int? {
        guard let position = chapterPosition(containing: index) else { return nil }
        let target = position + offset
        guard chapters.indices.contains(target) else { return nil }
        return chapters[target].firstPage
    }

    private func entry(containing index: Int) -> ChapterEntry? {
        chapterPosition(containing: index).map { chapters[$0] }
    }

    /// The chapter whose pages include `index`: the last one whose title page is at or before it.
    private func chapterPosition(containing index: Int) -> Int? {
        guard index >= 0, index < pageCount, !chapters.isEmpty else { return nil }
        var low = 0
        var high = chapters.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if chapters[mid].firstPage <= index {
                low = mid
            } else {
                high = mid - 1
            }
        }
        return low
    }

    /// The page showing a verse, or its chapter's title page if the verse does not exist.
    func index(of location: FocusVerseLocation) -> Int? {
        guard let chapterPosition = chapterLookup[Self.key(location.bookName, location.chapterNumber)] else {
            return nil
        }
        let entry = chapters[chapterPosition]
        let verses = books[entry.bookIndex].chapters[entry.chapterIndex].verses
        guard let verseOffset = verses.firstIndex(where: { $0.number == location.verseNumber }) else {
            return entry.firstPage
        }
        return entry.firstPage + 1 + verseOffset
    }

    private static func key(_ bookName: String, _ chapterNumber: Int) -> String {
        "\(bookName):\(chapterNumber)"
    }
}

struct FocusVerse {
    let location: FocusVerseLocation
    let text: String
    let redLetterRanges: [Range<Int>]
    let suppliedWordRanges: [Range<Int>]
    /// The chapter's last verse number, for "16 of 36"; 0 when unknown.
    var lastVerseNumber = 0
    /// The KJV's note after a letter, on its last verse only; see `Book.subscription`.
    var subscription: String? = nil

    func attributedText(italicizingSuppliedWords: Bool) -> AttributedString {
        RedLetterText.attributedText(
            text,
            redLetterRanges: redLetterRanges,
            suppliedWordRanges: suppliedWordRanges,
            italicizesSuppliedWords: italicizingSuppliedWords
        )
    }
}

private struct FocusPageView: View {
    let page: FocusPage
    let readerFontSize: Double

    @ViewBuilder
    var body: some View {
        switch page {
        case .chapter(let bookName, let chapterNumber, let verseCount):
            FocusChapterMarkerPage(bookName: bookName, chapterNumber: chapterNumber, verseCount: verseCount)
        case .verse(let verse):
            FocusVersePage(verse: verse, readerFontSize: readerFontSize)
        }
    }
}

/// A short hairline that fills as the reader moves through the chapter.
private struct FocusChapterProgress: View {
    let fraction: Double
    var width: CGFloat = 48
    /// An optional tick, such as where a scrub began.
    var markerFraction: Double?
    /// Turns the tick green and a little taller, for being back on it.
    var isMarkerReached = false

    var body: some View {
        Capsule()
            .fill(.secondary.opacity(0.25))
            .frame(width: width, height: 2)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(.secondary)
                    .frame(width: width * min(max(fraction, 0), 1), height: 2)
            }
            .overlay(alignment: .leading) {
                if let markerFraction {
                    Capsule()
                        .fill(isMarkerReached ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
                        .frame(width: 2, height: isMarkerReached ? 12 : 8)
                        .offset(x: width * min(max(markerFraction, 0), 1) - 1)
                        .animation(.easeOut(duration: 0.15), value: isMarkerReached)
                }
            }
    }
}

/// A chapter's title page: chapter artwork when available, its reference, summary, and length.
private struct FocusChapterMarkerPage: View {
    let bookName: String
    let chapterNumber: Int
    let verseCount: Int

    @ScaledMetric(relativeTo: .largeTitle) private var emblemSize: CGFloat = 52
    /// The first sentence of the chapter's summary, once loaded.
    @State private var summary: String?

    private var chapterTheme: BookChapterTheme? {
        switch bookName {
        case "Genesis": GenesisChapterThemes.theme(for: chapterNumber)
        case "Exodus": ExodusChapterThemes.theme(for: chapterNumber)
        case "Leviticus": LeviticusChapterThemes.theme(for: chapterNumber)
        case "Numbers": NumbersChapterThemes.theme(for: chapterNumber)
        case "Deuteronomy": DeuteronomyChapterThemes.theme(for: chapterNumber)
        case "Joshua": JoshuaChapterThemes.theme(for: chapterNumber)
        case "Judges": JudgesChapterThemes.theme(for: chapterNumber)
        case "Ruth": RuthChapterThemes.theme(for: chapterNumber)
        case "1 Samuel": FirstSamuelChapterThemes.theme(for: chapterNumber)
        case "2 Samuel": SecondSamuelChapterThemes.theme(for: chapterNumber)
        case "1 Kings": FirstKingsChapterThemes.theme(for: chapterNumber)
        case "2 Kings": SecondKingsChapterThemes.theme(for: chapterNumber)
        case "1 Chronicles": FirstChroniclesChapterThemes.theme(for: chapterNumber)
        case "2 Chronicles": SecondChroniclesChapterThemes.theme(for: chapterNumber)
        case "Ezra": EzraChapterThemes.theme(for: chapterNumber)
        case "Nehemiah": NehemiahChapterThemes.theme(for: chapterNumber)
        case "Esther": EstherChapterThemes.theme(for: chapterNumber)
        case "Job": JobChapterThemes.theme(for: chapterNumber)
        case "Psalms": PsalmsChapterThemes.theme(for: chapterNumber)
        case "Proverbs": ProverbsChapterThemes.theme(for: chapterNumber)
        case "Ecclesiastes": EcclesiastesChapterThemes.theme(for: chapterNumber)
        case "Song of Solomon": SongOfSolomonChapterThemes.theme(for: chapterNumber)
        case "Isaiah": IsaiahChapterThemes.theme(for: chapterNumber)
        case "Jeremiah": JeremiahChapterThemes.theme(for: chapterNumber)
        case "Lamentations": LamentationsChapterThemes.theme(for: chapterNumber)
        case "Ezekiel": EzekielChapterThemes.theme(for: chapterNumber)
        case "Daniel": DanielChapterThemes.theme(for: chapterNumber)
        case "Hosea": HoseaChapterThemes.theme(for: chapterNumber)
        case "Joel": JoelChapterThemes.theme(for: chapterNumber)
        case "Amos": AmosChapterThemes.theme(for: chapterNumber)
        case "Obadiah": ObadiahChapterThemes.theme(for: chapterNumber)
        case "Jonah": JonahChapterThemes.theme(for: chapterNumber)
        case "Micah": MicahChapterThemes.theme(for: chapterNumber)
        case "Nahum": NahumChapterThemes.theme(for: chapterNumber)
        case "Habakkuk": HabakkukChapterThemes.theme(for: chapterNumber)
        case "Zephaniah": ZephaniahChapterThemes.theme(for: chapterNumber)
        case "Haggai": HaggaiChapterThemes.theme(for: chapterNumber)
        case "Zechariah": ZechariahChapterThemes.theme(for: chapterNumber)
        case "Malachi": MalachiChapterThemes.theme(for: chapterNumber)
        case "Matthew": MatthewChapterThemes.theme(for: chapterNumber)
        case "Mark": MarkChapterThemes.theme(for: chapterNumber)
        case "Luke": LukeChapterThemes.theme(for: chapterNumber)
        case "John": JohnChapterThemes.theme(for: chapterNumber)
        case "Acts": ActsChapterThemes.theme(for: chapterNumber)
        case "Romans": RomansChapterThemes.theme(for: chapterNumber)
        case "1 Corinthians": FirstCorinthiansChapterThemes.theme(for: chapterNumber)
        case "2 Corinthians": SecondCorinthiansChapterThemes.theme(for: chapterNumber)
        case "Galatians": GalatiansChapterThemes.theme(for: chapterNumber)
        case "Ephesians": EphesiansChapterThemes.theme(for: chapterNumber)
        case "Philippians": PhilippiansChapterThemes.theme(for: chapterNumber)
        case "Colossians": ColossiansChapterThemes.theme(for: chapterNumber)
        case "1 Thessalonians": FirstThessaloniansChapterThemes.theme(for: chapterNumber)
        case "2 Thessalonians": SecondThessaloniansChapterThemes.theme(for: chapterNumber)
        case "1 Timothy": FirstTimothyChapterThemes.theme(for: chapterNumber)
        case "2 Timothy": SecondTimothyChapterThemes.theme(for: chapterNumber)
        case "Titus": TitusChapterThemes.theme(for: chapterNumber)
        case "Philemon": PhilemonChapterThemes.theme(for: chapterNumber)
        case "Hebrews": HebrewsChapterThemes.theme(for: chapterNumber)
        case "James": JamesChapterThemes.theme(for: chapterNumber)
        case "1 Peter": FirstPeterChapterThemes.theme(for: chapterNumber)
        case "2 Peter": SecondPeterChapterThemes.theme(for: chapterNumber)
        case "1 John": FirstJohnChapterThemes.theme(for: chapterNumber)
        case "2 John": SecondJohnChapterThemes.theme(for: chapterNumber)
        case "3 John": ThirdJohnChapterThemes.theme(for: chapterNumber)
        case "Jude": JudeChapterThemes.theme(for: chapterNumber)
        case "Revelation": RevelationChapterThemes.theme(for: chapterNumber)
        default: nil
        }
    }

    private var theme: BookChapterTheme? { BookChapterTheme.themes[bookName] }

    var body: some View {
        VStack(spacing: 18) {
            if let chapterTheme {
                BookChapterEmblem(theme: chapterTheme, size: min(emblemSize * 18 / 13, 112))
            } else if let theme {
                Image(systemName: theme.primarySymbol)
                    .font(.system(size: emblemSize))
                    .foregroundStyle(
                        LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                    .accessibilityHidden(true)
            }

            Text("\(bookName) \(chapterNumber)")
                .font(.largeTitle.weight(.semibold))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            if let summary {
                Text(summary)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .frame(maxWidth: 480)
            }

            Text(verseCount == 1 ? "1 verse" : "\(verseCount) verses")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .accessibilityElement(children: .combine)
        .task(id: "\(bookName):\(chapterNumber)") {
            let full = await ChapterInsightsRepository.shared.summary(
                forBookNamed: bookName,
                chapterNumber: chapterNumber
            )
            // Not animated: the page is usually built before it scrolls into view, and fading
            // the summary in would slide the title and verse count around it.
            summary = full.flatMap(Self.firstSentence)
        }
    }

    /// Summaries run a paragraph; the title page shows how the chapter opens.
    /// Remove parenthetical Scripture citations only for this display, preserving
    /// explanatory parentheses and the original summaries used elsewhere.
    private static func firstSentence(of text: String) -> String? {
        let displayText = text.replacingOccurrences(
            of: #"\s*\((?:[1-3]\s+)?[A-Za-z]+(?:\s+[A-Za-z]+)*\s+\d+[\d\s:;,–—-]*\)"#,
            with: "",
            options: .regularExpression
        )
        var first: String?
        displayText.enumerateSubstrings(in: displayText.startIndex..., options: .bySentences) { sentence, _, _, stop in
            first = sentence?.trimmingCharacters(in: .whitespacesAndNewlines)
            stop = true
        }
        return first.flatMap { $0.isEmpty ? nil : $0 }
    }
}

#Preview("Long Verse") {
    // Esther 8:9, the Bible's longest verse; large text continues with the arrow buttons.
    FocusVersePage(
        verse: FocusVerse(
            location: FocusVerseLocation(bookName: "Esther", chapterNumber: 8, verseNumber: 9),
            text: "Then were the king’s scribes called at that time in the third month, that is, the month Sivan, on the three and twentieth day thereof; and it was written according to all that Mordecai commanded unto the Jews, and to the lieutenants, and the deputies and rulers of the provinces which are from India unto Ethiopia, an hundred twenty and seven provinces, unto every province according to the writing thereof, and unto every people after their language, and to the Jews according to their writing, and according to their language.",
            redLetterRanges: [],
            suppliedWordRanges: [],
            lastVerseNumber: 17
        ),
        readerFontSize: 17
    )
    .modelContainer(for: [Favorite.self, VerseNote.self], inMemory: true)
}

#Preview("Controls") {
    let verse = FocusVerse(
        location: FocusVerseLocation(bookName: "John", chapterNumber: 3, verseNumber: 16),
        text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.",
        redLetterRanges: [],
        suppliedWordRanges: [],
        lastVerseNumber: 36
    )
    ZStack(alignment: .bottom) {
        FocusVersePage(verse: verse, readerFontSize: 17)
        VStack(alignment: .trailing, spacing: 8) {
            FocusTopBar(location: verse.location, isOnVerse: true, fontSize: .constant(17), onChooseLocation: {}, exitsBack: true, onExit: {}, onShowFullChapter: {})
            FocusReturnChip(reference: "Romans 8:28") {}
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        FocusActionBar(verse: verse, onShowChapterInsights: {})
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
    }
    .modelContainer(for: [Favorite.self, VerseNote.self, UserNote.self, Bookmark.self], inMemory: true)
}

#Preview("Highlighted Favorite") {
    let container = try! ModelContainer(
        for: Favorite.self, VerseNote.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let text = "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life."
    container.mainContext.insert(VerseNote(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: text, highlightColor: "yellow"))
    container.mainContext.insert(Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: text))
    return FocusVersePage(
        verse: FocusVerse(
            location: FocusVerseLocation(bookName: "John", chapterNumber: 3, verseNumber: 16),
            text: text,
            redLetterRanges: [],
            suppliedWordRanges: [],
            lastVerseNumber: 36
        ),
        readerFontSize: 17
    )
    .modelContainer(container)
}

#Preview("Title Page") {
    FocusChapterMarkerPage(bookName: "John", chapterNumber: 3, verseCount: 36)
}

#Preview("Genesis Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Genesis", chapterNumber: 8, verseCount: 22)
}

#Preview("Exodus Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Exodus", chapterNumber: 3, verseCount: 22)
}

#Preview("Leviticus Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Leviticus", chapterNumber: 23, verseCount: 44)
}

#Preview("Numbers Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Numbers", chapterNumber: 17, verseCount: 13)
}

#Preview("Deuteronomy Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Deuteronomy", chapterNumber: 6, verseCount: 25)
}
#Preview("Joshua Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Joshua", chapterNumber: 6, verseCount: 27)
}

#Preview("Judges Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Judges", chapterNumber: 7, verseCount: 25)
}

#Preview("Ruth Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "Ruth", chapterNumber: 2, verseCount: 23)
}

#Preview("1 Samuel Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "1 Samuel", chapterNumber: 3, verseCount: 21)
}

#Preview("2 Samuel Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "2 Samuel", chapterNumber: 7, verseCount: 29)
}

#Preview("1 Kings Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "1 Kings", chapterNumber: 18, verseCount: 46)
}

#Preview("2 Kings Chapter Emblem") {
    FocusChapterMarkerPage(bookName: "2 Kings", chapterNumber: 2, verseCount: 25)
}
