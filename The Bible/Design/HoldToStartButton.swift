import SwiftUI
import UIKit

/// A button that starts only after being held. Water rises through the button over
/// `holdDuration` while ripples spread from the touch point. Once it's full, the button is armed
/// and says to release: letting go then sends one larger ripple out of the button and runs
/// `action`. Letting go before it's full, or sliding off, drains the water and does nothing.
///
/// To scale it back to just the rising water, set `showsRipples` to false.
///
/// VoiceOver, Switch Control, and Voice Control activate it with a single tap, since holding
/// isn't possible with them. With Reduce Motion on, the water rises flat, without waves or ripples.
struct HoldToStartButton: View {
    let title: String
    /// What the button says once the water is full and letting go will start.
    var releaseTitle = "Release to Start"
    var tint: Color = .indigo
    /// How long the water takes to fill.
    var holdDuration: TimeInterval = 1.0
    var showsRipples = true
    /// Runs as soon as a completed hold is released, before the finishing ripple's action,
    /// with where the finger lifted.
    var onCompletion: (HoldRelease) -> Void = { _ in }
    /// What's felt when a completed hold is released.
    var completionHaptic: CompletionHaptic = .success
    /// How long the completed state remains visible before running `action`.
    var completionDelay: TimeInterval = 0.45
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// When the current hold began; nil when not held.
    @State private var holdStart: Date?
    /// Where an early release left the water, so it can drain from there.
    @State private var drain: (from: Double, start: Date)?
    /// Where and when the finishing ripple left.
    @State private var completion: (origin: CGPoint?, start: Date)?
    @State private var touchPoint: CGPoint?
    /// The finger's position in its window, and the window, for `onCompletion`.
    @State private var windowLocation: CGPoint?
    @State private var touchWindow: UIWindow?
    @State private var hasStarted = false
    /// The water is full, so letting go starts.
    @State private var isArmed = false
    @State private var size: CGSize = .zero
    // Run-loop timers in the common modes, so they keep firing while a finger is down.
    @State private var tickTimer: Timer?
    @State private var holdTimer: Timer?
    @State private var launchTimer: Timer?
    @State private var drainTimer: Timer?

    private let drainDuration: TimeInterval = 0.35
    private let completionDuration: TimeInterval = 0.7
    private let rippleSpacing: TimeInterval = 0.5
    private let rippleLifetime: TimeInterval = 1.6
    private let cornerRadius = AppDesignMetrics.cardCornerRadius

    private var isAnimating: Bool { holdStart != nil || drain != nil || completion != nil }

    var body: some View {
        TimelineView(.animation(paused: !isAnimating)) { context in
            let now = context.date
            Text(isArmed ? releaseTitle : title)
                .font(.headline.bold())
                .contentTransition(.opacity)
                .animation(.easeInOut(duration: 0.15), value: isArmed)
            .foregroundStyle(.white)
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background {
                Canvas { graphics, size in
                    draw(into: &graphics, size: size, now: now)
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .allowsHitTesting(false)
            }
            .glassEffect(
                .regular.tint((isEnabled ? tint : .gray).opacity(holdStart != nil ? 0.8 : 1.0)),
                in: .rect(cornerRadius: cornerRadius)
            )
        }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .scaleEffect(holdStart != nil && !hasStarted ? 0.98 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: holdStart != nil)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // A UIKit recognizer that begins the instant a finger lands. SwiftUI's own gestures
        // reached this button late inside the sheet.
        .overlay {
            TouchTracker(
                isEnabled: isEnabled && !hasStarted,
                onBegan: { point in
                    touchPoint = point
                    beginHold()
                },
                onMoved: { point in
                    guard holdStart != nil else { return }
                    // The finger slid off the button.
                    if isOutside(point) {
                        cancelHold()
                    } else {
                        // The ripples follow the finger, so the last one leaves where it lifts.
                        touchPoint = point
                    }
                },
                onEnded: { finished in
                    defer {
                        touchPoint = nil
                        windowLocation = nil
                        touchWindow = nil
                    }
                    guard !hasStarted, holdStart != nil else { return }
                    // Lifting a full button starts; anything else, including a touch the system
                    // took over, abandons the hold.
                    if finished, isArmed { complete() } else { cancelHold() }
                },
                onLocated: { location, window in
                    windowLocation = location
                    touchWindow = window
                }
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold until full, then release. With VoiceOver, double-tap.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard isEnabled, !hasStarted else { return }
            hasStarted = true
            action()
        }
        .onDisappear { invalidateTimers() }
    }

    // MARK: - Hold

    private func beginHold() {
        guard isEnabled, !hasStarted else { return }
        invalidateTimers()
        drain = nil
        isArmed = false
        let start = Date()
        holdStart = start
        Haptics.selection()
        // Full after `holdDuration` of continuous touch; the person then chooses when to release.
        holdTimer = commonModeTimer(holdDuration, repeats: false) { arm() }
        // A soft tick that grows stronger as the water rises.
        let generator = UIImpactFeedbackGenerator(style: .soft)
        let duration = holdDuration
        tickTimer = commonModeTimer(0.11, repeats: true) {
            let progress = min(1, Date().timeIntervalSince(start) / duration)
            generator.impactOccurred(intensity: 0.2 + 0.6 * progress)
        }
    }

    private func cancelHold() {
        tickTimer?.invalidate()
        holdTimer?.invalidate()
        let now = Date()
        // Drain from wherever the water had reached.
        let from = level(at: now)
        holdStart = nil
        isArmed = false
        guard from > 0 else { return }
        drain = (from, now)
        drainTimer = commonModeTimer(drainDuration, repeats: false) {
            // A new hold may have started in the meantime.
            if holdStart == nil { drain = nil }
        }
    }

    /// The water is full: tell the person, by feel and by the title, that letting go starts.
    private func arm() {
        guard holdStart != nil, !hasStarted else { return }
        isArmed = true
        tickTimer?.invalidate()
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    private func complete() {
        guard isEnabled, !hasStarted else { return }
        hasStarted = true
        tickTimer?.invalidate()
        holdTimer?.invalidate()
        completion = (touchPoint, Date())
        switch completionHaptic {
        case .success: Haptics.success()
        case .waterDrop: playWaterDrop()
        }
        onCompletion(HoldRelease(location: windowLocation, window: touchWindow))
        // Let the finishing ripple play before the sheet closes.
        launchTimer = commonModeTimer(completionDelay, repeats: false) { action() }
    }

    private func invalidateTimers() {
        [tickTimer, holdTimer, launchTimer, drainTimer].forEach { $0?.invalidate() }
    }

    /// A stone landing in water: one soft tap, then fainter ones as the first rings spread.
    private func playWaterDrop() {
        let generator = UIImpactFeedbackGenerator(style: .soft)
        generator.impactOccurred(intensity: 1.0)
        for (index, intensity) in [0.5, 0.28, 0.14].enumerated() {
            _ = commonModeTimer(0.22 * Double(index + 1), repeats: false) {
                generator.impactOccurred(intensity: intensity)
            }
        }
    }

    /// Whether a point is well off the button, so the hold counts as abandoned.
    private func isOutside(_ point: CGPoint) -> Bool {
        let slop: CGFloat = 40
        return point.x < -slop || point.y < -slop || point.x > size.width + slop || point.y > size.height + slop
    }

    /// How full the button is, from 0 to 1.
    private func level(at now: Date) -> Double {
        if completion != nil { return 1 }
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

    private func draw(into graphics: inout GraphicsContext, size: CGSize, now: Date) {
        let level = level(at: now)
        guard level > 0 else { return }
        let time = now.timeIntervalSinceReferenceDate

        // Two waves, the back one slower and fainter, so the surface looks like moving water.
        drawWave(into: &graphics, size: size, level: level, time: time, speed: 2.2, phase: 0, opacity: 0.16)
        drawWave(into: &graphics, size: size, level: level, time: time, speed: 3.4, phase: 1.7, opacity: 0.2)

        guard showsRipples, !reduceMotion else { return }

        if let holdStart, completion == nil {
            let origin = touchPoint ?? CGPoint(x: size.width / 2, y: size.height / 2)
            let elapsed = now.timeIntervalSince(holdStart)
            let maxRadius = size.width * 0.45
            // A new ring leaves the finger every `rippleSpacing`, each fading as it spreads.
            for index in 0..<Int(rippleLifetime / rippleSpacing) + 1 {
                let age = elapsed - Double(index) * rippleSpacing
                guard age > 0 else { continue }
                let progress = age.truncatingRemainder(dividingBy: rippleLifetime) / rippleLifetime
                strokeRing(into: &graphics, center: origin, radius: progress * maxRadius, width: 2, opacity: (1 - progress) * 0.35)
            }
        }

        if let completion {
            let origin = completion.origin ?? CGPoint(x: size.width / 2, y: size.height / 2)
            let progress = min(1, now.timeIntervalSince(completion.start) / completionDuration)
            // Far enough to leave the button from the corner farthest from the touch.
            let reach = hypot(max(origin.x, size.width - origin.x), max(origin.y, size.height - origin.y))
            let eased = 1 - pow(1 - progress, 3)
            strokeRing(into: &graphics, center: origin, radius: eased * reach, width: 4 - 2 * progress, opacity: (1 - progress) * 0.6)
        }
    }

    private func drawWave(into graphics: inout GraphicsContext, size: CGSize, level: Double, time: Double, speed: Double, phase: Double, opacity: Double) {
        // With Reduce Motion the water rises flat.
        let amplitude: Double = reduceMotion ? 0 : 4
        // The surface travels from below the bottom to above the top, so a full button is solid.
        let baseline = (size.height + 2 * amplitude) * (1 - level) - amplitude
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        var x: Double = 0
        while x <= size.width {
            let y = baseline + amplitude * sin(x / size.width * 2 * .pi * 1.5 + time * speed + phase)
            path.addLine(to: CGPoint(x: x, y: y))
            x += 4
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        graphics.fill(path, with: .color(.white.opacity(opacity)))
    }

    private func strokeRing(into graphics: inout GraphicsContext, center: CGPoint, radius: Double, width: Double, opacity: Double) {
        guard radius > 0, opacity > 0 else { return }
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        graphics.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)), lineWidth: width)
    }
}

/// A timer in the run loop's common modes, which still fires while a finger is down.
func commonModeTimer(_ interval: TimeInterval, repeats: Bool, _ fire: @escaping @MainActor () -> Void) -> Timer {
    let timer = Timer(timeInterval: interval, repeats: repeats) { _ in
        MainActor.assumeIsolated { fire() }
    }
    RunLoop.main.add(timer, forMode: .common)
    return timer
}

/// Reports a finger landing, moving, and lifting, with no delay before the first.
/// Where a completed hold was released: the point in its window's coordinates, and the window.
struct HoldRelease {
    let location: CGPoint?
    let window: UIWindow?
}

/// What a completed hold feels like.
enum CompletionHaptic {
    /// The standard success haptic.
    case success
    /// A stone landing in water.
    case waterDrop
}

struct TouchTracker: UIViewRepresentable {
    var isEnabled: Bool
    var onBegan: (CGPoint) -> Void
    var onMoved: (CGPoint) -> Void
    /// `true` when the finger lifted, `false` when the touch was cancelled.
    var onEnded: (Bool) -> Void
    /// The finger's position in its window, and the window, reported before each of the above.
    var onLocated: ((CGPoint, UIWindow?) -> Void)? = nil

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let recognizer = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handle(_:)))
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        view.addGestureRecognizer(recognizer)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
        view.gestureRecognizers?.forEach { $0.isEnabled = isEnabled }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject {
        var parent: TouchTracker
        init(_ parent: TouchTracker) { self.parent = parent }

        @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
            let point = recognizer.location(in: recognizer.view)
            parent.onLocated?(recognizer.location(in: nil), recognizer.view?.window)
            switch recognizer.state {
            case .began: parent.onBegan(point)
            case .changed: parent.onMoved(point)
            case .ended: parent.onEnded(true)
            case .cancelled, .failed: parent.onEnded(false)
            default: break
            }
        }
    }
}

#Preview {
    HoldToStartButton(title: "Hold to Start Praying") {}
        .padding()
}
