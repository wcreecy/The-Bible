import SwiftData
import SwiftUI

/// The timer card's ••• sheet: a custom duration, and for Guided, what to pray through. It
/// opens in the card's mode and shares the card's Prayer | Guided | Study choice.
struct PrayerStudyTimerSetupView: View {
    @Environment(\.dismiss) private var dismiss
    /// Locks the sheet to one mode and hides the picker, such as Guided from the Prayer List.
    var fixedMode: PrayerTimerMode?
    /// Called with what was chosen. The "Pray through" choice is saved first, so the caller
    /// can start the session from it.
    let onStart: (PrayerSetupChoice) -> Void

    @State private var selectedMinutes: Int = 15
    @State private var showsTimerSettings = false
    @State private var selection = PrayThroughSelection.saved
    @State private var usesTimer = false
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false
    @AppStorage(PrayerTimerController.lastMinutesKey) private var lastMinutes: Int = 0
    @AppStorage(PrayerTimerKind.preferenceKey) private var kindRaw = PrayerTimerKind.prayer.rawValue
    @AppStorage(AppStorageKey.guidedPrayerPresets) private var guidedPresets = true
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]

    private var offersGuided: Bool { !activeTopics.isEmpty }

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
    private var isGuided: Bool { mode == .guided && offersGuided }

    private var showsDuration: Bool { !isGuided || usesTimer }

    private var chosenTopicCount: Int {
        PrayerSessionBuilder.topics(for: selection, from: activeTopics).count
    }

    private var title: String {
        if fixedMode == .guided { return "Start Praying" }
        return "\(mode.title) Timer"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .center, spacing: 20) {
                Text(title)
                    .font(.title2)
                    .bold()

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
                    PrayThroughPicker(selection: $selection, allowsTimerOnly: false, showsEstimatedTime: usesTimer)
                }

                if isGuided {
                    Toggle(isOn: $usesTimer.animation()) {
                        Label("Use a Timer", systemImage: "timer")
                    }
                }

                if showsDuration {
                    VStack(spacing: 16) {
                        Text("Duration")
                            .font(.headline)

                        Picker("Minutes", selection: $selectedMinutes) {
                            ForEach(1...120, id: \.self) { m in
                                Text("\(m) minute\(m == 1 ? "" : "s")").tag(m)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 160)

                        Text("Selected: \(selectedMinutes) minute\(selectedMinutes == 1 ? "" : "s")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Button(action: start) {
                    HStack {
                        Spacer()
                        if isGuided {
                            Text(chosenTopicCount == 1 ? "Start Praying · 1 Topic" : "Start Praying · \(chosenTopicCount) Topics")
                                .font(.headline.bold())
                        } else {
                            Text("Start Timer")
                                .font(.headline.bold())
                        }
                        Spacer()
                    }
                }
                .buttonStyle(GameProminentButtonStyle(tint: .indigo))
                .controlSize(.large)
                .accessibilityIdentifier("prayerTimerSetupStartButton")
            }
            .padding()
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .padding(10)
                    .background(.quaternary, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .padding()
        }
        .animation(.snappy, value: mode)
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
            // Start from the duration used last time.
            if (1...120).contains(lastMinutes) {
                selectedMinutes = lastMinutes
            }
            // "Just Timer" is now the Prayer mode, so Guided always prays through something.
            if selection.mode == .timerOnly {
                selection.mode = .suggested
            }
        }
    }

    private func start() {
        if isGuided {
            PrayThroughSelection.saved = selection
        }
        onStart(PrayerSetupChoice(minutes: showsDuration ? selectedMinutes : nil, isGuided: isGuided))
        dismiss()
    }
}
