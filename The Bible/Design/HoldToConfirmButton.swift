import SwiftUI
import UIKit

/// A button for actions that can't be undone: the person holds it while flames rise through it,
/// and the action runs the moment it's full. Letting go early, or sliding off, lets the fire die
/// back down and does nothing.
///
/// Holding isn't possible with VoiceOver, Switch Control, or Voice Control, and a single tap
/// must never be enough to erase something, so those call `onAssistiveActivate` instead. It
/// should ask for an ordinary confirmation. With Reduce Motion on, the fill rises flat, with no
/// flicker or embers.
struct HoldToConfirmButton: View {
    let title: String
    /// What it says while being held.
    var holdingTitle = "Keep Holding…"
    var holdDuration: TimeInterval = 3
    let onConfirm: () -> Void
    let onAssistiveActivate: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var holdStart: Date?
    @State private var drain: (from: Double, start: Date)?
    @State private var hasConfirmed = false
    @State private var size: CGSize = .zero
    @State private var tickTimer: Timer?
    @State private var holdTimer: Timer?
    @State private var confirmTimer: Timer?
    @State private var drainTimer: Timer?

    private let drainDuration: TimeInterval = 0.5
    /// A beat at full flame before the action runs, so the fire is seen at its height.
    private let confirmDelay: TimeInterval = 0.25
    private let cornerRadius = AppDesignMetrics.cardCornerRadius

    private var isAnimating: Bool { holdStart != nil || drain != nil || hasConfirmed }

    var body: some View {
        TimelineView(.animation(paused: !isAnimating)) { context in
            let now = context.date
            Text(holdStart != nil || hasConfirmed ? holdingTitle : title)
                .font(.headline.bold())
                .foregroundStyle(.white)
                // The flames can be bright behind the text.
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                .padding(.vertical, 12)
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity)
                .background {
                    Canvas { graphics, size in
                        drawFire(into: &graphics, size: size, now: now)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    .allowsHitTesting(false)
                }
                .glassEffect(
                    .regular.tint((isEnabled ? Color.red : .gray).opacity(0.85)),
                    in: .rect(cornerRadius: cornerRadius)
                )
        }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .scaleEffect(holdStart != nil && !hasConfirmed ? 0.98 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: holdStart != nil)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .overlay {
            TouchTracker(
                isEnabled: isEnabled && !hasConfirmed,
                onBegan: { _ in beginHold() },
                onMoved: { point in
                    if holdStart != nil, isOutside(point) { cancelHold() }
                },
                onEnded: { _ in
                    if !hasConfirmed, holdStart != nil { cancelHold() }
                }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold for \(Int(holdDuration)) seconds. With VoiceOver, double-tap to open a confirmation.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard isEnabled, !hasConfirmed else { return }
            onAssistiveActivate()
        }
        .onDisappear { [tickTimer, holdTimer, confirmTimer, drainTimer].forEach { $0?.invalidate() } }
    }

    // MARK: - Hold

    private func beginHold() {
        guard isEnabled, !hasConfirmed else { return }
        [tickTimer, holdTimer, drainTimer].forEach { $0?.invalidate() }
        drain = nil
        let start = Date()
        holdStart = start
        Haptics.selection()
        holdTimer = commonModeTimer(holdDuration, repeats: false) { complete() }
        // Ticks that build as the fire grows.
        let generator = UIImpactFeedbackGenerator(style: .rigid)
        let duration = holdDuration
        tickTimer = commonModeTimer(0.09, repeats: true) {
            let progress = min(1, Date().timeIntervalSince(start) / duration)
            generator.impactOccurred(intensity: 0.15 + 0.85 * progress * progress)
        }
    }

    private func cancelHold() {
        tickTimer?.invalidate()
        holdTimer?.invalidate()
        let now = Date()
        let from = level(at: now)
        holdStart = nil
        guard from > 0 else { return }
        drain = (from, now)
        drainTimer = commonModeTimer(drainDuration, repeats: false) {
            if holdStart == nil { drain = nil }
        }
    }

    private func complete() {
        guard isEnabled, !hasConfirmed else { return }
        hasConfirmed = true
        tickTimer?.invalidate()
        holdTimer?.invalidate()
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        confirmTimer = commonModeTimer(confirmDelay, repeats: false) { onConfirm() }
    }

    private func isOutside(_ point: CGPoint) -> Bool {
        let slop: CGFloat = 40
        return point.x < -slop || point.y < -slop || point.x > size.width + slop || point.y > size.height + slop
    }

    /// How full the button is, from 0 to 1.
    private func level(at now: Date) -> Double {
        if hasConfirmed { return 1 }
        if let holdStart {
            return min(1, max(0, now.timeIntervalSince(holdStart) / holdDuration))
        }
        if let drain {
            let t = min(1, now.timeIntervalSince(drain.start) / drainDuration)
            return drain.from * (1 - t)
        }
        return 0
    }

    // MARK: - Drawing

    private static let deepRed = Color(red: 0.62, green: 0.05, blue: 0.04)
    private static let flameOrange = Color(red: 0.95, green: 0.30, blue: 0.05)
    private static let flameTip = Color(red: 1.0, green: 0.72, blue: 0.2)

    private func drawFire(into graphics: inout GraphicsContext, size: CGSize, now: Date) {
        let level = level(at: now)
        guard level > 0 else { return }
        let time = now.timeIntervalSinceReferenceDate
        let amplitude: Double = reduceMotion ? 0 : 10
        // From below the bottom to above the top, so a full button is solid fire.
        let baseline = (size.height + 2 * amplitude) * (1 - level) - amplitude
        let top = min(baseline - amplitude, size.height - 8)

        // A fainter back row of flames behind the front one gives the fire some depth.
        let back = flames(size: size, baseline: baseline, amplitude: amplitude, time: time, frequency: 4.5, speed: 4.6, phase: 0, height: 1.0)
        graphics.fill(back, with: .color(Self.flameOrange.opacity(0.55)))

        let front = flames(size: size, baseline: baseline, amplitude: amplitude, time: time, frequency: 6.5, speed: 7.4, phase: 2.1, height: 0.75)
        graphics.fill(
            front,
            with: .linearGradient(
                Gradient(colors: [Self.deepRed, Self.flameOrange, Self.flameTip]),
                startPoint: CGPoint(x: 0, y: size.height),
                endPoint: CGPoint(x: 0, y: top)
            )
        )

        guard !reduceMotion, level > 0.08 else { return }
        drawEmbers(into: &graphics, size: size, baseline: baseline, time: time)
    }

    /// A row of pointed flames along the top of the fire, flickering as they scroll.
    private func flames(size: CGSize, baseline: Double, amplitude: Double, time: Double, frequency: Double, speed: Double, phase: Double, height: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        var x: Double = 0
        while x <= size.width {
            let angle = x / size.width * 2 * .pi * frequency + time * speed + phase
            // 1 - |sin| comes to a point at the top, like a flame tip.
            let tongue = 1 - abs(sin(angle))
            // Each flame stands a different height, and they change.
            let flicker = 0.6 + 0.4 * sin(x / size.width * 7 + time * 1.7 + phase)
            path.addLine(to: CGPoint(x: x, y: baseline - amplitude * height * tongue * flicker))
            x += 3
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    /// Sparks that lift off the fire and fade.
    private func drawEmbers(into graphics: inout GraphicsContext, size: CGSize, baseline: Double, time: Double) {
        func fraction(_ value: Double) -> Double { value - value.rounded(.down) }
        for index in 0..<14 {
            let seed = Double(index)
            let cycle = 1.3 + fraction(seed * 0.37) * 1.0
            let life = fraction((time + seed * 0.53) / cycle)
            let x = fraction(seed * 0.618 + 0.13) * size.width + sin(time * 2 + seed) * 4
            let y = baseline - 4 - life * 34
            let radius = (1.2 + fraction(seed * 0.71) * 1.6) * (1 - life * 0.5)
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            graphics.fill(Path(ellipseIn: rect), with: .color(Self.flameTip.opacity((1 - life) * 0.9)))
        }
    }
}

/// The screen that asks for a hold before something that can't be undone: what will be lost,
/// then the fire button. With assistive technology, the button opens a confirmation instead.
struct HoldToConfirmSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let message: String
    /// The button's title, such as "Hold to Reset".
    let buttonTitle: String
    /// The destructive choice in the confirmation shown with assistive technology.
    let confirmTitle: String
    var holdDuration: TimeInterval = 3
    /// Shown above the hold button, such as a way to save a backup first.
    var accessory: AnyView? = nil
    let onConfirm: () -> Void

    @State private var showsAssistiveConfirmation = false

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "flame.fill")
                .font(.system(size: 44))
                .foregroundStyle(.red)
                .accessibilityHidden(true)
                .padding(.top, 8)
            Text(title)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Spacer(minLength: 8)
            if let accessory {
                accessory
            }
            HoldToConfirmButton(
                title: buttonTitle,
                holdDuration: holdDuration,
                onConfirm: confirm,
                onAssistiveActivate: { showsAssistiveConfirmation = true }
            )
            Text("Hold for \(Int(holdDuration)) seconds. This can't be undone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Cancel") { dismiss() }
                .padding(.top, 4)
        }
        .padding(24)
        // Room for the accessory without crowding the hold button.
        .presentationDetents(accessory == nil ? [.medium] : [.large])
        .presentationDragIndicator(.visible)
        .confirmationDialog(title, isPresented: $showsAssistiveConfirmation, titleVisibility: .visible) {
            Button(confirmTitle, role: .destructive, action: confirm)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This can't be undone.")
        }
    }

    private func confirm() {
        dismiss()
        onConfirm()
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            HoldToConfirmSheet(
                title: "Reset All Game Stats?",
                message: "All-time counters, daily activity, streaks, and accuracy trends will be removed.",
                buttonTitle: "Hold to Reset",
                confirmTitle: "Reset Game Stats"
            ) {}
        }
}
