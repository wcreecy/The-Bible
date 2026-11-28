import SwiftData
import SwiftUI
import UIKit

/// The full-screen prayer session: a welcome, one page per request, and a closing blessing,
/// scrolled through at the person's own pace.
struct PrayerSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(AppStorageKey.prayerSessionHidesTimer) private var hidesTimer = false

    let plan: PrayerSessionPlan

    private let timer = PrayerTimerController.shared
    private let catalog = PrayerScriptureCatalog.shared

    @State private var requests: [PrayerRequest] = []
    /// Each request's verse turn when the session began, so a verse doesn't change while
    /// it's on screen as the request is counted.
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
    @State private var pageHeight: CGFloat = 0

    /// How long a request's page stays on screen before it counts as prayed for.
    private static let prayedDwell: Duration = .seconds(4)

    private enum Phase {
        case praying
        case summary
    }

    private enum Page: Identifiable {
        case welcome
        case request(PrayerRequest, index: Int)
        case closing

        var id: String {
            switch self {
            case .welcome: "welcome"
            case .request(let request, _): request.identifier
            case .closing: "closing"
            }
        }
    }

    private enum SessionSheet: Identifiable {
        case add
        case edit(PrayerRequest)
        case list
        case answered
        case reminder
        case passage(PassageReference)

        var id: String {
            switch self {
            case .add: "add"
            case .edit(let request): "edit-\(request.identifier)"
            case .list: "list"
            case .answered: "answered"
            case .reminder: "reminder"
            case .passage(let reference): "passage-\(reference.id)"
            }
        }
    }

    private var pages: [Page] {
        [.welcome] + requests.enumerated().map { .request($1, index: $0) } + [.closing]
    }

    private var currentRequest: PrayerRequest? {
        requests.first { $0.identifier == currentPage }
    }

    /// Paging keeps one page in view. At accessibility text sizes a page can be taller than
    /// the screen, so scrolling is free instead.
    private var snapsToPages: Bool { !dynamicTypeSize.isAccessibilitySize }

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
            await countCurrentRequestAfterDwell()
        }
        .onChange(of: timer.guidedFinishCount) {
            withAnimation(.snappy) { showsTimeUp = true }
            Task {
                try? await Task.sleep(for: .seconds(8))
                withAnimation(.easeOut) { showsTimeUp = false }
            }
        }
        .sheet(item: $sheet, onDismiss: addNewRequests) { sheet in
            sheetContent(sheet)
        }
        .confirmationDialog("End your prayer time?", isPresented: $isConfirmingEnd, titleVisibility: .visible) {
            Button("End Prayer Time") { finish() }
            Button("Close and Keep Timer Running") { dismiss() }
        } message: {
            Text("The timer is still running.")
        }
    }

    // MARK: Pages

    private var pagesView: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(pages) { page in
                    pageContent(page)
                        .padding(.horizontal, 28)
                        .padding(.top, 96)
                        .padding(.bottom, 56)
                        .frame(maxWidth: 640, alignment: .leading)
                        .frame(maxWidth: .infinity, minHeight: pageHeight, alignment: .center)
                        .id(page.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(PrayerPageSnapping(isEnabled: snapsToPages))
        .scrollPosition(id: $currentPage, anchor: .center)
        .ignoresSafeArea()
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
    }

    @ViewBuilder
    private func pageContent(_ page: Page) -> some View {
        switch page {
        case .welcome:
            welcomePage
        case .request(let request, let index):
            requestPage(request, index: index)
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
                requests.count == 1 ? "1 request · scroll to begin" : "\(requests.count) requests · scroll to begin",
                systemImage: "chevron.down"
            )
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.top, 12)
        }
    }

    private func requestPage(_ request: PrayerRequest, index: Int) -> some View {
        let category = catalog.effectiveCategory(category: request.category, title: request.title, notes: request.notes)
        let reference = catalog.verseReference(
            attached: request.verseReferences,
            category: category,
            rotation: rotations[request.identifier] ?? request.prayedCount
        )
        let listName = request.list?.name ?? "Prayer"

        return VStack(alignment: .leading, spacing: 24) {
            eyebrow("\(listName) · \(index + 1) of \(requests.count)")

            VStack(alignment: .leading, spacing: 12) {
                Text(request.title)
                    .font(.largeTitle.bold())
                    .lineLimit(snapsToPages ? 4 : nil)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: !snapsToPages)
                if !request.notes.isEmpty {
                    Text(request.notes)
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(snapsToPages ? 5 : nil)
                }
            }

            if let reference {
                verseBlock(reference)
            }

            if let prompt = catalog.prompt(for: category) {
                Text(prompt)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(snapsToPages ? 4 : nil)
            }

            statusBadges(for: request)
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
                    .lineLimit(snapsToPages ? (isLarge ? 10 : 8) : nil)
                    .fixedSize(horizontal: false, vertical: !snapsToPages)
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
    private func statusBadges(for request: PrayerRequest) -> some View {
        let isAnswered = answeredIDs.contains(request.identifier) || request.isAnswered
        let isPrayed = prayedIDs.contains(request.identifier)
        if isAnswered || isPrayed || request.isPinned {
            HStack(spacing: 8) {
                if request.isPinned {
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
            if let request = currentRequest {
                Section(request.title) {
                    if !(answeredIDs.contains(request.identifier) || request.isAnswered) {
                        Button("Mark Answered", systemImage: "checkmark.seal") {
                            markAnswered(request)
                        }
                    }
                    Button("Edit Request", systemImage: "pencil") {
                        sheet = .edit(request)
                    }
                    Button("Skip for Now", systemImage: "forward") {
                        skip(request)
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
        let prayed = requests.filter { prayedIDs.contains($0.identifier) }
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
                         : (prayed.count == 1 ? "You prayed for 1 request" : "You prayed for \(prayed.count) requests"))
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
                        ForEach(prayed) { request in
                            answeredToggleRow(request)
                            if request.identifier != prayed.last?.identifier {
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

    private func answeredToggleRow(_ request: PrayerRequest) -> some View {
        let isOn = answeredIDs.contains(request.identifier) || request.isAnswered
        return Button {
            Haptics.selection()
            if answeredIDs.contains(request.identifier) {
                answeredIDs.remove(request.identifier)
            } else if !request.isAnswered {
                answeredIDs.insert(request.identifier)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? .green : .white.opacity(0.5))
                Text(request.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(request.title)
        .accessibilityValue(isOn ? "Answered" : "Not answered")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sheet: SessionSheet) -> some View {
        switch sheet {
        case .add:
            NavigationStack { PrayerRequestEditorView() }
        case .edit(let request):
            NavigationStack { PrayerRequestEditorView(request: request) }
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
        guard requests.isEmpty else { return }
        requests = plan.requests
        rotations = Dictionary(uniqueKeysWithValues: plan.requests.map { ($0.identifier, $0.prayedCount) })
        startedAt = Date()
        timer.setGuidedSessionOpen(true)
        // Keep the screen on while the person prays without touching it.
        UIApplication.shared.isIdleTimerDisabled = true
    }

    private func end() {
        timer.setGuidedSessionOpen(false)
        UIApplication.shared.isIdleTimerDisabled = false
        modelContext.saveLoggingErrors()
    }

    /// A request counts as prayed for once its page has stayed on screen a few seconds.
    private func countCurrentRequestAfterDwell() async {
        guard let request = currentRequest, !prayedIDs.contains(request.identifier) else { return }
        try? await Task.sleep(for: Self.prayedDwell)
        guard !Task.isCancelled, currentPage == request.identifier else { return }
        request.markPrayed()
        modelContext.saveLoggingErrors()
        withAnimation(.easeIn) { _ = prayedIDs.insert(request.identifier) }
    }

    private func markAnswered(_ request: PrayerRequest) {
        Haptics.success()
        if !prayedIDs.contains(request.identifier) {
            request.markPrayed()
            prayedIDs.insert(request.identifier)
        }
        request.markAnswered()
        modelContext.saveLoggingErrors()
        withAnimation { _ = answeredIDs.insert(request.identifier) }
    }

    private func skip(_ request: PrayerRequest) {
        Haptics.selection()
        withAnimation(.snappy) {
            requests.removeAll { $0.identifier == request.identifier }
        }
    }

    /// Requests added from the menu join the session just before the closing.
    private func addNewRequests() {
        let known = Set(requests.map(\.identifier))
        let startedAt = startedAt
        let descriptor = FetchDescriptor<PrayerRequest>(
            predicate: #Predicate { $0.answeredAt == nil },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let added = ((try? modelContext.fetch(descriptor)) ?? []).filter {
            !known.contains($0.identifier) && ($0.createdAt ?? .distantPast) >= startedAt
        }
        guard !added.isEmpty else { return }
        for request in added {
            rotations[request.identifier] = request.prayedCount
        }
        requests += added
    }

    /// Ends praying: stops this session's timer, then shows the summary if anything was prayed for.
    private func finish() {
        if showsTimer {
            timer.stop(allowsUndo: false)
        }
        if prayedIDs.isEmpty {
            dismiss()
        } else {
            withAnimation(.easeInOut) { phase = .summary }
        }
    }

    private func closeSummary() {
        for request in requests where answeredIDs.contains(request.identifier) && !request.isAnswered {
            request.markAnswered()
        }
        modelContext.saveLoggingErrors()
        dismiss()
    }
}

/// Snaps to whole pages, or scrolls freely when off (for pages taller than the screen).
private struct PrayerPageSnapping: ScrollTargetBehavior {
    var isEnabled: Bool

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard isEnabled else { return }
        PagingScrollTargetBehavior.paging.updateTarget(&target, context: context)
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
