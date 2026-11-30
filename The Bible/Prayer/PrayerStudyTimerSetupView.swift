import SwiftData
import SwiftUI

/// The timer card's ••• sheet: a custom duration, and for Guided, what to pray through. It
/// opens in the card's mode and shares the card's Prayer | Guided | Study choice.
struct PrayerStudyTimerSetupView: View {
    @Environment(\.dismiss) private var dismiss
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
                if let guided = newMode.guidedSetting {
                    guidedPresets = guided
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
        if fixedMode == .guided { return "Start Praying" }
        return "\(mode.title) Timer"
    }

    /// The line under the title.
    private var subtitle: String {
        if isGuided { return "Choose what to pray through, then begin." }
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
                HoldToStartButton(title: "Hold to Start Praying", releaseTitle: "Release to Start Praying", action: start)
                    .disabled(chosenTopicCount == 0)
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
