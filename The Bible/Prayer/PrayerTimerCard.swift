import SwiftUI
import SwiftData

struct PrayerTimerCard: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Timer state
    let isTimerRunning: Bool
    let isPaused: Bool
    let remainingSeconds: Int
    let totalSeconds: Int
    let formattedTime: (Int) -> String
    /// True for a few seconds after Stop.
    let canUndoStop: Bool
    /// What the running (or just-stopped) timer is for. New timers are always prayer; a study
    /// timer can only be one started before the study timer was retired.
    var runningKind: PrayerTimerKind = .prayer
    /// The verse about prayer shown under a running plain timer.
    var verseReference: String? = nil

    // Actions
    let onOpenSetup: () -> Void
    let onStartPreset: (Int) -> Void
    let onTogglePause: () -> Void
    let onAddOne: () -> Void
    let onAddFive: () -> Void
    let onStop: () -> Void
    let onUndoStop: () -> Void
    /// Opens the Prayer List; the row is left out when nil.
    var onOpenPrayerList: (() -> Void)?
    /// Begins a guided session straight away, as the last setup chose. When nil, Begin opens
    /// the setup sheet instead.
    var onBeginGuided: (() -> Void)?
    /// Reviews the exact requests before starting, with an optional preset duration.
    var onReviewGuided: ((Int?) -> Void)?
    /// Reopens a guided session closed while its timer runs; the button is left out when nil.
    var onReturnToPrayer: (() -> Void)?
    /// Opens the full timer. When set, a running timer shows as a compact line instead of the
    /// large ring, since the banner above every screen already shows it.
    var onOpenTimer: (() -> Void)?
    /// Home's Prayer card. Idle, it leads with Begin for guided prayer; a plain prayer timer is
    /// in the Timer menu, with Custom opening setup (`onOpenSetup`).
    var usesHomeLayout = false
    /// Starts a plain prayer timer from the Timer menu, never the prayer screen.
    var onStartPlainTimer: ((Int) -> Void)?

    /// Indigo, like the Prayer & Study card in Stats and the prayer screen's night sky.
    private let tint = Color.indigo
    private static let presets = [5, 10, 15, 20]

    @AppStorage(PrayerTimerController.lastMinutesKey) private var lastMinutes: Int = 0
    /// Whether presets open the prayer screen; shown as "Guided" in the picker.
    @AppStorage(AppStorageKey.guidedPrayerPresets) private var guidedPresets = true
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]
    /// Read here so the summary follows the privacy settings: titles show only when allowed.
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsPrayerTitles = false
    /// The timer Begin uses, from the last guided setup; 0 for none.
    @AppStorage(AppStorageKey.guidedBeginMinutes) private var beginMinutes = 0
    /// The saved "Pray through" choice, read here so Guided's summary follows changes to it.
    @AppStorage(AppStorageKey.prayThroughSelection) private var prayThroughData: Data?

    private var kind: PrayerTimerKind { runningKind }

    private var offersGuided: Bool { true }

    /// The card's one choice of what a preset starts; see `PrayerTimerMode`.
    private var currentMode: PrayerTimerMode {
        PrayerTimerMode.resolve(guidedEnabled: guidedPresets, offersGuided: offersGuided)
    }

    /// What Guided prays through, matching what Begin and the timer menu will open.
    private var guidedSelection: PrayThroughSelection {
        let saved = prayThroughData.flatMap { try? JSONDecoder().decode(PrayThroughSelection.self, from: $0) }
        return PrayerSessionLauncher.guidedSelection(from: saved ?? PrayThroughSelection())
    }

    private var mode: Binding<PrayerTimerMode> {
        Binding(
            get: { currentMode },
            set: { newMode in
                if newMode.guidedSetting != guidedPresets {
                    guidedPresets = newMode.guidedSetting
                    iCloudSyncCoordinator.shared.pushKey(AppStorageKey.guidedPrayerPresets)
                }
            }
        )
    }

    var body: some View {
        HeroCard(
            title: title,
            subtitle: nil,
            icon: icon,
            tint: tint,
            trailingAccessory: {
                if usesHomeLayout && !isTimerRunning {
                    timerMenu
                }
            }
        ) {
            if isTimerRunning {
                if let onOpenTimer {
                    compactRunningContent(onOpenTimer: onOpenTimer)
                } else {
                    runningContent
                }
            } else if usesHomeLayout {
                homeIdleContent
            } else {
                idleContent
            }
        }
        .animation(.snappy, value: isTimerRunning)
        .animation(.snappy, value: currentMode)
        .animation(.snappy, value: canUndoStop)
    }

    /// One name everywhere; the picker shows the mode, and a running session its own name.
    /// Home's idle card is about prayer, with timers a button away.
    private var title: String {
        if isTimerRunning { return kind.sessionName }
        return usesHomeLayout ? HomeCardID.timer.title : PrayerTimerKind.prayer.sessionName
    }

    /// While idle, the icon shows which mode the presets will start.
    private var icon: String {
        if isTimerRunning { return kind.systemImage }
        return usesHomeLayout ? HomeCardID.timer.systemImage : currentMode.systemImage
    }

    // MARK: - Running

    private var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(1, max(0, Double(remainingSeconds) / Double(totalSeconds)))
    }

    /// The running timer in brief: its state and time, opening the full timer when tapped.
    private func compactRunningContent(onOpenTimer: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Button(action: onOpenTimer) {
                HStack(spacing: 12) {
                    Image(systemName: isPaused ? "pause.circle.fill" : "timer")
                        .font(.title3)
                        .foregroundStyle(tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(isPaused ? "Paused" : "In progress")
                            .font(.subheadline.weight(.semibold))
                        Text("Tap to pause, stop, or add time")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(formattedTime(remainingSeconds))
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(tint)
                        .contentTransition(.numericText(countsDown: true))
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(12)
                .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Timer \(isPaused ? "paused" : "in progress"), \(timeAccessibilityLabel)")
            .accessibilityHint("Opens the timer controls")
            .accessibilityIdentifier("prayerTimerCardOpenTimer")

            if let onReturnToPrayer {
                Button(action: onReturnToPrayer) {
                    Label("Return to Prayer", systemImage: "list.bullet.rectangle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .tint(tint)
                .controlSize(.large)
                .accessibilityIdentifier("prayerTimerCardReturnToPrayer")
            }
        }
    }

    private var runningContent: some View {
        VStack(spacing: 16) {
            timerRing
                .frame(maxWidth: .infinity)

            HStack(spacing: 14) {
                Button(action: onTogglePause) {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .foregroundStyle(isPaused ? Color.white : Color.black)
                }
                .buttonStyle(.glass(.regular.tint(isPaused ? .green : .yellow)))
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel(isPaused ? "Resume" : "Pause")

                Button(action: onStop) {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.glass(.regular.tint(.red)))
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("Stop")

                addTimeButton("+1", label: "Add 1 minute", action: onAddOne)
                addTimeButton("+5", label: "Add 5 minutes", action: onAddFive)
            }
            .frame(maxWidth: .infinity)

            if let onReturnToPrayer {
                // A guided session is still going; its topics are a tap away.
                Button(action: onReturnToPrayer) {
                    Label("Return to Prayer", systemImage: "list.bullet.rectangle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .tint(tint)
                .controlSize(.large)
                .accessibilityIdentifier("prayerTimerCardReturnToPrayer")
            } else {
                PrayerMeditationVerse(reference: verseReference, tint: tint)
            }
        }
    }

    private var timerRing: some View {
        let ringSize: CGFloat = horizontalSizeClass == .compact ? 150 : 170

        return ZStack {
            Circle()
                .stroke(tint.opacity(0.15), lineWidth: 8)

            ringProgress

            VStack(spacing: 2) {
                Text(formattedTime(remainingSeconds))
                    .font(.system(size: horizontalSizeClass == .compact ? 34 : 40, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(isPaused ? AnyShapeStyle(.secondary) : AnyShapeStyle(tint))
                    .contentTransition(.numericText(countsDown: true))

                if isPaused {
                    Text("Paused")
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(width: ringSize, height: ringSize)
        .animation(.linear(duration: 1), value: remainingSeconds)
        .animation(.easeInOut, value: isPaused)
        .contentShape(Circle())
        .onTapGesture(perform: onTogglePause)
        // VoiceOver reads the remaining time; pausing is offered as an action.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(timeAccessibilityLabel)
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityAction(named: isPaused ? "Resume" : "Pause", onTogglePause)
    }

    @ViewBuilder
    private var ringProgress: some View {
        let ring = Circle()
            .trim(from: 0, to: progress)
            .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            .rotationEffect(.degrees(-90))

        if isPaused {
            // A slow pulse makes a paused timer easy to spot.
            ring.phaseAnimator([1.0, 0.35]) { content, opacity in
                content.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 1.1)
            }
        } else {
            ring
        }
    }

    private var timeAccessibilityLabel: String {
        let remaining = Duration.seconds(remainingSeconds)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
        return isPaused ? "\(remaining) remaining, paused" : "\(remaining) remaining"
    }

    private func addTimeButton(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
        }
        .buttonStyle(.glass(.clear))
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel(label)
    }

    // MARK: - Idle

    private var idleContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            // One tap chooses what the session is for; presets and Start use it.
            Picker("Timer type", selection: mode) {
                ForEach(PrayerTimerMode.available(offersGuided: offersGuided)) { mode in
                    Text(mode == .prayer ? "Timed" : mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("prayerTimerCardModePicker")

            if currentMode == .guided {
                // What Guided prays through; chosen topics open their session setup for editing.
                let sessionTopics = PrayerSessionBuilder.topics(for: guidedSelection, from: activeTopics)
                GuidedPrayThroughSummary(
                    mode: guidedSelection.mode,
                    topicCount: sessionTopics.count,
                    titles: showsPrayerTitles ? sessionTopics.map(\.title) : nil,
                    fallsBack: PrayerSessionBuilder.fallsBackToSuggestions(for: guidedSelection, from: activeTopics),
                    tint: tint,
                    onPrepareTopics: {
                        reviewGuided(minutes: beginMinutes > 0 ? beginMinutes : nil)
                    }
                )
                .transition(.opacity)

                if onBeginGuided != nil || onReviewGuided != nil {
                    guidedStartSection(
                        onBegin: { beginGuided() },
                        onOpenPrayerList: onOpenPrayerList,
                        canBegin: true
                    )
                } else {
                    presetsSection
                }
            } else {
                presetsSection
            }

            undoStopRow

            if currentMode == .prayer, activeTopics.isEmpty, let onOpenPrayerList {
                // Guided appears once there are topics; until then, point the way to them.
                PrayerListInvitationLine(action: onOpenPrayerList)
                    .transition(.opacity)
            }

            Divider()

            if currentMode == .guided {
                GuidedOpeningVerse()
            } else {
                PrayerStatsSummaryRow(kind: .prayer, tint: tint)
            }
        }
    }

    /// Home's Timer menu: a prayer timer in one more tap, with the last length used when it
    /// isn't a preset, and Custom for any other length.
    private var timerMenu: some View {
        Menu {
            ForEach(timerMenuMinutes, id: \.self) { minutes in
                Button("\(minutes) min") {
                    if let onStartPlainTimer {
                        onStartPlainTimer(minutes)
                    } else {
                        onOpenSetup()
                    }
                }
                .accessibilityLabel("\(minutes) minutes")
            }
            Divider()
            Button("Custom…", systemImage: "ellipsis", action: onOpenSetup)
        } label: {
            Label("Timer", systemImage: "timer")
                .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.glass)
        .controlSize(.small)
        .tint(tint)
        .accessibilityHint("Starts a prayer timer")
        .accessibilityIdentifier("prayerTimerCardTimerMenu")
    }

    private var timerMenuMinutes: [Int] {
        showsLastDuration ? (Self.presets + [lastMinutes]).sorted() : Self.presets
    }

    @ViewBuilder
    private var undoStopRow: some View {
        if canUndoStop {
            HStack {
                Label("\(kind.title) timer stopped", systemImage: "stop.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Undo", action: onUndoStop)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderless)
            }
            .padding(10)
            .background {
                RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.1))
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    /// Home's idle card: what the next guided prayer covers, and Begin and Topics. A plain
    /// prayer timer starts from the Timer menu in the header.
    private var homeIdleContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            let sessionTopics = PrayerSessionBuilder.topics(for: guidedSelection, from: activeTopics)
            GuidedPrayThroughSummary(
                mode: guidedSelection.mode,
                topicCount: sessionTopics.count,
                titles: showsPrayerTitles ? sessionTopics.map(\.title) : nil,
                fallsBack: PrayerSessionBuilder.fallsBackToSuggestions(for: guidedSelection, from: activeTopics),
                tint: tint,
                onPrepareTopics: {
                    reviewGuided(minutes: beginMinutes > 0 ? beginMinutes : nil)
                }
            )

            guidedStartSection(
                onBegin: { beginGuided() },
                onOpenPrayerList: onOpenPrayerList,
                canBegin: true
            )

            // Undo after Stop is offered app-wide (`AppPrayerTimerPresentations`).
        }
    }

    /// Guided's start: Begin starts straight away, with the timer the last setup chose if any;
    /// Prayer List opens the place where topics can be managed. Compact labels keep the actions
    /// side by side on iPhone.
    private func guidedStartSection(
        onBegin: @escaping () -> Void,
        onOpenPrayerList: (() -> Void)?,
        canBegin: Bool
    ) -> some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))

        return layout {
            Button(action: onBegin) {
                // The card's title and picker already say Guided. A remembered timer shows on
                // the button, so it's clear what Begin will do.
                Label(beginMinutes > 0 ? "Begin · \(beginMinutes) min" : "Begin", systemImage: "play.fill")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(tint)
            .disabled(!canBegin)
            .accessibilityLabel(beginMinutes > 0 ? "Begin guided prayer, \(beginMinutes) minutes" : "Begin guided prayer")
            .accessibilityIdentifier("prayerTimerCardBeginGuided")

            if let onOpenPrayerList {
                Button(action: onOpenPrayerList) {
                    // Equal widths keep the two primary destinations balanced on a compact card.
                    Label("Topics", systemImage: "list.bullet")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .tint(tint)
                .accessibilityHint("Opens your prayer list")
                .accessibilityIdentifier("prayerTimerCardPrayerList")
            }
        }
        .padding(.top, 2)
    }

    /// Begins straight away, or opens the sheet where the card has no way to.
    private func beginGuided() {
        if let onBeginGuided {
            onBeginGuided()
        } else {
            reviewGuided(minutes: nil)
        }
    }

    private func reviewGuided(minutes: Int?) {
        if let onReviewGuided {
            onReviewGuided(minutes)
        } else {
            onOpenSetup()
        }
    }

    private var showsLastDuration: Bool {
        lastMinutes > 0 && !Self.presets.contains(lastMinutes)
    }

    /// Presets, your last duration (when it isn't a preset), and Custom in one row of capsules,
    /// under a single "minutes" label.
    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Start a session · minutes")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            if dynamicTypeSize.isAccessibilitySize {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    presetControls
                }
            } else {
                HStack(spacing: 8) {
                    presetControls
                }
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var presetControls: some View {
        ForEach(Self.presets, id: \.self) { minutes in
            presetButton(minutes, accessibilityLabel: "Start \(minutes) minutes")
        }
        if showsLastDuration {
            presetButton(lastMinutes, accessibilityLabel: "Start \(lastMinutes) minutes, your last duration")
        }
        Button(action: onOpenSetup) {
            Image(systemName: "ellipsis")
                .font(.headline)
        }
        .buttonStyle(PresetCapsuleStyle(tint: tint))
        .accessibilityLabel("Custom timer duration")
    }

    private func presetButton(_ minutes: Int, accessibilityLabel: String) -> some View {
        Button {
            if currentMode == .guided {
                reviewGuided(minutes: minutes)
            } else {
                onStartPreset(minutes)
            }
        } label: {
            Text("\(minutes)")
                .font(.headline.weight(.bold))
                .fontDesign(.rounded)
                .monospacedDigit()
        }
        .buttonStyle(PresetCapsuleStyle(tint: tint))
        .accessibilityLabel(accessibilityLabel)
    }
}

#Preview("Idle, with prayer topics") {
    let container = try! ModelContainer(
        for: PrayerList.self, PrayerTopic.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    ["Mom's surgery", "My spouse", "Pastor Mike"].forEach {
        container.mainContext.insert(PrayerTopic(title: $0))
    }
    UserDefaults.standard.set(true, forKey: AppStorageKey.guidedPrayerPresets)
    UserDefaults.standard.set(7, forKey: PrayerTimerController.lastMinutesKey)

    return ScrollView {
        PrayerTimerCard(
            isTimerRunning: false,
            isPaused: false,
            remainingSeconds: 0,
            totalSeconds: 0,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: false,
            onOpenSetup: {},
            onStartPreset: { _ in },
            onTogglePause: {},
            onAddOne: {},
            onAddFive: {},
            onStop: {},
            onUndoStop: {},
            onOpenPrayerList: {},
            onBeginGuided: {}
        )
        .padding()
    }
    .modelContainer(container)
}

#Preview("Idle, on Home") {
    let container = try! ModelContainer(
        for: PrayerList.self, PrayerTopic.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    ["Mom's surgery", "My spouse", "Pastor Mike"].forEach {
        container.mainContext.insert(PrayerTopic(title: $0))
    }

    return ScrollView {
        PrayerTimerCard(
            isTimerRunning: false,
            isPaused: false,
            remainingSeconds: 0,
            totalSeconds: 0,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: false,
            onOpenSetup: {},
            onStartPreset: { _ in },
            onTogglePause: {},
            onAddOne: {},
            onAddFive: {},
            onStop: {},
            onUndoStop: {},
            onOpenPrayerList: {},
            onBeginGuided: {},
            usesHomeLayout: true
        )
        .padding()
    }
    .modelContainer(container)
}

#Preview("Running") {
    ScrollView {
        PrayerTimerCard(
            isTimerRunning: true,
            isPaused: false,
            remainingSeconds: 438,
            totalSeconds: 600,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: false,
            onOpenSetup: {},
            onStartPreset: { _ in },
            onTogglePause: {},
            onAddOne: {},
            onAddFive: {},
            onStop: {},
            onUndoStop: {},
            onReturnToPrayer: {}
        )
        .padding()
    }
    .modelContainer(for: [PrayerList.self, PrayerTopic.self], inMemory: true)
}

#Preview("Idle, no prayer topics") {
    return ScrollView {
        PrayerTimerCard(
            isTimerRunning: false,
            isPaused: false,
            remainingSeconds: 0,
            totalSeconds: 0,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: false,
            onOpenSetup: {},
            onStartPreset: { _ in },
            onTogglePause: {},
            onAddOne: {},
            onAddFive: {},
            onStop: {},
            onUndoStop: {},
            onOpenPrayerList: {}
        )
        .padding()
    }
    .modelContainer(for: [PrayerList.self, PrayerTopic.self], inMemory: true)
}

#Preview("Running, on Home") {
    ScrollView {
        PrayerTimerCard(
            isTimerRunning: true,
            isPaused: false,
            remainingSeconds: 438,
            totalSeconds: 600,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: false,
            onOpenSetup: {},
            onStartPreset: { _ in },
            onTogglePause: {},
            onAddOne: {},
            onAddFive: {},
            onStop: {},
            onUndoStop: {},
            onReturnToPrayer: {},
            onOpenTimer: {}
        )
        .padding()
    }
    .modelContainer(for: [PrayerList.self, PrayerTopic.self], inMemory: true)
}
