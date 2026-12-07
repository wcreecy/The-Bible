import SwiftUI

/// Requests to point at something on screen after navigating there: a Home card to scroll to
/// and ring, or the reader's Verse by Verse control. Set by Try It and Show Me on Explore the
/// App (and by the Verse of the Day notification); cleared by the screen that shows them.
@MainActor
@Observable
final class FeatureSpotlight {
    static let shared = FeatureSpotlight()

    /// A Home card for Home to scroll to and briefly ring.
    var homeCard: HomeCardID?
    /// Whether the reader rings the control that opens Verse by Verse.
    var ringsVerseByVerseControl = false
    /// Whether an arrow also points at it, once the ring alone hasn't been followed.
    var pointsAtVerseByVerseControl = false
    /// Whether Show Me's dim-and-grow intro plays before the ring.
    var showsVerseByVerseIntro = false
    /// Where the reader's Verse by Verse control is, in global coordinates, and its symbol,
    /// for the intro to draw over it.
    var verseByVerseControlFrame: CGRect?
    var verseByVerseControlSymbol = "ellipsis.circle"

    /// Starts Show Me for Verse by Verse: the intro, then the ring.
    func startVerseByVerseShowMe() {
        ringsVerseByVerseControl = false
        pointsAtVerseByVerseControl = false
        showsVerseByVerseIntro = true
    }

    /// Ends the reader's Show Me: intro, ring, arrow, and caption.
    func endVerseByVerseShowMe() {
        showsVerseByVerseIntro = false
        ringsVerseByVerseControl = false
        pointsAtVerseByVerseControl = false
    }

    private init() {}
}

/// A ring that pulses around a view to show where to look or tap.
struct SpotlightRing<S: Shape>: View {
    let shape: S
    /// How far the ring sits outside the view.
    var outset: CGFloat = 6
    /// The ring's color; the tint when nil.
    var color: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        shape
            .stroke(color.map(AnyShapeStyle.init) ?? AnyShapeStyle(.tint), lineWidth: 3)
            .padding(-outset)
            .scaleEffect(isPulsing && !reduceMotion ? 1.06 : 1)
            .opacity(isPulsing ? 0.35 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                    isPulsing = true
                }
            }
    }
}

extension View {
    /// Rings this view with a pulsing outline while `isActive`.
    func spotlightRing<S: Shape>(
        _ isActive: Bool,
        shape: S,
        outset: CGFloat = 6,
        color: Color? = nil
    ) -> some View {
        overlay {
            if isActive {
                SpotlightRing(shape: shape, outset: outset, color: color)
            }
        }
    }
}

/// A red arrow that draws itself in, pointing right at the control beside it. The same
/// arrow as Edit Home's first-run cue.
struct SpotlightArrow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat = 0

    var body: some View {
        EditHomeToolbarArrow()
            .trim(from: 0, to: progress)
            .stroke(.red, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            .frame(width: 34, height: 22)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.5)) {
                    progress = 1
                }
            }
    }
}

/// Show Me's opening beat for Verse by Verse: the app dims except for the reader's control,
/// which grows large and settles back, then the dimming lifts and the ring takes over. Lives
/// over the whole window because the control is in the navigation bar. A tap skips it.
struct VerseByVerseShowMeIntro: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var dimming = 0.0
    /// 0 at the control's own size, 1 fully grown.
    @State private var growth: CGFloat = 0

    private static let grownScale: CGFloat = 2.6

    var body: some View {
        let spotlight = FeatureSpotlight.shared
        GeometryReader { proxy in
            if spotlight.showsVerseByVerseIntro, let frame = spotlight.verseByVerseControlFrame {
                let origin = proxy.frame(in: .global).origin
                let control = frame.offsetBy(dx: -origin.x, dy: -origin.y)
                let radius = max(control.width, control.height) / 2 + 8
                let hole = control.insetBy(dx: control.width / 2 - radius, dy: control.height / 2 - radius)
                // Grown, the copy moves in from the edges so none of it is cut off.
                let grownRadius = radius * Self.grownScale
                let margin: CGFloat = 12
                let grownCenter = CGPoint(
                    x: min(max(control.midX, grownRadius + margin), proxy.size.width - grownRadius - margin),
                    y: min(max(control.midY, grownRadius + margin), proxy.size.height - grownRadius - margin)
                )
                let center = CGPoint(
                    x: control.midX + (grownCenter.x - control.midX) * growth,
                    y: control.midY + (grownCenter.y - control.midY) * growth
                )

                ZStack {
                    // The window dimmed, with a hole the control shows through.
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: proxy.size))
                        path.addEllipse(in: hole)
                    }
                    .fill(Color.black.opacity(0.72 * dimming), style: FillStyle(eoFill: true))

                    // A stand-in for the control, drawn over it so it can grow past the toolbar.
                    Image(systemName: spotlight.verseByVerseControlSymbol)
                        .font(.system(size: control.height * 0.5, weight: .medium))
                        .foregroundStyle(.tint)
                        .frame(width: radius * 2, height: radius * 2)
                        .background(.regularMaterial, in: Circle())
                        .scaleEffect(1 + (Self.grownScale - 1) * growth)
                        .position(center)
                        .opacity(dimming)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: finish)
            }
        }
        .ignoresSafeArea()
        // Touches pass through to the app except while the intro plays.
        .allowsHitTesting(spotlight.showsVerseByVerseIntro)
        .accessibilityHidden(true)
        .task(id: spotlight.showsVerseByVerseIntro) { await play() }
    }

    private func play() async {
        let spotlight = FeatureSpotlight.shared
        guard spotlight.showsVerseByVerseIntro else { return }
        dimming = 0
        growth = 0
        do {
            // VoiceOver can't see it, and the caption says the same thing.
            guard !voiceOverEnabled else { return finish() }
            // Lets the reader finish arriving, so the control is where it will stay.
            try await Task.sleep(for: .milliseconds(600))
            guard spotlight.verseByVerseControlFrame != nil else { return finish() }

            withAnimation(.easeOut(duration: 0.25)) { dimming = 1 }
            try await Task.sleep(for: .milliseconds(250))
            if !reduceMotion {
                withAnimation(.spring(duration: 0.45, bounce: 0.3)) { growth = 1 }
                try await Task.sleep(for: .milliseconds(750))
                withAnimation(.spring(duration: 0.4)) { growth = 0 }
                try await Task.sleep(for: .milliseconds(450))
            } else {
                try await Task.sleep(for: .milliseconds(900))
            }
            withAnimation(.easeIn(duration: 0.25)) { dimming = 0 }
            try await Task.sleep(for: .milliseconds(250))
            finish()
        } catch {
            // Cancelled: skipped, or Show Me ended.
        }
    }

    /// Ends the intro and starts the ring.
    private func finish() {
        let spotlight = FeatureSpotlight.shared
        guard spotlight.showsVerseByVerseIntro else { return }
        dimming = 0
        growth = 0
        spotlight.showsVerseByVerseIntro = false
        spotlight.ringsVerseByVerseControl = true
    }
}
