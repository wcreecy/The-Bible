import SwiftData
import SwiftUI
import UIKit

/// The timer card's ••• sheet: a custom duration, and for Guided, what to pray through. It
/// opens in the card's mode and shares the card's Prayer | Guided | Study choice.
struct PrayerStudyTimerSetupView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Locks the sheet to one mode and hides the picker, such as Guided from the Prayer List.
    var fixedMode: PrayerTimerMode?
    var initialMinutes: Int?
    /// Called with what was chosen. The "Pray through" choice is saved first, so the caller
    /// can start the session from it.
    let onStart: (PrayerSetupChoice) -> Void

    @State private var selectedMinutes: Int = 15
    @State private var showsTimerSettings = false
    @State private var selection = PrayThroughSelection.saved
    @State private var usesTimer = false
    @State private var excludedTopicIDs: Set<String> = []
    @State private var usesStarterSession = false
    @State private var showsReminders = false
    /// Where the start button is on screen, so the ripple begins under the person's finger.
    @State private var startButtonFrame: CGRect = .zero
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false
    @AppStorage(PrayerTimerController.lastMinutesKey) private var lastMinutes: Int = 0
    @AppStorage(PrayerTimerKind.preferenceKey) private var kindRaw = PrayerTimerKind.prayer.rawValue
    @AppStorage(AppStorageKey.guidedPrayerPresets) private var guidedPresets = true
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]

    private var offersGuided: Bool { true }

    private var mode: PrayerTimerMode {
        fixedMode ?? PrayerTimerMode.resolve(
            kind: PrayerTimerKind(rawValue: kindRaw) ?? .prayer,
            guidedEnabled: guidedPresets,
            offersGuided: offersGuided
        )
    }

    /// The same choice as the card's picker; changing it here changes the card too.
    private var modeBinding: Binding<PrayerTimerMode> {
        Binding(
            get: { mode },
            set: { newMode in
                kindRaw = newMode.kind.rawValue
                if let guided = newMode.guidedSetting, guided != guidedPresets {
                    guidedPresets = guided
                    iCloudSyncCoordinator.shared.pushKey(AppStorageKey.guidedPrayerPresets)
                }
            }
        )
    }

    /// Whether Start opens the prayer screen.
    private var isGuided: Bool { mode == .guided }

    private var showsDuration: Bool { !isGuided || usesTimer }

    private var proposedTopics: [PrayerTopic] {
        PrayerSessionBuilder.topics(for: selection, from: activeTopics)
    }

    private var choice: PrayerSetupChoice {
        PrayerSetupChoice(
            minutes: showsDuration ? selectedMinutes : nil,
            isGuided: isGuided,
            excludedTopicIDs: excludedTopicIDs,
            usesStarterSession: usesStarterSession
        )
    }

    private var chosenTopicCount: Int {
        PrayerSessionPlan.plan(for: choice, selection: selection, from: activeTopics)?.topics.count ?? 0
    }

    private var title: String {
        if fixedMode == .guided { return "Prepare to Pray" }
        return "\(mode.title) Timer"
    }

    /// The line under the title.
    private var subtitle: String {
        if isGuided { return "You’ll pray through a few topics, one at a time, each with a verse. Pray as long as you like." }
        return mode == .study ? "Choose how long to study." : "Choose how long to pray."
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                if fixedMode == nil {
                    Picker("Timer type", selection: modeBinding) {
                        ForEach(PrayerTimerMode.available(offersGuided: offersGuided)) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                if contextualTipsEnabled {
                    ContextualTipView(
                        id: "timer.mindfulMinutes",
                        title: "Track mindful minutes",
                        message: "Completed prayer and study timers can contribute Mindful Minutes to Apple Health when access is allowed in Settings.",
                        systemImage: "heart.text.square",
                        actionTitle: "Timer Settings",
                        action: { showsTimerSettings = true }
                    )
                }

                if mode == .guided {
                    // Offered with or without requests, so skipping or excluding everything
                    // still leaves a way to pray.
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Pray Without a List", isOn: $usesStarterSession.animation())
                            .accessibilityIdentifier("prayerSetupStarterToggle")
                        Text("A starter prayer: gratitude, confession, others, and personal needs. These prompts won't be added to your prayer list.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if !usesStarterSession {
                        PrayThroughPicker(selection: $selection, allowsTimerOnly: false)
                        PrayerSessionReview(
                            topics: proposedTopics,
                            selection: selection,
                            excludedIDs: $excludedTopicIDs
                        )
                    }
                    if chosenTopicCount == 0 && !usesStarterSession {
                        Text("No requests are included. Choose other topics above, restore an excluded request, or turn on Pray Without a List.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                timerSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .prayerPrivacyLock(when: isGuided)
        .safeAreaInset(edge: .bottom) {
            startBar
        }
        .animation(.snappy, value: mode)
        .sheet(isPresented: $showsReminders) {
            PrayerRemindersSheet()
        }
        .sheet(isPresented: $showsTimerSettings) {
            NavigationStack {
                SettingsTimerDetailView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsTimerSettings = false }
                        }
                    }
            }
        }
        .onAppear {
            usesStarterSession = activeTopics.isEmpty
            // Start from the duration used last time.
            if (1...120).contains(lastMinutes) {
                selectedMinutes = lastMinutes
            }
            if let initialMinutes {
                selectedMinutes = initialMinutes
                usesTimer = true
            }
            // "Just Timer" is now the Prayer mode, so Guided always prays through something.
            if selection.mode == .timerOnly {
                selection.mode = .suggested
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title.bold())
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            // Prayer, not study: reminders start a prayer.
            if mode != .study {
                Button {
                    showsReminders = true
                } label: {
                    Image(systemName: "bell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                        .background(.quaternary, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Prayer Reminders")
                .accessibilityIdentifier("prayerSetupRemindersButton")
            }
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
    }

    /// The timer: optional for a guided session, the whole point otherwise.
    private var timerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Timer")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)

            VStack(spacing: 0) {
                if isGuided {
                    Toggle(isOn: $usesTimer.animation()) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Use a Timer")
                                .font(.body.weight(.semibold))
                            Text(usesTimer ? "Ends after the time you choose" : "Pray at your own pace")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }

                if showsDuration {
                    if isGuided {
                        Divider().padding(.leading, 14)
                    }
                    Picker("Minutes", selection: $selectedMinutes) {
                        ForEach(1...120, id: \.self) { m in
                            Text("\(m) minute\(m == 1 ? "" : "s")").tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 150)
                    .padding(.horizontal, 8)
                }
            }
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    /// Start, kept in reach at the bottom with what it will start just above it.
    private var startBar: some View {
        VStack(spacing: 10) {
            if isGuided {
                Text(PrayThroughPicker.summary(topicCount: chosenTopicCount, showsEstimatedTime: usesTimer))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("prayerTimerSetupSummary")
            }
            if isGuided {
                // Held rather than tapped, so beginning to pray is a deliberate moment.
                HoldToStartButton(
                    title: "Hold to Start Praying",
                    releaseTitle: "Release to Start Praying",
                    onCompletion: beginGuidedPrayerTransition,
                    completionHaptic: .waterDrop,
                    completionDelay: reduceMotion ? 0.25 : 0.8,
                    action: start
                )
                    .disabled(chosenTopicCount == 0)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { startButtonFrame = $0 }
                    .accessibilityIdentifier("prayerTimerSetupStartButton")
            } else {
                Button(action: start) {
                    Text("Start Timer")
                        .font(.headline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GameProminentButtonStyle(tint: .indigo))
                .controlSize(.large)
                .accessibilityIdentifier("prayerTimerSetupStartButton")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.background)
    }

    private func start() {
        guard !isGuided || chosenTopicCount > 0 else { return }
        if isGuided && !usesStarterSession {
            PrayThroughSelection.saved = selection
        }
        onStart(choice)
        dismiss()
        // The overlay removes itself once its ripple has settled and the prayer screen is up.
    }

    /// The hold was released: the page ripples into the prayer scene from where the finger
    /// lifted, or from the button's center if that isn't known.
    private func beginGuidedPrayerTransition(_ release: HoldRelease) {
        guard isGuided else { return }
        let origin = release.location ?? CGPoint(x: startButtonFrame.midX, y: startButtonFrame.midY)
        PrayerLaunchTransitionOverlay.shared.show(from: origin, in: release.window, reduceMotion: reduceMotion)
    }
}

/// A window over the whole app for the handoff from Start Praying to the prayer screen. It
/// covers the sheet closing and the prayer screen opening, so neither is seen; only the page
/// rippling into the scene.
@MainActor
private final class PrayerLaunchTransitionOverlay {
    static let shared = PrayerLaunchTransitionOverlay()

    private var window: UIWindow?

    private init() {}

    /// - Parameter sourceWindow: The window the button is in. On iPad with several windows open,
    ///   that's the one to cover; without it, the key window of the active scene is used.
    func show(from origin: CGPoint, in sourceWindow: UIWindow?, reduceMotion: Bool) {
        guard window == nil else { return }
        let fallbackScene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        guard let scene = sourceWindow?.windowScene ?? fallbackScene else { return }

        let now = Date()
        // The page as it looks right now, to be rippled away.
        let sourceImage = (sourceWindow ?? scene.windows.first(where: \.isKeyWindow))
            .map(snapshot)
        let overlayWindow = UIWindow(windowScene: scene)
        overlayWindow.windowLevel = .alert + 1
        overlayWindow.backgroundColor = .clear
        let host = UIHostingController(
            rootView: PrayerLaunchTransitionView(
                sourceImage: sourceImage,
                origin: origin,
                // The same scene the prayer screen will choose, so the hand-off is invisible.
                scene: PrayerScene.forDay(of: now),
                timeOfDay: PrayerTimeOfDay.at(now),
                reduceMotion: reduceMotion,
                onSettled: { [weak self] in self?.finishWhenSessionIsUp() }
            )
        )
        host.view.backgroundColor = .clear
        overlayWindow.rootViewController = host
        overlayWindow.isHidden = false
        window = overlayWindow
        // The prayer screen holds its words back until this is gone.
        PrayerSessionPresenter.shared.isLaunchTransitionActive = true
    }

    /// Waits, briefly, for the prayer screen to be showing under the overlay, then fades the
    /// overlay away. The prayer screen shows the same still scene, so nothing seems to change.
    private func finishWhenSessionIsUp() {
        Task { @MainActor in
            let deadline = Date().addingTimeInterval(2.5)
            while PrayerSessionPresenter.shared.activeSession == nil, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(50))
            }
            // A moment for the prayer screen to draw its first frame.
            try? await Task.sleep(for: .milliseconds(150))
            guard let window else {
                PrayerSessionPresenter.shared.isLaunchTransitionActive = false
                return
            }
            // The water is still: the prayer screen's words start fading in as the overlay
            // fades away above them.
            PrayerSessionPresenter.shared.isLaunchTransitionActive = false
            UIView.animate(withDuration: 0.3) {
                window.alpha = 0
            } completion: { _ in
                window.isHidden = true
                if self.window === window { self.window = nil }
            }
        }
    }

    private func snapshot(_ window: UIWindow) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true
        return UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: false)
        }
    }
}

/// The page, with the prayer scene beneath it, as a pond a stone has just dropped into. Both
/// layers ripple together through `prayerRipple` while the page fades, leaving the scene; then
/// the water settles and `onSettled` runs.
private struct PrayerLaunchTransitionView: View {
    let sourceImage: UIImage?
    /// Where the stone lands, in window coordinates: the start button.
    let origin: CGPoint
    let scene: PrayerScene
    let timeOfDay: PrayerTimeOfDay
    let reduceMotion: Bool
    let onSettled: () -> Void

    @State private var start: Date?

    /// How long the water moves before it's still.
    private let duration: TimeInterval = 1.8
    /// When the page has fully faded into the scene, partway through the ripple.
    private let fadeEnd: TimeInterval = 1.1
    private let maxAmplitude: Double = 18

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { context in
            let elapsed = start.map { context.date.timeIntervalSince($0) } ?? 0
            GeometryReader { proxy in
                ZStack {
                    PrayerSceneBackground(scene: scene, time: timeOfDay)

                    if let sourceImage {
                        Image(uiImage: sourceImage)
                            .resizable()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .opacity(pageOpacity(at: elapsed))
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
                // The page and the scene ripple as one surface.
                .layerEffect(
                    ShaderLibrary.prayerRipple(
                        .float2(origin),
                        .float(elapsed),
                        .float(amplitude(at: elapsed)),
                        .float(13),
                        .float(2.6),
                        .float(900)
                    ),
                    maxSampleOffset: CGSize(width: maxAmplitude, height: maxAmplitude),
                    isEnabled: !reduceMotion && elapsed < duration
                )
            }
            .ignoresSafeArea()
        }
        .onAppear {
            start = .now
            // Reduce Motion: a plain cross-fade, then the same hand-off.
            let settles = reduceMotion ? 0.45 : duration
            DispatchQueue.main.asyncAfter(deadline: .now() + settles) { onSettled() }
        }
    }

    /// The page stays solid for an instant as the stone lands, then dissolves into the water.
    private func pageOpacity(at elapsed: TimeInterval) -> Double {
        if reduceMotion { return max(0, 1 - elapsed / 0.4) }
        let t = min(1, max(0, (elapsed - 0.1) / (fadeEnd - 0.1)))
        return 1 - t * t * (3 - 2 * t)
    }

    /// The ripple's strength over the whole screen: full at first, easing to zero so the water
    /// goes completely still at `duration`, even at the far edges the rings reached last.
    private func amplitude(at elapsed: TimeInterval) -> Double {
        let remaining = max(0, 1 - elapsed / duration)
        return maxAmplitude * remaining * remaining
    }
}

/// Sample lists and topics for the preview, kept for the preview's whole life.
@MainActor
private enum PrayerSetupPreviewData {
    static let container: ModelContainer = {
        let container = try! ModelContainer(
            for: PrayerList.self, PrayerTopic.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        let family = PrayerList(name: "Family", sortOrder: 0)
        let church = PrayerList(name: "Church", sortOrder: 1)
        [family, church].forEach(container.mainContext.insert)
        for (title, list) in [("Mom's surgery", family), ("My spouse", family), ("The kids' faith", family), ("Pastor Mike", church), ("Missionaries", church)] {
            container.mainContext.insert(PrayerTopic(title: title, list: list))
        }
        return container
    }()
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            PrayerStudyTimerSetupView(fixedMode: .guided) { _ in }
                .presentationDetents([.large])
        }
        .modelContainer(PrayerSetupPreviewData.container)
}
