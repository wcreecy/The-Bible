import SwiftData
import SwiftUI
import UIKit

/// The full-screen prayer session: a welcome, one page per topic, and a closing blessing,
/// scrolled through at the person's own pace.
struct PrayerSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKey.prayerSessionHidesTimer) private var hidesTimer = false

    let plan: PrayerSessionPlan

    private let timer = PrayerTimerController.shared
    private let catalog = PrayerScriptureCatalog.shared

    @State private var topics: [PrayerTopic] = []
    /// Each topic's verse, dealt as the session begins so a verse doesn't change while it's
    /// on screen as the topic is counted, keyed by topic identifier.
    @State private var verses: [String: String] = [:]
    @State private var currentPage: String?
    @State private var prayedIDs: Set<String> = []
    @State private var answeredIDs: Set<String> = []
    /// Pray Once topics archived in this session that the person chose to keep praying for.
    @State private var keptIDs: Set<String> = []
    /// Topic pages the person reached, marked or not.
    @State private var viewedIDs: Set<String> = []
    /// Topics viewed but not marked that the summary will mark prayed on Done; all of them
    /// to start, unchecked one by one.
    @State private var confirmedIDs: Set<String> = []
    @State private var books: [Book] = []
    @State private var phase: Phase = .praying
    @State private var showsTimeUp = false
    @State private var sheet: SessionSheet?
    @State private var isConfirmingEnd = false
    @State private var startedAt = Date()
    /// The screen's height; every page is at least this tall.
    @State private var pageHeight: CGFloat = 0
    /// Each page's measured height by page ID, for snapping. Long pages are taller than the screen.
    @State private var pageHeights: [String: CGFloat] = [:]
    /// Counts prayer time while no timer is running.
    @State private var clock = PrayerSessionClock()
    @State private var startedWithTimer = false
    /// Lets the screen sleep once the session has gone untouched for `screenAwakeLimit`.
    @State private var screenSleepTask: Task<Void, Never>?
    /// Lets the screen sleep again after a long stretch without scrolling.
    /// The page to return to when reopening a session, scrolled to once pages have a size.
    @State private var pendingScrollPage: String?
    /// The scene behind this session, chosen as it begins, and the light it's drawn in.
    @State private var scene: PrayerScene = .dunes
    @State private var timeOfDay: PrayerTimeOfDay = .night

    /// Where the top bar (close, timer, and menu) ends, measured from the top of the screen.
    @State private var topBarBottom: CGFloat = 0

    /// After the Prepare to Pray sheet, the scene is shown alone for a moment before the text
    /// fades in. Sessions started any other way show their text right away.
    @State private var showsContent = PrayerSessionPresenter.shared.handoff == nil || UITestSupport.isActive
    private let sceneOnlyDuration: Duration = .seconds(0.9)
    /// After the Start Praying ripple, the words start fading in this soon after the water
    /// stills, while the overlay above them is still fading away.
    private let stillnessDuration: Duration = .seconds(0)

    @State private var persistenceFailure: PersistenceFailure?

    private enum Phase {
        case praying
        case summary
    }

    private enum Page: Identifiable {
        case welcome
        case topic(PrayerTopic, index: Int)
        case closing

        var id: String {
            switch self {
            case .welcome: "welcome"
            case .topic(let topic, _): topic.identifier
            case .closing: "closing"
            }
        }
    }

    private enum SessionSheet: Identifiable {
        case add
        case edit(PrayerTopic)
        case list
        case answered
        case reminder
        case passage(PassageReference)

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let topic): "edit-\(topic.identifier)"
            case .list: "list"
            case .answered: "answered"
            case .reminder: "reminder"
            case .passage(let reference): "passage-\(reference.id)"
            }
        }
    }

    private var pages: [Page] {
        [.welcome] + topics.enumerated().map { .topic($1, index: $0) } + [.closing]
    }

    private var currentTopic: PrayerTopic? {
        topics.first { $0.identifier == currentPage }
    }

    /// The prayer timer, when it's this session's.
    private var showsTimer: Bool { timer.isRunning && timer.kind == .prayer }

    var body: some View {
        ZStack {
            PrayerSceneBackground(scene: scene, time: timeOfDay)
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
        .overlay(alignment: .top) {
            if phase == .praying {
                topBar
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { maxY in
                        topBarBottom = maxY
                    }
                    .opacity(showsContent ? 1 : 0)
                    .allowsHitTesting(showsContent)
            }
        }
        .overlay(alignment: .bottom) {
            if showsTimeUp {
                timeUpBanner
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .foregroundStyle(.white)
        .prayerPrivacyLock()
        .environment(\.colorScheme, .dark)
        .statusBarHidden(phase == .praying)
        .task {
            books = await BibleRepository.shared.loadAllBooks()
        }
        .onAppear(perform: begin)
        .onAppear {
            PrayerSessionPresenter.shared.sessionDidAppear()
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
            noteActivity()
            if let currentTopic {
                viewedIDs.insert(currentTopic.identifier)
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
            redealEditedTopics()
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

    // MARK: Pages

    private var pagesView: some View {
        ScrollViewReader { proxy in
        ScrollView(.vertical) {
            // Not lazy: snapping needs every page's height, and a session has few pages.
            VStack(spacing: 0) {
                ForEach(pages) { page in
                    VStack(alignment: .leading, spacing: 28) {
                        pageContent(page)
                        pageNavigation(for: page, proxy: proxy)
                    }
                        .padding(.horizontal, 28)
                        // Clear of the top bar, so a page taller than the screen doesn't start
                        // under its buttons.
                        .padding(.top, max(96, topBarBottom + 20))
                        .padding(.bottom, 56)
                        .frame(maxWidth: 640, alignment: .leading)
                        .frame(maxWidth: .infinity)
                        // At least a screen tall; long notes or passages make a page taller.
                        .frame(minHeight: pageHeight, alignment: .center)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            pageHeights[page.id] = height
                        }
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
            // Pages are sized from the screen's height, so wait until it's known.
            .opacity(pageHeight > 0 ? 1 : 0)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(PrayerPageSnapping(pages: PrayerPageSnapper.pages(
            heights: pages.map { pageHeights[$0.id] ?? pageHeight }
        )))
        .scrollPosition(id: $currentPage, anchor: .center)
        .ignoresSafeArea()
        // Content fades out as it passes under the top buttons, so they stay readable over
        // moving text. A page at rest starts below the fade, so nothing is dimmed.
        .mask(alignment: .top) {
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.4),
                        .init(color: .black, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: topBarBottom + 14)
                Rectangle()
            }
            .ignoresSafeArea()
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            pageHeight = height
            // A reopened session goes straight back to the page it was left on.
            if height > 0, let page = pendingScrollPage {
                pendingScrollPage = nil
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { currentPage = page }
            }
        }
        }
    }

    private func pageNavigation(for page: Page, proxy: ScrollViewProxy) -> some View {
        let pageIDs = pages.map(\.id)
        let index = pageIDs.firstIndex(of: page.id) ?? 0
        return HStack {
            if index > 0 {
                Button {
                    withAnimation { proxy.scrollTo(pageIDs[index - 1], anchor: .top) }
                } label: {
                    Label("Previous", systemImage: "chevron.up")
                }
            }
            Spacer()
            if index + 1 < pageIDs.count {
                if case .topic(let topic, _) = page {
                    Button("Skip") {
                        withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                    }
                    .accessibilityIdentifier("prayerSessionSkipButton")
                    Button("Prayed · Next") {
                        markPrayed(topic) {
                            withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                        }
                    }
                    .accessibilityIdentifier("prayerSessionPrayedNextButton")
                } else {
                    Button {
                        withAnimation { proxy.scrollTo(pageIDs[index + 1], anchor: .top) }
                    } label: {
                        Label("Next", systemImage: "chevron.down")
                    }
                }
            }
        }
        .font(.footnote.weight(.medium))
        .buttonStyle(.glass)
        .controlSize(.regular)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func pageContent(_ page: Page) -> some View {
        switch page {
        case .welcome:
            welcomePage
        case .topic(let topic, let index):
            topicPage(topic, index: index)
        case .closing:
            closingPage
        }
    }

    private var welcomePage: some View {
        let opening = catalog.welcome(on: startedAt)
        return VStack(alignment: .leading, spacing: 28) {
            eyebrow("Welcome")
            Text(opening?.line ?? "This is your time to be still.")
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
            if let reference = opening?.reference {
                verseBlock(reference)
            }
            Label(
                topics.count == 1 ? "1 topic · scroll to begin" : "\(topics.count) topics · scroll to begin",
                systemImage: "chevron.down"
            )
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.top, 12)
        }
    }

    private func topicPage(_ topic: PrayerTopic, index: Int) -> some View {
        let category = catalog.effectiveCategory(category: topic.category, title: topic.title, notes: topic.notes)
        let reference = verses[topic.identifier]
        let listName = topic.list?.name ?? "Prayer"

        return VStack(alignment: .leading, spacing: 24) {
            eyebrow("\(listName) · \(index + 1) of \(topics.count)")

            Text(topic.title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)

            // The person's notes are what they came to pray through, so they lead the page and
            // the category's prompt becomes a quiet suggestion. Without notes, the prompt is
            // the only guidance, so it stays large.
            let hasNotes = !PrayerNotePoints.groups(from: topic.notes).isEmpty
            if let prompt = catalog.prompt(for: category) {
                Text(prompt)
                    .font(hasNotes ? .callout : .title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(hasNotes ? 0.65 : 0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if hasNotes {
                PrayerNotePointsView(notes: topic.notes)
            }

            if let reference {
                verseBlock(reference)
            }

            statusBadges(for: topic)
        }
        .accessibilityElement(children: .contain)
    }

    private var closingPage: some View {
        VStack(alignment: .leading, spacing: 28) {
            eyebrow("Closing")
            if let reference = catalog.closingReference(on: startedAt) {
                verseBlock(reference, isLarge: true)
            }
            Button {
                Haptics.success()
                finish()
            } label: {
                Text("Amen")
                    .font(.title3.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.top, 8)
            .accessibilityIdentifier("prayerSessionAmenButton")
        }
    }

    private func eyebrow(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .textCase(.uppercase)
            .tracking(2)
            .foregroundStyle(.white.opacity(0.7))
    }

    @ViewBuilder
    private func verseBlock(_ reference: String, isLarge: Bool = false) -> some View {
        if let passage = PrayerPassageText.passage(for: reference, in: books) {
            VStack(alignment: .leading, spacing: 10) {
                Text("\u{201C}\(passage.text)\u{201D}")
                    .font(isLarge ? .title.weight(.semibold) : .title3.italic())
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if let parsed = PassageReferenceParser.parse(reference) {
                        sheet = .passage(parsed)
                    }
                } label: {
                    Text("\(passage.reference) \(BibleRepository.shared.activeTranslation.abbreviation)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the full passage")
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private func statusBadges(for topic: PrayerTopic) -> some View {
        let isAnswered = answeredIDs.contains(topic.identifier) || topic.isAnswered
        let isPrayed = prayedIDs.contains(topic.identifier)
        // Keep the row's room from the start, so marking a topic prayed doesn't
        // make the page taller. A page that grew past the screen would snap differently when
        // scrolled back to.
        ZStack(alignment: .leading) {
            badge("Prayed", systemImage: "checkmark")
                .hidden()
                .accessibilityHidden(true)
            let reason = inclusionBadge(for: topic, isPrayed: isPrayed)
            if isAnswered || isPrayed || reason != nil {
                HStack(spacing: 8) {
                    if let reason, !isAnswered {
                        badge(reason.title, systemImage: reason.systemImage)
                    }
                    if isAnswered {
                        badge("Answered", systemImage: "checkmark.seal.fill", tint: .green)
                    } else if isPrayed {
                        badge("Prayed", systemImage: "checkmark")
                    }
                }
                .transition(.opacity)
            }
        }
    }

    /// Why the topic is in this session, when it's more than its turn coming up.
    private func inclusionBadge(for topic: PrayerTopic, isPrayed: Bool) -> (title: String, systemImage: String)? {
        if topic.isPinned { return ("Every Time", "pin.fill") }
        if topic.archivesWhenPrayed { return ("Then Archive", "1.circle.fill") }
        // Praying for a Pray Once topic archived it.
        if isPrayed && topic.isArchived { return ("Archived", "archivebox.fill") }
        if topic.isForNextSession { return ("Next Time", "bookmark.fill") }
        let calendar = Calendar.current
        if topic.isPrayerDay(startedAt, calendar: calendar),
           let day = topic.prayerMonthly?.summary(calendar: calendar)
                ?? PrayerWeekdayPicker.summary(of: [calendar.component(.weekday, from: startedAt)], calendar: calendar) {
            return (day, "repeat")
        }
        return nil
    }

    private func badge(_ title: String, systemImage: String, tint: Color = .white) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(0.12), in: Capsule())
    }

    // MARK: Top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                if showsTimer {
                    isConfirmingEnd = true
                } else {
                    finish()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel("End prayer time")

            Spacer()

            if showsTimer {
                timerChip
            }

            sessionMenu
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var timerChip: some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { hidesTimer.toggle() }
        } label: {
            if hidesTimer {
                Image(systemName: "timer")
                    .font(.headline)
            } else {
                Label {
                    Text(timer.isPaused ? "Paused" : TimeFormatters.compactClock(timer.remainingSeconds))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                } icon: {
                    Image(systemName: timer.isPaused ? "pause.fill" : "timer")
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityLabel(hidesTimer ? "Show time remaining" : "Time remaining")
        .accessibilityValue(hidesTimer ? "" : TimeFormatters.compactClock(timer.remainingSeconds))
        .accessibilityHint(hidesTimer ? "" : "Hides the countdown")
    }

    private var sessionMenu: some View {
        Menu {
            if let topic = currentTopic, !plan.isStarter {
                Section(topic.title) {
                    if !(answeredIDs.contains(topic.identifier) || topic.isAnswered) {
                        Button("Mark Answered", systemImage: "checkmark.seal") {
                            markAnswered(topic)
                        }
                    }
                    Button("Edit Topic", systemImage: "pencil") {
                        sheet = .edit(topic)
                    }
                    Button("Skip for Now", systemImage: "forward") {
                        skip(topic)
                    }
                    Button("Skip Today", systemImage: "moon.zzz") {
                        skip(topic, untilTomorrow: true)
                    }
                    Button("Archive", systemImage: "archivebox") {
                        archive(topic)
                    }
                }
            }
            Section {
                Button("Add Prayer", systemImage: "plus.circle") { sheet = .add }
                Button("Prayer List", systemImage: "list.bullet") { sheet = .list }
                Button("Answered", systemImage: "checkmark.circle") { sheet = .answered }
                Button("Prayer Reminder", systemImage: "bell") { sheet = .reminder }
            }
            if showsTimer {
                Section {
                    Button(timer.isPaused ? "Resume Timer" : "Pause Timer",
                           systemImage: timer.isPaused ? "play" : "pause") {
                        timer.togglePause()
                    }
                    Button(hidesTimer ? "Show Time Remaining" : "Hide Time Remaining",
                           systemImage: hidesTimer ? "eye" : "eye.slash") {
                        hidesTimer.toggle()
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(height: 22)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("Prayer options")
    }

    private var timeUpBanner: some View {
        Label("Your time is up. Take as long as you need.", systemImage: "hourglass")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect()
            .padding(.bottom, 24)
            .padding(.horizontal)
            .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Summary

    private var summaryView: some View {
        let unmarked = plan.isStarter ? [] : PrayerSessionWrapUp.unmarked(topics, viewed: viewedIDs, prayed: prayedIDs)
        let prayedOrConfirmed = prayedIDs.union(confirmedIDs)
        let prayed = topics.filter { prayedOrConfirmed.contains($0.identifier) }
        // Only topics already marked: a confirmed Pray Once topic is archived on Done.
        let archived = topics.filter { topic in
            prayedIDs.contains(topic.identifier)
                && (topic.isArchived || keptIDs.contains(topic.identifier))
                && !answeredIDs.contains(topic.identifier)
        }
        let minutes = Int(Date().timeIntervalSince(startedAt) / 60)

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "hands.sparkles.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white.opacity(0.85))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text(prayed.isEmpty
                         ? "Thank you for praying"
                         : (prayed.count == 1 ? "You prayed for 1 topic" : "You prayed for \(prayed.count) topics"))
                        .font(.largeTitle.bold())
                    if minutes > 0 {
                        Text(minutes == 1 ? "1 minute in prayer" : "\(minutes) minutes in prayer")
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }

                if !unmarked.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Did you pray for these?")
                            .font(.headline)
                        Text(unmarked.contains(where: \.archivesWhenPrayed)
                             ? "Checked topics count as prayed for, so the next ones on your list come up next time. Topics set to archive after praying are archived when you check them."
                             : "Checked topics count as prayed for, so the next ones on your list come up next time.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(unmarked) { topic in
                            confirmPrayedRow(topic)
                            if topic.identifier != unmarked.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityIdentifier("prayerSessionConfirmList")
                }

                if !prayed.isEmpty && !plan.isStarter {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Were any of these answered?")
                            .font(.headline)
                        Text("Answered prayers move to your Answered list.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(prayed) { topic in
                            answeredToggleRow(topic)
                            if topic.identifier != prayed.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                if !archived.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(archived.count == 1 ? "1 topic archived" : "\(archived.count) topics archived")
                            .font(.headline)
                        Text("You chose to pray for these once. Keep any you'd like to pray for again.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(archived) { topic in
                            keepPrayingRow(topic)
                            if topic.identifier != archived.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                Button {
                    closeSummary()
                } label: {
                    Text("Done")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .accessibilityIdentifier("prayerSessionDoneButton")
            }
            .padding(28)
            .padding(.top, 40)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// A viewed topic that wasn't marked, checked to count it as prayed for on Done.
    private func confirmPrayedRow(_ topic: PrayerTopic) -> some View {
        let isOn = confirmedIDs.contains(topic.identifier)
        return Button {
            Haptics.selection()
            if isOn {
                confirmedIDs.remove(topic.identifier)
                // Not prayed for after all, so it can't be answered here either.
                answeredIDs.remove(topic.identifier)
            } else {
                confirmedIDs.insert(topic.identifier)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? .white : .white.opacity(0.5))
                Text(topic.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.title)
        .accessibilityValue(isOn ? "Prayed for" : "Not prayed for")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Brings an archived Pray Once topic back to the list, or archives it again.
    private func keepPrayingRow(_ topic: PrayerTopic) -> some View {
        let isKept = keptIDs.contains(topic.identifier)
        return HStack(spacing: 12) {
            Image(systemName: isKept ? "arrow.trianglehead.2.clockwise" : "archivebox")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.5))
                .accessibilityHidden(true)
            Text(topic.title)
                .font(.body)
                .multilineTextAlignment(.leading)
            Spacer()
            Button(isKept ? "Kept" : "Keep Praying") {
                Haptics.selection()
                if isKept {
                    topic.archive()
                    keptIDs.remove(topic.identifier)
                } else {
                    topic.unarchive()
                    keptIDs.insert(topic.identifier)
                }
                modelContext.saveLoggingErrors()
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(.white)
            .accessibilityValue(isKept ? "Back on your list" : "Archived")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func answeredToggleRow(_ topic: PrayerTopic) -> some View {
        let isOn = answeredIDs.contains(topic.identifier) || topic.isAnswered
        return Button {
            Haptics.selection()
            if answeredIDs.contains(topic.identifier) {
                answeredIDs.remove(topic.identifier)
            } else if !topic.isAnswered {
                answeredIDs.insert(topic.identifier)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? .green : .white.opacity(0.5))
                Text(topic.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.title)
        .accessibilityValue(isOn ? "Answered" : "Not answered")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: SessionSheet) -> some View {
        switch sheet {
        case .add:
            NavigationStack { PrayerTopicEditorView() }
        case .edit(let topic):
            NavigationStack { PrayerTopicEditorView(topic: topic) }
        case .list:
            NavigationStack {
                PrayerListView(showsStartButton: false)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { self.sheet = nil }
                        }
                    }
            }
        case .answered:
            NavigationStack {
                AnsweredPrayersView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { self.sheet = nil }
                        }
                    }
            }
        case .reminder:
            PrayerRemindersSheet()
        case .passage(let reference):
            ScripturePassageSheet(reference: reference)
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
        guard topics.isEmpty else { return }
        topics = plan.topics
        if let resume = plan.resume {
            verses = resume.verses
            prayedIDs = resume.prayedIDs
            answeredIDs = resume.answeredIDs
            keptIDs = resume.keptIDs
            viewedIDs = resume.viewedIDs
            startedAt = resume.startedAt
            startedWithTimer = resume.startedWithTimer
            pendingScrollPage = resume.currentPage
            scene = resume.scene
            timeOfDay = resume.timeOfDay
        } else {
            scene = PrayerScene.forDay(of: Date())
            timeOfDay = PrayerTimeOfDay.at(Date())
            startedAt = Date()
            verses = catalog.dealVerses(for: plan.topics, on: startedAt, taken: openingAndClosingVerses)
            startedWithTimer = showsTimer
        }
        if !showsTimer {
            clock.resume()
        }
        timer.setGuidedSessionOpen(true)
        noteActivity()
    }

    /// Closes the screen but keeps the session, so the timer card can bring it back.
    private func closeKeepingTimer() {
        var kept = PrayerSessionPlan(topics: topics, isStarter: plan.isStarter)
        kept.resume = PrayerSessionPlan.Resume(
            currentPage: currentPage,
            prayedIDs: prayedIDs,
            answeredIDs: answeredIDs,
            keptIDs: keptIDs,
            viewedIDs: viewedIDs,
            verses: verses,
            startedAt: startedAt,
            startedWithTimer: startedWithTimer,
            scene: scene,
            timeOfDay: timeOfDay
        )
        PrayerSessionPresenter.shared.keepForReturn(kept)
        dismiss()
    }

    private func end() {
        // A session without a timer becomes the "last session"; a timer records its own.
        clock.finish(recordsSession: !startedWithTimer)
        timer.setGuidedSessionOpen(false)
        screenSleepTask?.cancel()
        UIApplication.shared.isIdleTimerDisabled = false
        modelContext.saveLoggingErrors()
    }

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

    /// Only an explicit completion changes history, rotation, or one-time archival.
    private func markPrayed(_ topic: PrayerTopic, onSuccess: @escaping () -> Void) {
        guard !prayedIDs.contains(topic.identifier) else {
            onSuccess()
            return
        }
        if plan.isStarter {
            prayedIDs.insert(topic.identifier)
            onSuccess()
            return
        }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                topic.markPrayed()
                try modelContext.save()
            },
            onSuccess: {
                prayedIDs.insert(topic.identifier)
                Haptics.selection()
                onSuccess()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Saves like "Prayed · Next": the badges change only once the save succeeds, and a failed
    /// save says so.
    private func markAnswered(_ topic: PrayerTopic) {
        let wasPrayed = prayedIDs.contains(topic.identifier)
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
                    _ = prayedIDs.insert(topic.identifier)
                    _ = answeredIDs.insert(topic.identifier)
                }
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    /// Takes the topic out of this session. "Skip Today" also keeps it out of sessions until
    /// tomorrow; "Skip for Now" lets it come back in the next one.
    private func skip(_ topic: PrayerTopic, untilTomorrow: Bool = false) {
        Haptics.selection()
        if untilTomorrow {
            topic.skipToday()
            modelContext.saveLoggingErrors()
        }
        withAnimation(.snappy) {
            topics.removeAll { $0.identifier == topic.identifier }
        }
    }

    /// Stops praying for the topic, keeping its history, and takes it out of this session.
    private func archive(_ topic: PrayerTopic) {
        Haptics.selection()
        topic.archive()
        modelContext.saveLoggingErrors()
        withAnimation(.snappy) {
            topics.removeAll { $0.identifier == topic.identifier }
        }
    }

    /// Deals again for topics edited during the session whose verse no longer fits, such as
    /// one given a verse of its own or moved to another category.
    private func redealEditedTopics() {
        let changed = topics.filter { topic in
            guard let verse = verses[topic.identifier] else { return true }
            if !topic.verseReferences.isEmpty {
                return !topic.verseReferences.contains(verse)
            }
            let category = catalog.effectiveCategory(category: topic.category, title: topic.title, notes: topic.notes)
            return !(catalog.entry(for: category)?.verses.contains(verse) ?? false)
        }
        guard !changed.isEmpty else { return }
        let changedIDs = Set(changed.map(\.identifier))
        let kept = verses.filter { !changedIDs.contains($0.key) }.values
        let taken = openingAndClosingVerses.union(kept)
        verses.merge(catalog.dealVerses(for: changed, on: startedAt, taken: taken)) { _, redealt in redealt }
    }

    /// The welcome and closing verses, which topic pages don't repeat.
    private var openingAndClosingVerses: Set<String> {
        let welcome = catalog.welcome(on: startedAt)?.reference
        let closing = catalog.closingReference(on: startedAt)
        return Set([welcome, closing].compactMap { $0 })
    }

    /// Topics added from the menu join the session just before the closing.
    private func addNewTopics() {
        guard !plan.isStarter else { return }
        let known = Set(topics.map(\.identifier))
        let startedAt = startedAt
        let descriptor = FetchDescriptor<PrayerTopic>(
            predicate: #Predicate { $0.answeredAt == nil && $0.archivedAt == nil },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let added = ((try? modelContext.fetch(descriptor)) ?? []).filter {
            !known.contains($0.identifier) && ($0.createdAt ?? .distantPast) >= startedAt
        }
        guard !added.isEmpty else { return }
        let taken = openingAndClosingVerses.union(verses.values)
        verses.merge(catalog.dealVerses(for: added, on: startedAt, taken: taken)) { current, _ in current }
        topics += added
    }

    /// Ends praying: stops this session's timer, then shows the summary if anything was prayed for.
    private func finish() {
        // Ended here, so there's nothing for the timer card to return to.
        PrayerSessionPresenter.shared.discardResumable()
        if showsTimer {
            timer.stop(allowsUndo: false)
        }
        guard PrayerSessionWrapUp.showsSummary(prayed: prayedIDs, viewed: viewedIDs) else {
            // Closed before reaching a topic: nothing to wrap up.
            dismiss()
            return
        }
        // Everything viewed starts checked, so confirming the session is one tap.
        if !plan.isStarter {
            confirmedIDs = Set(PrayerSessionWrapUp.unmarked(topics, viewed: viewedIDs, prayed: prayedIDs).map(\.identifier))
        }
        // Praying is over; the summary isn't counted.
        clock.pause()
        withAnimation(.easeInOut) { phase = .summary }
    }

    private func closeSummary() {
        guard !plan.isStarter else {
            dismiss()
            return
        }
        let confirmed = topics.filter { confirmedIDs.contains($0.identifier) && !prayedIDs.contains($0.identifier) }
        let answered = topics.filter { answeredIDs.contains($0.identifier) && !$0.isAnswered }
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                confirmed.forEach { $0.markPrayed() }
                answered.forEach { $0.markAnswered() }
                try modelContext.save()
            },
            onSuccess: {
                prayedIDs.formUnion(confirmed.map(\.identifier))
                confirmedIDs.removeAll()
                dismiss()
            },
            onFailure: { persistenceFailure = $0 }
        )
    }
}

/// How a session ends. Rotation moves on only for topics counted as prayed for, so the
/// summary asks about any page the person reached without marking it.
enum PrayerSessionWrapUp {
    /// Topics whose page was reached but that weren't marked, in session order.
    static func unmarked(_ topics: [PrayerTopic], viewed: Set<String>, prayed: Set<String>) -> [PrayerTopic] {
        topics.filter { viewed.contains($0.identifier) && !prayed.contains($0.identifier) }
    }

    /// Whether ending shows the summary: anything was marked, or any topic page was reached.
    /// Closing from the welcome page just closes.
    static func showsSummary(prayed: Set<String>, viewed: Set<String>) -> Bool {
        !prayed.isEmpty || !viewed.isEmpty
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
