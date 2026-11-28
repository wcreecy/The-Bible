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
    /// Each topic's verse turn when the session began, so a verse doesn't change while
    /// it's on screen as the topic is counted.
    @State private var rotations: [String: Int] = [:]
    @State private var currentPage: String?
    @State private var prayedIDs: Set<String> = []
    @State private var answeredIDs: Set<String> = []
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
    /// Lets the screen sleep again after a long stretch without scrolling.
    @State private var screenSleepTask: Task<Void, Never>?
    /// The page to return to when reopening a session, scrolled to once pages have a size.
    @State private var pendingScrollPage: String?

    /// How long a topic's page stays on screen before it counts as prayed for.
    private static let prayedDwell: Duration = .seconds(4)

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
            PrayerSessionBackground()
                .ignoresSafeArea()

            switch phase {
            case .praying:
                pagesView
            case .summary:
                summaryView
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if phase == .praying {
                topBar
            }
        }
        .overlay(alignment: .bottom) {
            if showsTimeUp {
                timeUpBanner
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .statusBarHidden(phase == .praying)
        .task {
            books = await BibleRepository.shared.loadAllBooks()
        }
        .onAppear(perform: begin)
        .onDisappear(perform: end)
        .task(id: currentPage) {
            noteActivity()
            await countCurrentTopicAfterDwell()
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
        .sheet(item: $sheet, onDismiss: addNewTopics) { sheet in
            sheetContent(sheet)
        }
        .confirmationDialog("End your prayer time?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End Prayer Time") { finish() }
            Button("Close and Keep Timer Running") { closeKeepingTimer() }
        } message: {
            Text("The timer is still running.")
        }
    }

    // MARK: Pages

    private var pagesView: some View {
        ScrollView(.vertical) {
            // Not lazy: snapping needs every page's height, and a session has few pages.
            VStack(spacing: 0) {
                ForEach(pages) { page in
                    pageContent(page)
                        .padding(.horizontal, 28)
                        .padding(.top, 96)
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
        let reference = catalog.reference(for: topic, rotation: rotations[topic.identifier])
        let listName = topic.list?.name ?? "Prayer"

        return VStack(alignment: .leading, spacing: 24) {
            eyebrow("\(listName) · \(index + 1) of \(topics.count)")

            VStack(alignment: .leading, spacing: 12) {
                Text(topic.title)
                    .font(.largeTitle.bold())
                    .fixedSize(horizontal: false, vertical: true)
                if !topic.notes.isEmpty {
                    Text(topic.notes)
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.75))
                    }
            }

            if let reference {
                verseBlock(reference)
            }

            if let prompt = catalog.prompt(for: category) {
                Text(prompt)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.8))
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
        if isAnswered || isPrayed || topic.isPinned {
            HStack(spacing: 8) {
                if topic.isPinned {
                    badge("Every Session", systemImage: "pin.fill")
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
            if let topic = currentTopic {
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
        let prayed = topics.filter { prayedIDs.contains($0.identifier) }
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

                if !prayed.isEmpty {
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
            NavigationStack { PrayerReminderSettingsView() }
                .presentationDetents([.medium])
        case .passage(let reference):
            ScripturePassageSheet(reference: reference)
        }
    }

    // MARK: Session

    private func begin() {
        guard topics.isEmpty else { return }
        topics = plan.topics
        if let resume = plan.resume {
            rotations = resume.rotations
            prayedIDs = resume.prayedIDs
            answeredIDs = resume.answeredIDs
            startedAt = resume.startedAt
            startedWithTimer = resume.startedWithTimer
            pendingScrollPage = resume.currentPage
        } else {
            rotations = Dictionary(uniqueKeysWithValues: plan.topics.map { ($0.identifier, $0.prayedCount) })
            startedAt = Date()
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
        var kept = PrayerSessionPlan(topics: topics)
        kept.resume = PrayerSessionPlan.Resume(
            currentPage: currentPage,
            prayedIDs: prayedIDs,
            answeredIDs: answeredIDs,
            rotations: rotations,
            startedAt: startedAt,
            startedWithTimer: startedWithTimer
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

    /// Keeps the screen on while the person prays without touching it, until the clock's idle
    /// limit passes without a page change.
    private func noteActivity() {
        clock.noteActivity()
        UIApplication.shared.isIdleTimerDisabled = true
        screenSleepTask?.cancel()
        screenSleepTask = Task {
            try? await Task.sleep(for: .seconds(PrayerSessionClock.idleLimit))
            guard !Task.isCancelled else { return }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    /// A topic counts as prayed for once its page has stayed on screen a few seconds.
    private func countCurrentTopicAfterDwell() async {
        guard let topic = currentTopic, !prayedIDs.contains(topic.identifier) else { return }
        try? await Task.sleep(for: Self.prayedDwell)
        guard !Task.isCancelled, currentPage == topic.identifier else { return }
        topic.markPrayed()
        modelContext.saveLoggingErrors()
        withAnimation(.easeIn) { _ = prayedIDs.insert(topic.identifier) }
    }

    private func markAnswered(_ topic: PrayerTopic) {
        Haptics.success()
        if !prayedIDs.contains(topic.identifier) {
            topic.markPrayed()
            prayedIDs.insert(topic.identifier)
        }
        topic.markAnswered()
        modelContext.saveLoggingErrors()
        withAnimation { _ = answeredIDs.insert(topic.identifier) }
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

    /// Topics added from the menu join the session just before the closing.
    private func addNewTopics() {
        let known = Set(topics.map(\.identifier))
        let startedAt = startedAt
        let descriptor = FetchDescriptor<PrayerTopic>(
            predicate: #Predicate { $0.answeredAt == nil },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let added = ((try? modelContext.fetch(descriptor)) ?? []).filter {
            !known.contains($0.identifier) && ($0.createdAt ?? .distantPast) >= startedAt
        }
        guard !added.isEmpty else { return }
        for topic in added {
            rotations[topic.identifier] = topic.prayedCount
        }
        topics += added
    }

    /// Ends praying: stops this session's timer, then shows the summary if anything was prayed for.
    private func finish() {
        // Ended here, so there's nothing for the timer card to return to.
        PrayerSessionPresenter.shared.discardResumable()
        if showsTimer {
            timer.stop(allowsUndo: false)
        }
        if prayedIDs.isEmpty {
            dismiss()
        } else {
            // Praying is over; the summary isn't counted.
            clock.pause()
            withAnimation(.easeInOut) { phase = .summary }
        }
    }

    private func closeSummary() {
        for topic in topics where answeredIDs.contains(topic.identifier) && !topic.isAnswered {
            topic.markAnswered()
        }
        modelContext.saveLoggingErrors()
        dismiss()
    }
}

// MARK: - Background

/// A night sky over dark mountains, drawn rather than bundled as an image.
struct PrayerSessionBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.02, blue: 0.07),
                    Color(red: 0.04, green: 0.07, blue: 0.16),
                    Color(red: 0.10, green: 0.14, blue: 0.26)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas { context, size in
                var generator = SeededRandom(seed: 46_10)
                for _ in 0..<140 {
                    let x = Double.random(in: 0...size.width, using: &generator)
                    // Most stars sit in the upper sky.
                    let y = pow(Double.random(in: 0...1, using: &generator), 1.6) * size.height * 0.8
                    let radius = Double.random(in: 0.4...1.5, using: &generator)
                    let opacity = Double.random(in: 0.15...0.85, using: &generator)
                    let rect = CGRect(x: x, y: y, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
                }
            }

            RadialGradient(
                colors: [Color(red: 0.45, green: 0.55, blue: 0.8).opacity(0.28), .clear],
                center: .bottom,
                startRadius: 0,
                endRadius: 520
            )

            VStack {
                Spacer()
                ZStack(alignment: .bottom) {
                    MountainRange(peaks: [0.35, 0.7, 0.45, 0.9, 0.55, 0.75, 0.4])
                        .fill(Color(red: 0.12, green: 0.16, blue: 0.27))
                        .frame(height: 220)
                    MountainRange(peaks: [0.55, 0.3, 0.65, 0.4, 0.8, 0.35])
                        .fill(Color(red: 0.05, green: 0.07, blue: 0.13))
                        .frame(height: 150)
                }
            }

            // Keeps white text readable over the lightest parts.
            Color.black.opacity(0.15)
        }
        .accessibilityHidden(true)
    }
}

/// A ridge line through the given peak heights (fractions of the height), filled below.
private struct MountainRange: Shape {
    let peaks: [Double]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        let step = rect.width / Double(max(1, peaks.count - 1))
        for (index, peak) in peaks.enumerated() {
            let point = CGPoint(x: rect.minX + Double(index) * step, y: rect.maxY - rect.height * peak)
            if index == 0 {
                path.addLine(to: point)
            } else {
                // A valley between each pair of peaks.
                let previousX = rect.minX + Double(index - 1) * step
                let valley = CGPoint(x: (previousX + point.x) / 2, y: rect.maxY - rect.height * (min(peak, peaks[index - 1]) * 0.55))
                path.addLine(to: valley)
                path.addLine(to: point)
            }
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Repeatable random numbers, so the stars stay put between launches.
private struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        // SplitMix64.
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

#Preview {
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

    return PrayerSessionView(plan: PrayerSessionPlan(topics: [surgery, spouse]))
        .modelContainer(container)
}
