import SwiftUI
import UIKit

/// A button that starts only after being held. Water rises through the button over
/// `holdDuration` while ripples spread from the touch point; when it's full, one larger ripple
/// leaves the button and then `action` runs. Letting go early drains the water and does nothing.
///
/// To scale it back to just the rising water, set `showsRipples` to false.
///
/// VoiceOver, Switch Control, and Voice Control activate it with a single tap, since holding
/// isn't possible with them. With Reduce Motion on, the water rises flat, without waves or ripples.
struct HoldToStartButton: View {
    let title: String
    var tint: Color = .indigo
    var holdDuration: TimeInterval = 1.0
    var showsRipples = true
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
    @State private var hasStarted = false
    @State private var hapticsTask: Task<Void, Never>?

    private let drainDuration: TimeInterval = 0.35
    private let completionDuration: TimeInterval = 0.7
    /// How long the finishing ripple plays before the action runs, so it's seen.
    private let completionDelay: TimeInterval = 0.45
    private let rippleSpacing: TimeInterval = 0.5
    private let rippleLifetime: TimeInterval = 1.6
    private let cornerRadius = AppDesignMetrics.cardCornerRadius

    private var isAnimating: Bool { holdStart != nil || drain != nil || completion != nil }

    var body: some View {
        TimelineView(.animation(paused: !isAnimating)) { context in
            let now = context.date
            HStack(spacing: 10) {
                ring(level: level(at: now))
                Text(title)
                    .font(.headline.bold())
            }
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
                .regular
                    .tint((isEnabled ? tint : .gray).opacity(holdStart != nil ? 0.8 : 1.0))
                    .interactive(isEnabled),
                in: .rect(cornerRadius: cornerRadius)
            )
        }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .scaleEffect(holdStart != nil && !hasStarted ? 0.98 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.8), value: holdStart != nil)
        // Only to learn where the finger landed; the long press decides when to start.
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    if touchPoint == nil { touchPoint = value.startLocation }
                }
                .onEnded { _ in touchPoint = nil }
        )
        .onLongPressGesture(minimumDuration: holdDuration, maximumDistance: 40) {
            complete()
        } onPressingChanged: { pressing in
            guard isEnabled, !hasStarted else { return }
            pressing ? beginHold() : cancelHold()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityHint("Press and hold, or double-tap with VoiceOver")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard isEnabled, !hasStarted else { return }
            hasStarted = true
            action()
        }
        .onDisappear { hapticsTask?.cancel() }
    }

    // MARK: - Hold

    private func beginHold() {
        drain = nil
        holdStart = Date()
        Haptics.selection()
        // A soft tick that grows stronger as the water rises.
        hapticsTask?.cancel()
        hapticsTask = Task { @MainActor in
            let generator = UIImpactFeedbackGenerator(style: .soft)
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(110))
                guard !Task.isCancelled, let start = holdStart else { return }
                let progress = min(1, Date().timeIntervalSince(start) / holdDuration)
                generator.impactOccurred(intensity: 0.2 + 0.6 * progress)
            }
        }
    }

    private func cancelHold() {
        hapticsTask?.cancel()
        let now = Date()
        // Drain from wherever the water had reached.
        let from = level(at: now)
        holdStart = nil
        guard from > 0 else { return }
        drain = (from, now)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(drainDuration))
            // A new hold may have started in the meantime.
            if holdStart == nil { drain = nil }
        }
    }

    private func complete() {
        guard isEnabled, !hasStarted else { return }
        hasStarted = true
        hapticsTask?.cancel()
        completion = (touchPoint, Date())
        Haptics.success()
        // Let the finishing ripple play before the sheet closes.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(completionDelay))
            action()
        }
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

    /// A track with the fill drawn over it, starting at the top.
    private func ring(level: Double) -> some View {
        ZStack {
            Circle().stroke(.white.opacity(0.3), lineWidth: 3)
            Circle()
                .trim(from: 0, to: level)
                .stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 22, height: 22)
    }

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

#Preview {
    HoldToStartButton(title: "Hold to Start Praying") {}
        .padding()
}
