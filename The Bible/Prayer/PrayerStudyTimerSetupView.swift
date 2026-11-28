import SwiftData
import SwiftUI

struct PrayerStudyTimerSetupView: View {
    @Environment(\.dismiss) private var dismiss
    /// Offers the Prayer/Study choice; off when starting from the Prayer List.
    var allowsStudy = true
    /// Called with the minutes chosen, or nil to pray without a timer. The "Pray through"
    /// choice is saved first, so the caller can start the session from it.
    let onStart: (Int?) -> Void

    @State private var selectedMinutes: Int = 15
    @State private var showsTimerSettings = false
    @State private var selection = PrayThroughSelection.saved
    @State private var usesTimer = true
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false
    @AppStorage(PrayerTimerController.lastMinutesKey) private var lastMinutes: Int = 0
    @AppStorage(PrayerTimerKind.preferenceKey) private var kindRaw = PrayerTimerKind.prayer.rawValue
    @Query(filter: #Predicate<PrayerRequest> { $0.answeredAt == nil }) private var activeRequests: [PrayerRequest]

    private var kind: PrayerTimerKind {
        allowsStudy ? (PrayerTimerKind(rawValue: kindRaw) ?? .prayer) : .prayer
    }

    /// Whether Start opens the prayer screen.
    private var isGuided: Bool {
        kind == .prayer && selection.mode != .timerOnly && !activeRequests.isEmpty
    }

    private var showsDuration: Bool { !isGuided || usesTimer }

    var body: some View {
        ScrollView {
            VStack(alignment: .center, spacing: 20) {
                Text(allowsStudy ? "Prayer & Study Timer" : "Start Praying")
                    .font(.title2)
                    .bold()

                if allowsStudy {
                    Picker("Timer type", selection: $kindRaw) {
                        ForEach(PrayerTimerKind.allCases) { kind in
                            Text(kind.title).tag(kind.rawValue)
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

                if kind == .prayer {
                    PrayThroughPicker(selection: $selection, allowsTimerOnly: allowsStudy)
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

                Button {
                    if kind == .prayer {
                        PrayThroughSelection.saved = selection
                    }
                    onStart(showsDuration ? selectedMinutes : nil)
                    dismiss()
                } label: {
                    HStack {
                        Spacer()
                        Text(isGuided ? "Start Praying" : "Start Timer")
                            .font(.headline)
                            .bold()
                        Spacer()
                    }
                }
                .buttonStyle(GameProminentButtonStyle(tint: .blue))
                .controlSize(.large)
                .accessibilityIdentifier("prayerTimerSetupStartButton")
            }
            .padding()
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
            // Start from the duration used last time.
            if (1...120).contains(lastMinutes) {
                selectedMinutes = lastMinutes
            }
            // From the Prayer List, "Just timer" isn't offered.
            if !allowsStudy, selection.mode == .timerOnly {
                selection.mode = .suggested
            }
        }
    }
}
