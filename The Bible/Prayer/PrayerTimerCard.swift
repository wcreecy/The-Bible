import SwiftUI
import SwiftData

/// Where the verse shown during a prayer session comes from.
enum PrayerVerseSource: String, CaseIterable, Identifiable {
    case verseOfDay
    case pinned
    case favorite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .verseOfDay: "Verse of the Day"
        case .pinned: "Pinned Verse"
        case .favorite: "A Favorite"
        }
    }

    var systemImage: String {
        switch self {
        case .verseOfDay: "sun.max"
        case .pinned: "pin"
        case .favorite: "heart"
        }
    }
}

struct PrayerTimerCard: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Timer state
    let isTimerRunning: Bool
    let isPaused: Bool
    let remainingSeconds: Int
    let totalSeconds: Int
    let formattedTime: (Int) -> String
    /// Shown as a meditation verse when chosen as the source.
    let verseOfDay: HomeVerseRef?
    /// True for a few seconds after Stop.
    let canUndoStop: Bool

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

    /// Indigo, like the Prayer & Study card in Stats and the prayer screen's night sky.
    private let tint = Color.indigo
    private static let presets = [5, 10, 15, 20]

    @AppStorage(PrayerTimerController.lastMinutesKey) private var lastMinutes: Int = 0
    /// The kind of the next session; it matches the running one while a timer runs.
    @AppStorage(PrayerTimerKind.preferenceKey) private var kindRaw = PrayerTimerKind.prayer.rawValue
    /// Whether presets open the prayer screen; shown as "Guided" in the picker.
    @AppStorage(AppStorageKey.guidedPrayerPresets) private var guidedPresets = true
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]
    /// Read here so the summary follows the privacy settings: titles show only when allowed.
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsPrayerTitles = false
    @AppStorage(AppStorageKey.locksPrayerList) private var locksPrayerList = false
    /// The timer Begin uses, from the last guided setup; 0 for none.
    @AppStorage(AppStorageKey.guidedBeginMinutes) private var beginMinutes = 0
    /// The saved "Pray through" choice, read here so Guided's summary follows changes to it.
    @AppStorage(AppStorageKey.prayThroughSelection) private var prayThroughData: Data?

    private var kind: PrayerTimerKind {
        PrayerTimerKind(rawValue: kindRaw) ?? .prayer
    }

    private var offersGuided: Bool { true }

    /// The card's one choice of what a preset starts; see `PrayerTimerMode`.
    private var currentMode: PrayerTimerMode {
        PrayerTimerMode.resolve(kind: kind, guidedEnabled: guidedPresets, offersGuided: offersGuided)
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
                kindRaw = newMode.kind.rawValue
                if let guided = newMode.guidedSetting, guided != guidedPresets {
                    guidedPresets = guided
                    iCloudSyncCoordinator.shared.pushKey(AppStorageKey.guidedPrayerPresets)
                }
            }
        )
    }

    var body: some View {
        HeroCard(
            // One name everywhere; the tabs below show the mode, and a running session its own name.
            title: isTimerRunning ? kind.sessionName : "Prayer & Study",
            subtitle: nil,
            // While idle, the icon shows which mode the presets will start.
            icon: isTimerRunning ? kind.systemImage : currentMode.systemImage,
            tint: tint
        ) {
            if isTimerRunning {
                if let onOpenTimer {
                    compactRunningContent(onOpenTimer: onOpenTimer)
                } else {
                    runningContent
                }
            } else {
                idleContent
            }
        }
        .animation(.snappy, value: isTimerRunning)
        .animation(.snappy, value: currentMode)
        .animation(.snappy, value: canUndoStop)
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
                PrayerMeditationVerse(verseOfDay: verseOfDay, tint: tint)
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
                    titles: PrayerPrivacyLock.shouldShowTitles(lockEnabled: locksPrayerList, titlesEnabled: showsPrayerTitles)
                        ? sessionTopics.map(\.title) : nil,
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

            if currentMode == .prayer, activeTopics.isEmpty, let onOpenPrayerList {
                // Guided appears once there are topics; until then, point the way to them.
                PrayerListInvitationLine(action: onOpenPrayerList)
                    .transition(.opacity)
            }

            Divider()

            if currentMode == .guided {
                GuidedOpeningVerse()
            } else {
                PrayerStatsSummaryRow(kind: currentMode.kind, tint: tint)
            }
        }
    }

    /// Guided's start: Begin starts straight away, with the timer the last setup chose if any;
    /// Prayer List opens the place where topics can be managed.
    /// Side by side at regular size, stacked at accessibility sizes so neither is squeezed.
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
                    .font(.subheadline.weight(.semibold))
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
                    Label("Prayer List", systemImage: "list.bullet")
                        .font(.subheadline.weight(.semibold))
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

/// A compact, tinted capsule that shares the row's width evenly with its neighbors.
private struct PresetCapsuleStyle: ButtonStyle {
    let tint: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(tint.opacity(configuration.isPressed ? 0.24 : 0.14), in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.85), value: configuration.isPressed)
    }
}

// MARK: - Prayer list

/// What a guided session will pray through, while Guided is chosen: where the topics come
/// from and how many there are. No titles or list names, which may be private. It opens Prepare
/// to Pray so the next session's selection can be reviewed or edited.
private struct GuidedPrayThroughSummary: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mode: PrayThroughMode
    /// How many topics the session will open.
    let topicCount: Int
    /// The topics' titles, only when the person has allowed titles on Home; nil otherwise.
    let titles: [String]?
    /// The chosen lists or topics have nothing left today, so the suggestions are used.
    let fallsBack: Bool
    let tint: Color
    /// Opens Prepare to Pray for the current guided selection.
    let onPrepareTopics: (() -> Void)?

    private var source: String {
        guard !fallsBack else { return "Next guided prayer" }
        switch mode {
        case .suggested, .timerOnly: return "Next guided prayer"
        case .all: return "All topics"
        case .lists: return "Lists you chose"
        case .topics: return "Topics you chose"
        }
    }

    /// "Zoe's Health, Zoe's Protection, Mom's Health +2" when titles are allowed, else the count.
    private var countText: String {
        if let titles, !titles.isEmpty {
            let shown = titles.prefix(3).formatted(.list(type: .and, width: .narrow))
            return titles.count > 3 ? "\(shown) +\(titles.count - 3)" : shown
        }
        switch topicCount {
        case 0: return "Choose topics or try a starter prayer"
        case 1: return "1 topic"
        default: return "\(topicCount) topics"
        }
    }

    private var fallbackNote: String? {
        guard fallsBack else { return nil }
        return mode == .lists
            ? "nothing left in your chosen lists today"
            : "nothing left in your chosen topics today"
    }

    var body: some View {
        if let onPrepareTopics {
            Button(action: onPrepareTopics) {
                content(showsLink: true)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Prepare to Pray")
            .accessibilityIdentifier("prayerTimerCardPrepareGuidedRow")
        } else {
            content(showsLink: false)
                .accessibilityElement(children: .combine)
        }
    }

    /// The same symbols as the "Pray Through" choices in setup.
    private var sourceImage: String {
        guard !fallsBack else { return "sparkles" }
        switch mode {
        case .suggested, .timerOnly: return "sparkles"
        case .all: return "square.stack"
        case .lists: return "list.bullet"
        case .topics: return "checklist"
        }
    }

    /// The source and its count in a tinted row, like the running timer's row, so it reads as
    /// one tappable thing rather than loose lines of text.
    private func content(showsLink: Bool) -> some View {
        // At accessibility sizes the icon tile is dropped so the words have the width.
        let isLarge = dynamicTypeSize.isAccessibilitySize

        return HStack(spacing: 12) {
            if !isLarge {
                Image(systemName: sourceImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(source)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(fallbackNote.map { "\(countText) · \($0)" } ?? countText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .privacySensitive(titles != nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsLink {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(10)
        .background(
            tint.opacity(0.08),
            in: RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous))
    }
}

/// "Pray through a list of topics · Set up ›", in Prayer mode before there are any topics.
private struct PrayerListInvitationLine: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("Pray for a list of topics")
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Group {
                    Text("Set up")
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(.indigo)
            }
            .font(.footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Set up a prayer list to pray for")
        .accessibilityHint("Opens your prayer list")
        .accessibilityIdentifier("prayerTimerCardPrayerListInvitation")
    }
}

// MARK: - Guided opening verse

/// Previews the same daily scripture shown on a new guided session's welcome page.
private struct GuidedOpeningVerse: View {
    var body: some View {
        TimelineView(.periodic(from: Calendar.current.startOfDay(for: .now), by: 60)) { context in
            if let opening = PrayerScriptureCatalog.shared.welcome(on: context.date) {
                let passage = PrayerPassageText.passage(for: opening.reference, in: BibleData.books)
                VStack(alignment: .leading, spacing: 4) {
                    if let passage {
                        Text("\u{201C}\(passage.text)\u{201D}")
                            .font(.callout.italic())
                            .lineLimit(3)
                        Text("\(passage.reference) \(BibleRepository.shared.activeTranslation.abbreviation)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(opening.reference)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Stats summary

/// This week's time, streak, and last session for the chosen kind of session; or an
/// invitation before any history.
private struct PrayerStatsSummaryRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let kind: PrayerTimerKind
    let tint: Color

    /// Bumped when prayer stats change (including from another device).
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let summary = PrayerStatsStore.store(for: kind).summary()

        content(summary)
            // Refresh on appear too, in case stats changed while Home was hidden.
            .onAppear { revision += 1 }
            .onChange(of: AppDataChanges.shared.prayerStats) {
                revision += 1
            }
    }

    @ViewBuilder
    private func content(_ summary: PrayerStatsSummary) -> some View {
        if summary.hasHistory {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                stat(prayerMinutesText(summary.weekSeconds), caption: kind == .prayer ? "Prayer this week" : "Study this week", systemImage: "clock.fill")
                stat(
                    summary.currentStreak == 1 ? "1 day" : "\(summary.currentStreak) days",
                    caption: "\(kind.title) streak",
                    systemImage: "flame.fill"
                )
                stat(prayerMinutesText(summary.lastSessionSeconds), caption: "Last session", systemImage: "clock.arrow.circlepath")
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if kind == .prayer {
                    Text("Your prayer time will appear here after your first session.")
                } else {
                    Text("Your study time will appear here after your first session.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func stat(_ value: String, caption: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
            }
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Meditation verse

/// A verse to dwell on while the timer runs: Verse of the Day, the pinned verse, or a
/// favorite. Falls back to the Verse of the Day when the chosen source is empty.
private struct PrayerMeditationVerse: View {
    let verseOfDay: HomeVerseRef?
    let tint: Color

    @AppStorage(AppStorageKey.prayerTimerVerseSource) private var sourceRaw = PrayerVerseSource.verseOfDay.rawValue
    @Query(sort: [SortDescriptor(\Favorite.createdAt)]) private var favorites: [Favorite]

    private var source: PrayerVerseSource {
        PrayerVerseSource(rawValue: sourceRaw) ?? .verseOfDay
    }

    private var pinnedVerse: HomeVerseRef? {
        guard let shared = UserDefaults(suiteName: "group.bible.app"),
              let book = shared.string(forKey: "pinnedVerseBook"), !book.isEmpty else { return nil }
        let chapter = shared.integer(forKey: "pinnedVerseChapter")
        let verse = shared.integer(forKey: "pinnedVerseNumber")
        let text = shared.string(forKey: "pinnedVerseText") ?? ""
        guard chapter > 0, verse > 0, !text.isEmpty else { return nil }
        return HomeVerseRef(bookName: book, chapterNumber: chapter, verseNumber: verse, verseText: text)
    }

    /// One favorite per day, so the verse stays put through a session.
    private var favoriteVerse: HomeVerseRef? {
        guard !favorites.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        let favorite = favorites[day % favorites.count]
        return HomeVerseRef(
            bookName: favorite.bookName,
            chapterNumber: favorite.chapterNumber,
            verseNumber: favorite.verseNumber,
            verseText: favorite.verseText
        )
    }

    private func verse(for source: PrayerVerseSource) -> HomeVerseRef? {
        switch source {
        case .verseOfDay: verseOfDay
        case .pinned: pinnedVerse
        case .favorite: favoriteVerse
        }
    }

    var body: some View {
        let shown = verse(for: source) ?? verseOfDay

        if let shown, !shown.verseText.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(shown.bookName) \(shown.chapterNumber):\(shown.verseNumber)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(tint)

                    Spacer()

                    Menu {
                        Picker("Verse", selection: $sourceRaw) {
                            ForEach(PrayerVerseSource.allCases) { option in
                                Label(option.title, systemImage: option.systemImage)
                                    .tag(option.rawValue)
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Choose verse")
                }

                Text("“\(shown.verseText)”")
                    .font(.callout.italic())
                    .foregroundStyle(.primary)
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.08))
            }
            .accessibilityElement(children: .contain)
        }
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
    UserDefaults.standard.set(PrayerTimerKind.prayer.rawValue, forKey: PrayerTimerKind.preferenceKey)
    UserDefaults.standard.set(7, forKey: PrayerTimerController.lastMinutesKey)

    return ScrollView {
        PrayerTimerCard(
            isTimerRunning: false,
            isPaused: false,
            remainingSeconds: 0,
            totalSeconds: 0,
            formattedTime: { TimeFormatters.compactClock($0) },
            verseOfDay: nil,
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

#Preview("Running") {
    ScrollView {
        PrayerTimerCard(
            isTimerRunning: true,
            isPaused: false,
            remainingSeconds: 438,
            totalSeconds: 600,
            formattedTime: { TimeFormatters.compactClock($0) },
            verseOfDay: nil,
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
    UserDefaults.standard.set(PrayerTimerKind.prayer.rawValue, forKey: PrayerTimerKind.preferenceKey)
    return ScrollView {
        PrayerTimerCard(
            isTimerRunning: false,
            isPaused: false,
            remainingSeconds: 0,
            totalSeconds: 0,
            formattedTime: { TimeFormatters.compactClock($0) },
            verseOfDay: nil,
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
            verseOfDay: nil,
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
