import SwiftUI

/// Night scenes for the prayer screen, drawn in code so they add nothing to the app's size.
/// Each shares the same starry sky and differs in what sits along the bottom.
enum PrayerScene: String, CaseIterable, Identifiable {
    /// Dunes and a tent: "Look now toward heaven, and tell the stars." (Genesis 15:5)
    case dunes
    /// Rolling hills and an olive tree: "I will lift up mine eyes unto the hills." (Psalm 121:1)
    case hills
    /// A calm sea under a crescent moon, like Galilee at night.
    case water

    var id: String { rawValue }
}

/// A prayer scene: the shared night sky, then the scene's foreground.
struct PrayerSceneBackground: View {
    let scene: PrayerScene

    var body: some View {
        ZStack {
            PrayerNightSky(glowsFromBelow: scene != .water)

            switch scene {
            case .dunes: DunesScene()
            case .hills: HillsScene()
            case .water: WaterScene()
            }

            // Keeps white text readable over the lightest parts.
            Color.black.opacity(0.15)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Sky

/// The deep blue gradient and stars every scene shares.
private struct PrayerNightSky: View {
    /// A soft light rising from the horizon; the water scene's light comes from its moon instead.
    let glowsFromBelow: Bool

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.01, green: 0.02, blue: 0.07),
                    Color(red: 0.04, green: 0.07, blue: 0.16),
                    Color(red: 0.10, green: 0.14, blue: 0.26)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            Canvas { context, size in
                var generator = SeededRandom(seed: 46_10)
                for _ in 0..<160 {
                    let x = Double.random(in: 0...size.width, using: &generator)
                    // Most stars sit in the upper sky.
                    let y = pow(Double.random(in: 0...1, using: &generator), 1.6) * size.height * 0.78
                    let radius = Double.random(in: 0.4...1.5, using: &generator)
                    let opacity = Double.random(in: 0.15...0.85, using: &generator)
                    let rect = CGRect(x: x, y: y, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
                }
            }

            if glowsFromBelow {
                RadialGradient(
                    colors: [Color(red: 0.45, green: 0.55, blue: 0.8).opacity(0.28), .clear],
                    center: .bottom,
                    startRadius: 0,
                    endRadius: 520
                )
            }
        }
    }
}

// MARK: - Shapes

/// A smooth ridge through points given as fractions of the frame (x across, y up from the
/// bottom), filled down to the bottom edge.
private struct SmoothRidge: Shape {
    let points: [CGPoint]

    func path(in rect: CGRect) -> Path {
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: rect.minX + p.x * rect.width, y: rect.maxY - p.y * rect.height)
        }
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: point(first))
        // Curve through the midpoints, using each point as the control, for an even, rounded line.
        for index in 1..<points.count {
            let previous = point(points[index - 1])
            let current = point(points[index])
            let mid = CGPoint(x: (previous.x + current.x) / 2, y: (previous.y + current.y) / 2)
            path.addQuadCurve(to: mid, control: previous)
        }
        if let last = points.last {
            path.addLine(to: point(last))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Dunes

private struct DunesScene: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .bottom) {
                SmoothRidge(points: [
                    .init(x: 0, y: 0.55), .init(x: 0.2, y: 0.78), .init(x: 0.45, y: 0.52),
                    .init(x: 0.7, y: 0.86), .init(x: 1, y: 0.6)
                ])
                .fill(Color(red: 0.17, green: 0.15, blue: 0.29))
                .frame(height: 260)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.42), .init(x: 0.3, y: 0.66), .init(x: 0.62, y: 0.5),
                    .init(x: 0.85, y: 0.72), .init(x: 1, y: 0.58)
                ])
                .fill(Color(red: 0.11, green: 0.10, blue: 0.20))
                .frame(height: 190)
                .overlay(alignment: .topLeading) {
                    // The tent sits on this dune's crest, its doorway lit from inside.
                    GeometryReader { proxy in
                        Tent()
                            .frame(width: 58, height: 40)
                            .position(x: proxy.size.width * 0.66, y: proxy.size.height * 0.47)
                    }
                }

                SmoothRidge(points: [
                    .init(x: 0, y: 0.6), .init(x: 0.25, y: 0.38), .init(x: 0.55, y: 0.62),
                    .init(x: 0.8, y: 0.4), .init(x: 1, y: 0.55)
                ])
                .fill(Color(red: 0.05, green: 0.05, blue: 0.11))
                .frame(height: 110)
            }
        }
    }
}

/// A small tent silhouette with a warm, lamp-lit doorway.
private struct Tent: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            // Lamplight spilling onto the sand.
            Ellipse()
                .fill(RadialGradient(
                    colors: [Color(red: 1, green: 0.72, blue: 0.38).opacity(0.45), .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: 34
                ))
                .frame(width: 90, height: 24)
                .offset(y: 8)

            Path { path in
                path.move(to: CGPoint(x: 0, y: 40))
                path.addLine(to: CGPoint(x: 29, y: 2))
                path.addLine(to: CGPoint(x: 58, y: 40))
                path.closeSubpath()
            }
            .fill(Color(red: 0.08, green: 0.07, blue: 0.14))

            // The doorway.
            Path { path in
                path.move(to: CGPoint(x: 22, y: 40))
                path.addLine(to: CGPoint(x: 29, y: 20))
                path.addLine(to: CGPoint(x: 36, y: 40))
                path.closeSubpath()
            }
            .fill(Color(red: 1, green: 0.78, blue: 0.45).opacity(0.9))

            // The tent pole above the peak.
            Rectangle()
                .fill(Color(red: 0.08, green: 0.07, blue: 0.14))
                .frame(width: 2, height: 8)
                .offset(y: -38)
        }
        .frame(width: 58, height: 40)
    }
}

// MARK: - Hills

private struct HillsScene: View {
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .bottom) {
                SmoothRidge(points: [
                    .init(x: 0, y: 0.62), .init(x: 0.28, y: 0.84), .init(x: 0.55, y: 0.66),
                    .init(x: 0.82, y: 0.9), .init(x: 1, y: 0.72)
                ])
                .fill(Color(red: 0.12, green: 0.18, blue: 0.27))
                .frame(height: 280)

                // Mist resting between the hills.
                LinearGradient(colors: [.clear, .white.opacity(0.07), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 90)
                    .offset(y: -150)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.5), .init(x: 0.35, y: 0.72), .init(x: 0.7, y: 0.5),
                    .init(x: 1, y: 0.68)
                ])
                .fill(Color(red: 0.08, green: 0.12, blue: 0.19))
                .frame(height: 200)
                .overlay(alignment: .topLeading) {
                    GeometryReader { proxy in
                        OliveTree()
                            .frame(width: 70, height: 64)
                            .position(x: proxy.size.width * 0.3, y: proxy.size.height * 0.18)
                    }
                }

                LinearGradient(colors: [.clear, .white.opacity(0.05), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 60)
                    .offset(y: -80)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.55), .init(x: 0.4, y: 0.4), .init(x: 0.75, y: 0.6),
                    .init(x: 1, y: 0.45)
                ])
                .fill(Color(red: 0.04, green: 0.06, blue: 0.11))
                .frame(height: 110)
            }
        }
    }
}

/// A lone olive tree: a short, leaning trunk and a broad, uneven crown.
private struct OliveTree: View {
    private let color = Color(red: 0.06, green: 0.09, blue: 0.15)

    var body: some View {
        ZStack(alignment: .bottom) {
            Path { path in
                path.move(to: CGPoint(x: 31, y: 64))
                path.addQuadCurve(to: CGPoint(x: 36, y: 34), control: CGPoint(x: 28, y: 48))
                path.addLine(to: CGPoint(x: 41, y: 34))
                path.addQuadCurve(to: CGPoint(x: 39, y: 64), control: CGPoint(x: 36, y: 50))
                path.closeSubpath()
            }
            .fill(color)

            // The crown, from overlapping rounds.
            ZStack {
                Ellipse().frame(width: 40, height: 24).offset(x: -12, y: -38)
                Ellipse().frame(width: 44, height: 28).offset(x: 8, y: -44)
                Ellipse().frame(width: 34, height: 20).offset(x: 20, y: -32)
                Ellipse().frame(width: 30, height: 18).offset(x: -2, y: -52)
            }
            .foregroundStyle(color)
        }
        .frame(width: 70, height: 64)
    }
}

// MARK: - Water

private struct WaterScene: View {
    var body: some View {
        GeometryReader { proxy in
            let horizon = proxy.size.height * 0.74
            let moonX = proxy.size.width * 0.72
            let moonY = proxy.size.height * 0.2

            ZStack(alignment: .topLeading) {
                // Moonlight in the sky.
                RadialGradient(
                    colors: [Color(red: 0.75, green: 0.8, blue: 1).opacity(0.22), .clear],
                    center: UnitPoint(x: moonX / proxy.size.width, y: moonY / proxy.size.height),
                    startRadius: 0,
                    endRadius: 260
                )

                CrescentMoon()
                    .frame(width: 46, height: 46)
                    .position(x: moonX, y: moonY)

                // A far shore, low on the horizon.
                SmoothRidge(points: [
                    .init(x: 0, y: 0.3), .init(x: 0.18, y: 0.75), .init(x: 0.4, y: 0.4),
                    .init(x: 0.55, y: 0.2), .init(x: 1, y: 0.35)
                ])
                .fill(Color(red: 0.07, green: 0.1, blue: 0.18))
                .frame(width: proxy.size.width, height: 26)
                .position(x: proxy.size.width / 2, y: horizon - 13)

                // The sea.
                LinearGradient(
                    colors: [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.02, green: 0.03, blue: 0.08)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: proxy.size.width, height: proxy.size.height - horizon)
                .offset(y: horizon)

                // The moon's path across the water.
                Canvas { context, size in
                    var generator = SeededRandom(seed: 6_19)
                    let depth = size.height - horizon
                    for row in 0..<26 {
                        let progress = Double(row) / 26
                        let y = horizon + 6 + progress * depth * 0.9
                        let width = 10 + progress * 70 * Double.random(in: 0.5...1, using: &generator)
                        let x = moonX - width / 2 + Double.random(in: -14...14, using: &generator) * progress
                        let opacity = (1 - progress) * 0.5 + 0.08
                        let rect = CGRect(x: x, y: y, width: width, height: 1.6)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color(.white.opacity(opacity)))
                    }
                }
            }
        }
    }
}

/// A crescent moon: a full circle with an offset circle taken out of it.
private struct CrescentMoon: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            let full = Path(ellipseIn: CGRect(x: 0, y: 0, width: size, height: size))
            let bite = Path(ellipseIn: CGRect(x: size * 0.3, y: -size * 0.12, width: size, height: size))
            full.subtracting(bite)
                .fill(Color(red: 0.98, green: 0.96, blue: 0.86))
                .shadow(color: Color(red: 1, green: 0.95, blue: 0.8).opacity(0.6), radius: 10)
        }
    }
}

// MARK: - Previews

#Preview("Dunes · Genesis 15:5") {
    PrayerSceneBackground(scene: .dunes).ignoresSafeArea()
}

#Preview("Hills · Psalm 121:1") {
    PrayerSceneBackground(scene: .hills).ignoresSafeArea()
}

#Preview("Still Water") {
    PrayerSceneBackground(scene: .water).ignoresSafeArea()
}
