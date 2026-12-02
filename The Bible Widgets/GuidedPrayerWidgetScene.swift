import SwiftUI

// MARK: - Scene

/// A lightweight version of the current Guided Prayer scene, composed for glanceable widgets.
struct GuidedPrayerWidgetScene: View {
    let date: Date
    let usesLandscape: Bool
    var isLarge = false

    // The same scene and light the app's prayer screen shows now (`PrayerSceneModel.swift`).
    private var scene: PrayerScene { .forDay(of: date) }
    private var time: PrayerTimeOfDay { .at(date) }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: time.skyColors, startPoint: .top, endPoint: .bottom)

                if usesLandscape {
                    celestialBody(in: proxy.size)
                    landscape(in: proxy.size)
                }

                // The app scene has a scrim too; this one is deeper for small widget text, and
                // deepest at the bottom, where the buttons sit over the land.
                LinearGradient(
                    colors: [.black.opacity(0.3), .black.opacity(0.36), .black.opacity(0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func celestialBody(in size: CGSize) -> some View {
        let diameter = min(size.width, size.height) * (isLarge ? 0.2 : 0.16)
        Circle()
            .fill(time.celestialColor)
            .frame(width: diameter, height: diameter)
            .shadow(color: time.celestialColor.opacity(0.5), radius: diameter * 0.4)
            .opacity(time == .night ? 0.75 : 0.6)
            // Low on the horizon, to the right, where the text doesn't reach; the land covers its lower half.
            .position(x: size.width * 0.8, y: size.height * (scene == .water ? 0.64 : 0.7))
    }

    @ViewBuilder
    private func landscape(in size: CGSize) -> some View {
        switch scene {
        case .dunes:
            sceneLayers(
                colors: time.duneColors,
                size: size,
                height: 0.28,
                yOffsets: [0.06, 0.13, 0.2]
            )
        case .hills:
            sceneLayers(
                colors: time.hillColors,
                size: size,
                height: 0.32,
                yOffsets: [0.08, 0.16, 0.24]
            )
        case .water:
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                Rectangle()
                    .fill(LinearGradient(colors: time.seaColors, startPoint: .top, endPoint: .bottom))
                    .frame(height: size.height * 0.34)
                    // A soft horizon instead of a hard line, so the water doesn't read as a band.
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [.white.opacity(0.12), .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: size.height * 0.06)
                    }
            }
        }
    }

    private func sceneLayers(colors: [Color], size: CGSize, height: CGFloat, yOffsets: [CGFloat]) -> some View {
        ZStack(alignment: .bottom) {
            ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                Ellipse()
                    .fill(color)
                    .frame(width: size.width * 1.6, height: size.height * height)
                    .offset(x: index.isMultiple(of: 2) ? -size.width * 0.25 : size.width * 0.2,
                            y: size.height * yOffsets[index])
            }
        }
    }
}
