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

    private init() {}
}

/// A ring that pulses around a view to show where to look or tap.
struct SpotlightRing<S: Shape>: View {
    let shape: S
    /// How far the ring sits outside the view.
    var outset: CGFloat = 6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        shape
            .stroke(.tint, lineWidth: 3)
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
    func spotlightRing<S: Shape>(_ isActive: Bool, shape: S, outset: CGFloat = 6) -> some View {
        overlay {
            if isActive {
                SpotlightRing(shape: shape, outset: outset)
            }
        }
    }
}
