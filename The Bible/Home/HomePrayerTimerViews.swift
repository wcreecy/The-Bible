import SwiftData
import SwiftUI
import UIKit

// Home's Prayer card, the banner shown while a timer runs, its detail sheet,
// and the alert when it finishes.

/// Keeps the timer's one-second observation scoped to this card instead of Home's full body.
struct HomePrayerTimerCard: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]
    private var sessions: PrayerSessionPresenter { .shared }
    @State private var guidedReview: GuidedPrayerReviewRequest?

    /// A guided session was closed while its timer kept running.
    private var canReturnToPrayer: Bool {
        timerController.isRunning && timerController.kind == .prayer && sessions.resumableSession != nil
    }

    let timerController: PrayerTimerController
    let onOpenSetup: () -> Void
    let onOpenPrayerList: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            timerCard
        }
        .sheet(item: $guidedReview, onDismiss: {
            PrayerSessionPresenter.shared.presentQueued()
        }) { request in
            PrayerTimerSetupView(fixedMode: .guided, initialMinutes: request.minutes) { choice in
                PrayerSessionLauncher.startFromSetup(choice, context: modelContext)
            }
            .presentationDetents([.large])
        }
    }

    // Built apart from `body`, with each action a named method, so the card's long list of
    // arguments type-checks quickly.
    private var timerCard: PrayerTimerCard {
        PrayerTimerCard(
            isTimerRunning: timerController.isRunning,
            isPaused: timerController.isPaused,
            remainingSeconds: timerController.remainingSeconds,
            totalSeconds: timerController.totalSeconds,
            formattedTime: { TimeFormatters.compactClock($0) },
            canUndoStop: timerController.undoableStop != nil,
            runningKind: timerController.kind,
            verseReference: timerController.verseReference,
            onOpenSetup: onOpenSetup,
            onStartPreset: startPreset,
            onTogglePause: { timerController.togglePause() },
            onAddOne: { timerController.addOne() },
            onAddFive: { timerController.addFive() },
            onStop: { timerController.stop() },
            onUndoStop: { timerController.undoStop() },
            onOpenPrayerList: onOpenPrayerList,
            onBeginGuided: beginGuided,
            onReviewGuided: reviewGuided,
            onReturnToPrayer: canReturnToPrayer ? { returnToPrayer() } : nil,
            onOpenTimer: openTimer,
            usesHomeLayout: true,
            onStartPlainTimer: startPlainTimer
        )
    }

    /// Presets open the prayer screen when the card's "Guided prayer" switch is on.
    private func startPreset(minutes: Int) {
        PrayerSessionLauncher.startPreset(minutes: minutes, context: modelContext)
    }

    private func startPlainTimer(minutes: Int) {
        Haptics.selection()
        PrayerSessionLauncher.startPlainTimer(minutes: minutes, context: modelContext)
    }

    private func beginGuided() {
        // With nothing to pray for today, setup offers the starter prayer.
        if !PrayerSessionLauncher.beginRemembered(context: modelContext) {
            guidedReview = GuidedPrayerReviewRequest(minutes: nil)
        }
    }

    private func reviewGuided(minutes: Int?) {
        guidedReview = GuidedPrayerReviewRequest(minutes: minutes)
    }

    private func returnToPrayer() {
        PrayerSessionPresenter.shared.returnToSession()
    }

    /// The banner above every screen shows the running timer; the card stays compact.
    private func openTimer() {
        Haptics.selection()
        PrayerTimerBannerState.shared.showsTimer = true
    }
}

private struct GuidedPrayerReviewRequest: Identifiable {
    let id = UUID()
    var minutes: Int?
}

/// The app-wide timer banner's state: whether its full timer sheet is open.
@MainActor
@Observable
final class PrayerTimerBannerState {
    static let shared = PrayerTimerBannerState()

    var showsTimer = false

    private init() {}
}

/// The running timer's banner, above every tab. Tapping it opens the full timer.
struct AppPrayerTimerBanner: View {
    let isWide: Bool

    private var timer: PrayerTimerController { .shared }

    var body: some View {
        if timer.isRunning {
            ActivePrayerTimerBanner(
                kind: timer.kind,
                isPaused: timer.isPaused,
                remainingSeconds: timer.remainingSeconds
            ) {
                Haptics.selection()
                PrayerTimerBannerState.shared.showsTimer = true
            }
            .padding(.horizontal, isWide ? 24 : 16)
            .padding(.vertical, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// Presents the full timer from the banner, the finish alert, and Undo after Stop, on whatever
/// tab is showing.
struct AppPrayerTimerPresentations: ViewModifier {
    @Bindable private var state = PrayerTimerBannerState.shared
    @State private var showsStoppedToast = false

    private var timer: PrayerTimerController { .shared }

    func body(content: Content) -> some View {
        content
            // The timer sheet closes on Stop, so Undo is offered here, over any screen.
            .appToast(
                isPresented: $showsStoppedToast,
                symbol: "stop.circle",
                text: "\(timer.kind.sessionName) stopped",
                tint: .indigo,
                actionTitle: "Undo",
                action: { timer.undoStop() }
            )
            .onChange(of: timer.undoableStop != nil) { _, canUndo in
                withAnimation(.snappy) { showsStoppedToast = canUndo }
            }
            .sheet(isPresented: $state.showsTimer, onDismiss: {
                PrayerSessionPresenter.shared.presentQueued()
            }) {
                PrayerTimerDetailSheet(timerController: .shared)
            }
            .modifier(PrayerTimerFinishedAlert(timerController: .shared))
    }
}

/// A persistent reminder for an active timer when a Dynamic Island presentation is unavailable.
struct ActivePrayerTimerBanner: View {
    let kind: PrayerTimerKind
    let isPaused: Bool
    let remainingSeconds: Int
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: isPaused ? "pause.circle.fill" : kind.systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)

                VStack(alignment: .leading, spacing: 1) {
                    Text(kind.sessionName)
                        .font(.subheadline.weight(.semibold))
                    Text(isPaused ? "Paused" : "In progress")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Text(TimeFormatters.compactClock(remainingSeconds))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText(countsDown: true))

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.indigo.opacity(0.2))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Prayer timer")
        .accessibilityValue("\(TimeFormatters.compactClock(remainingSeconds)) remaining\(isPaused ? ", paused" : "")")
        .accessibilityHint("Opens prayer timer controls")
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Gives the persistent banner a complete timer surface without changing the person's Home layout.
/// It's only for a running timer: it closes when the timer stops or finishes, rather than
/// turning into timer setup.
struct PrayerTimerDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    /// A guided session was closed while its timer kept running.
    private var canReturnToPrayer: Bool {
        timerController.isRunning && timerController.kind == .prayer
            && PrayerSessionPresenter.shared.resumableSession != nil
    }

    let timerController: PrayerTimerController
    @State private var showSetup = false
    @State private var setupMinutes: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                PrayerTimerCard(
                    isTimerRunning: timerController.isRunning,
                    isPaused: timerController.isPaused,
                    remainingSeconds: timerController.remainingSeconds,
                    totalSeconds: timerController.totalSeconds,
                    formattedTime: { TimeFormatters.compactClock($0) },
                    canUndoStop: timerController.undoableStop != nil,
                    runningKind: timerController.kind,
                    verseReference: timerController.verseReference,
                    onOpenSetup: {
                        setupMinutes = nil
                        showSetup = true
                    },
                    onStartPreset: { minutes in
                        // A prayer screen opens over the app once this sheet is gone.
                        if PrayerSessionLauncher.startPreset(minutes: minutes, context: modelContext, deferred: true) {
                            dismiss()
                        }
                    },
                    onTogglePause: { timerController.togglePause() },
                    onAddOne: { timerController.addOne() },
                    onAddFive: { timerController.addFive() },
                    onStop: { timerController.stop() },
                    onUndoStop: { timerController.undoStop() },
                    onOpenPrayerList: {
                        dismiss()
                        DispatchQueue.main.async {
                            AppRouter.shared.open(.prayerList)
                        }
                    },
                    onBeginGuided: {
                        // The prayer screen opens over the app once this sheet is gone.
                        if PrayerSessionLauncher.beginRemembered(context: modelContext, deferred: true) {
                            dismiss()
                        } else {
                            setupMinutes = nil
                            showSetup = true
                        }
                    },
                    onReviewGuided: { minutes in
                        setupMinutes = minutes
                        showSetup = true
                    },
                    onReturnToPrayer: canReturnToPrayer ? {
                        // The prayer screen opens over the app once this sheet is gone.
                        PrayerSessionPresenter.shared.returnToSession(deferred: true)
                        dismiss()
                    } : nil
                )
                .padding()
            }
            .navigationTitle(PrayerTimerKind.prayer.sessionName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        // Stopped: close, and the app offers Undo. Finished: close once its alert is dismissed,
        // so the alert isn't taken down with the sheet.
        .onChange(of: timerController.isRunning) { _, isRunning in
            if !isRunning && !timerController.showFinishedAlert { dismiss() }
        }
        .onChange(of: timerController.showFinishedAlert) { _, shows in
            if !shows && !timerController.isRunning { dismiss() }
        }
        .sheet(isPresented: $showSetup, onDismiss: {
            // Close this sheet too, so the prayer screen can open over the app.
            if PrayerSessionPresenter.shared.queuedSession != nil {
                dismiss()
            }
        }) {
            PrayerTimerSetupView(initialMinutes: setupMinutes, onStart: { choice in
                PrayerSessionLauncher.startFromSetup(choice, context: modelContext)
                showSetup = false
            })
            .presentationDetents([.medium, .large])
        }
    }
}

/// Shows the finish alert over whatever screen is on top. A SwiftUI `.alert` here, at the app's
/// root, closed any sheet or full-screen cover to make room (Verse by Verse, a game, the timer
/// sheet), so the alert is presented from the topmost view controller instead.
struct PrayerTimerFinishedAlert: ViewModifier {
    let timerController: PrayerTimerController
    @State private var alert: UIAlertController?

    func body(content: Content) -> some View {
        content
            .onChange(of: timerController.showFinishedAlert, initial: true) { _, shows in
                if shows {
                    present()
                } else {
                    // Stopped some other way, such as starting a new timer.
                    alert?.dismiss(animated: true)
                    alert = nil
                }
            }
    }

    private func present() {
        guard alert == nil, let presenter = Self.topmostViewController() else { return }
        let alert = UIAlertController(
            title: timerController.kind.finishedTitle,
            message: timerController.kind.finishedMessage,
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: String(localized: "Dismiss"), style: .cancel) { _ in
            self.alert = nil
            timerController.stopFinishAlerts()
            timerController.showFinishedAlert = false
        })
        self.alert = alert
        presenter.present(alert, animated: true)
    }

    private static func topmostViewController() -> UIViewController? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }
}
