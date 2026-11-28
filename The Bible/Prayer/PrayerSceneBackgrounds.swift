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

    /// The scene for a day: one landscape from dawn through night, then the next one the
    /// following day, in turn. A day starts at dawn (5 AM), so praying after midnight still
    /// shows that evening's scene.
    static func forDay(of date: Date, calendar: Calendar = .current) -> PrayerScene {
        let shifted = calendar.date(byAdding: .hour, value: -dayStartHour, to: date) ?? date
        let day = PrayerScriptureCatalog.localDayNumber(shifted, calendar: calendar)
        return allCases[((day % allCases.count) + allCases.count) % allCases.count]
    }

    /// The hour a scene's day begins, matching the start of dawn.
    static let dayStartHour = 5

    /// Where the moon hangs, as a fraction of the screen. The water scene's moonlit path
    /// lines up beneath it.
    static let moonPosition = UnitPoint(x: 0.72, y: 0.2)
}

/// The light a scene is drawn in, from the hour: dawn 5–8, day 8–5, dusk 5–8, night after.
enum PrayerTimeOfDay: String, CaseIterable, Identifiable {
    case dawn
    case day
    case dusk
    case night

    var id: String { rawValue }

    static func at(_ date: Date, calendar: Calendar = .current) -> PrayerTimeOfDay {
        switch calendar.component(.hour, from: date) {
        case 5..<8: .dawn
        case 8..<17: .day
        case 17..<20: .dusk
        default: .night
        }
    }

    /// The sky, top to bottom.
    var skyColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.06, green: 0.08, blue: 0.22),
            Color(red: 0.30, green: 0.26, blue: 0.46),
            Color(red: 0.78, green: 0.48, blue: 0.50),
            Color(red: 0.96, green: 0.72, blue: 0.50)
        ]
        case .day: [
            Color(red: 0.13, green: 0.28, blue: 0.52),
            Color(red: 0.26, green: 0.46, blue: 0.68),
            Color(red: 0.50, green: 0.66, blue: 0.80)
        ]
        case .dusk: [
            Color(red: 0.08, green: 0.07, blue: 0.24),
            Color(red: 0.36, green: 0.20, blue: 0.44),
            Color(red: 0.84, green: 0.40, blue: 0.38),
            Color(red: 0.97, green: 0.60, blue: 0.34)
        ]
        case .night: [
            Color(red: 0.01, green: 0.02, blue: 0.07),
            Color(red: 0.04, green: 0.07, blue: 0.16),
            Color(red: 0.10, green: 0.14, blue: 0.26)
        ]
        }
    }

    /// How bright the stars are: all of them at night, the first few at dusk, the last few at dawn.
    var starBrightness: Double {
        switch self {
        case .dawn: 0.3
        case .day: 0
        case .dusk: 0.4
        case .night: 1
        }
    }

    /// The light rising from the horizon.
    var horizonGlow: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.82, blue: 0.6).opacity(0.35)
        case .day: Color.white.opacity(0.18)
        case .dusk: Color(red: 1, green: 0.62, blue: 0.4).opacity(0.35)
        case .night: Color(red: 0.45, green: 0.55, blue: 0.8).opacity(0.28)
        }
    }

    /// The sun's place as a fraction of the screen; nil at night, when the moon is out.
    var sunPosition: UnitPoint? {
        switch self {
        case .dawn: UnitPoint(x: 0.28, y: 0.76)
        // High, but below the top buttons and clear of the text.
        case .day: UnitPoint(x: 0.74, y: 0.17)
        case .dusk: UnitPoint(x: 0.72, y: 0.76)
        case .night: nil
        }
    }

    var sunColor: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.86, blue: 0.62)
        case .day: Color(red: 1, green: 0.98, blue: 0.9)
        case .dusk: Color(red: 1, green: 0.7, blue: 0.42)
        case .night: .clear
        }
    }

    /// Far, middle, and near dunes.
    var duneColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.44, green: 0.30, blue: 0.38),
            Color(red: 0.28, green: 0.19, blue: 0.29),
            Color(red: 0.13, green: 0.09, blue: 0.17)
        ]
        case .day: [
            Color(red: 0.70, green: 0.56, blue: 0.42),
            Color(red: 0.58, green: 0.44, blue: 0.32),
            Color(red: 0.42, green: 0.31, blue: 0.23)
        ]
        case .dusk: [
            Color(red: 0.40, green: 0.22, blue: 0.32),
            Color(red: 0.24, green: 0.13, blue: 0.24),
            Color(red: 0.10, green: 0.06, blue: 0.14)
        ]
        case .night: [
            Color(red: 0.17, green: 0.15, blue: 0.29),
            Color(red: 0.11, green: 0.10, blue: 0.20),
            Color(red: 0.05, green: 0.05, blue: 0.11)
        ]
        }
    }

    /// Far, middle, and near hills.
    var hillColors: [Color] {
        switch self {
        case .dawn: [
            Color(red: 0.40, green: 0.36, blue: 0.48),
            Color(red: 0.24, green: 0.23, blue: 0.34),
            Color(red: 0.11, green: 0.11, blue: 0.18)
        ]
        case .day: [
            Color(red: 0.42, green: 0.55, blue: 0.47),
            Color(red: 0.30, green: 0.43, blue: 0.34),
            Color(red: 0.19, green: 0.30, blue: 0.22)
        ]
        case .dusk: [
            Color(red: 0.38, green: 0.24, blue: 0.38),
            Color(red: 0.22, green: 0.14, blue: 0.26),
            Color(red: 0.10, green: 0.06, blue: 0.14)
        ]
        case .night: [
            Color(red: 0.15, green: 0.22, blue: 0.32),
            Color(red: 0.08, green: 0.12, blue: 0.19),
            Color(red: 0.04, green: 0.06, blue: 0.11)
        ]
        }
    }

    var oliveTreeColor: Color {
        switch self {
        case .dawn: Color(red: 0.13, green: 0.13, blue: 0.20)
        case .day: Color(red: 0.16, green: 0.24, blue: 0.17)
        case .dusk: Color(red: 0.12, green: 0.07, blue: 0.15)
        case .night: Color(red: 0.06, green: 0.09, blue: 0.15)
        }
    }

    /// How thick the mist between the hills is; heaviest in the morning.
    var mistOpacity: Double {
        switch self {
        case .dawn: 0.16
        case .day: 0.08
        case .dusk: 0.08
        case .night: 0.07
        }
    }

    var shoreColor: Color {
        switch self {
        case .dawn: Color(red: 0.22, green: 0.18, blue: 0.30)
        case .day: Color(red: 0.24, green: 0.35, blue: 0.40)
        case .dusk: Color(red: 0.20, green: 0.10, blue: 0.22)
        case .night: Color(red: 0.07, green: 0.10, blue: 0.18)
        }
    }

    /// The sea, from the horizon toward the viewer.
    var seaColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.58, green: 0.42, blue: 0.48), Color(red: 0.13, green: 0.11, blue: 0.23)]
        case .day: [Color(red: 0.24, green: 0.43, blue: 0.59), Color(red: 0.10, green: 0.21, blue: 0.35)]
        case .dusk: [Color(red: 0.66, green: 0.36, blue: 0.36), Color(red: 0.12, green: 0.06, blue: 0.18)]
        case .night: [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.02, green: 0.03, blue: 0.08)]
        }
    }

    /// The color of the light's path across the water.
    var glintColor: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.86, blue: 0.66)
        case .day: .white
        case .dusk: Color(red: 1, green: 0.74, blue: 0.48)
        case .night: Color(red: 0.88, green: 0.9, blue: 1)
        }
    }

    /// Where the sun or moon is across the screen, for the path of light beneath it.
    var lightX: CGFloat { (sunPosition ?? PrayerScene.moonPosition).x }

    var tentColor: Color {
        switch self {
        case .day: Color(red: 0.30, green: 0.21, blue: 0.16)
        default: Color(red: 0.08, green: 0.07, blue: 0.14)
        }
    }

    /// The tent's lamp is lit once the light fades.
    var tentIsLit: Bool { self == .dusk || self == .night }

    /// Darkening over the whole scene so white text reads; brighter skies need more.
    var scrim: Double {
        switch self {
        case .dawn: 0.24
        case .day: 0.22
        case .dusk: 0.24
        case .night: 0.15
        }
    }
}

/// A prayer scene: the sky for the time of day, then the scene's foreground.
struct PrayerSceneBackground: View {
    let scene: PrayerScene
    var time: PrayerTimeOfDay = .night

    var body: some View {
        ZStack {
            PrayerSky(time: time, glowsFromBelow: scene != .water)

            switch scene {
            case .dunes: DunesScene(time: time)
            case .hills: HillsScene(time: time)
            case .water: WaterScene(time: time)
            }

            // Keeps white text readable over the lightest parts.
            Color.black.opacity(time.scrim)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Sky

/// The sky every scene shares: its gradient, stars, and the sun or moon for the time of day.
private struct PrayerSky: View {
    let time: PrayerTimeOfDay
    /// A soft light rising from the horizon; the water scene's light comes from its moon instead.
    let glowsFromBelow: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: time.skyColors, startPoint: .top, endPoint: .bottom)

            if time.starBrightness > 0 {
                stars
                    .opacity(time.starBrightness)
                    // At dawn and dusk the stars show only high in the darker sky.
                    .mask {
                        LinearGradient(
                            colors: time == .night ? [.white, .white] : [.white, .clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    }
            }

            if glowsFromBelow {
                RadialGradient(colors: [time.horizonGlow, .clear], center: .bottom, startRadius: 0, endRadius: 520)
            }

            if time == .day {
                Clouds()
            }

            if let sun = time.sunPosition {
                Sun(color: time.sunColor, isHigh: time == .day, position: sun)
            } else {
                moon
            }
        }
    }

    private var stars: some View {
        ZStack {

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

            TwinklingStars()
        }
    }

    private var moon: some View {
        ZStack {
            // Moonlight around the moon.
            RadialGradient(
                colors: [Color(red: 0.75, green: 0.8, blue: 1).opacity(0.2), .clear],
                center: PrayerScene.moonPosition,
                startRadius: 0,
                endRadius: 260
            )

            GeometryReader { proxy in
                CrescentMoon()
                    .frame(width: 46, height: 46)
                    .position(
                        x: proxy.size.width * PrayerScene.moonPosition.x,
                        y: proxy.size.height * PrayerScene.moonPosition.y
                    )
            }
        }
    }
}

/// A few soft clouds drifting high in the day sky, kept faint so text reads over them.
private struct Clouds: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                cloud(width: 170).position(x: width * 0.2, y: height * 0.17)
                cloud(width: 130).position(x: width * 0.62, y: height * 0.3)
                cloud(width: 200).position(x: width * 0.85, y: height * 0.5)
                cloud(width: 120).position(x: width * 0.12, y: height * 0.62)
            }
        }
    }

    /// A cloud from overlapping, blurred rounds.
    private func cloud(width: CGFloat) -> some View {
        ZStack {
            Ellipse().frame(width: width, height: width * 0.28).offset(y: width * 0.06)
            Ellipse().frame(width: width * 0.55, height: width * 0.36).offset(x: -width * 0.14, y: -width * 0.04)
            Ellipse().frame(width: width * 0.5, height: width * 0.3).offset(x: width * 0.16, y: -width * 0.02)
        }
        .foregroundStyle(.white.opacity(0.2))
        .blur(radius: 10)
    }
}

/// The sun with its glow. Low at dawn and dusk, half behind the far dunes; small and high by day.
private struct Sun: View {
    let color: Color
    let isHigh: Bool
    let position: UnitPoint

    var body: some View {
        GeometryReader { proxy in
            let center = CGPoint(x: proxy.size.width * position.x, y: proxy.size.height * position.y)
            ZStack {
                RadialGradient(
                    colors: [color.opacity(isHigh ? 0.5 : 0.55), .clear],
                    center: position,
                    startRadius: 0,
                    endRadius: isHigh ? 220 : 320
                )
                Circle()
                    .fill(color)
                    .frame(width: isHigh ? 54 : 84, height: isHigh ? 54 : 84)
                    .shadow(color: color.opacity(0.8), radius: isHigh ? 18 : 26)
                    .position(center)
            }
        }
    }
}

/// A few brighter stars that slowly brighten and dim, each at its own pace. They hold still
/// when Reduce Motion is on.
private struct TwinklingStars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                var generator = SeededRandom(seed: 1_5_5)
                for _ in 0..<16 {
                    let x = Double.random(in: 0...size.width, using: &generator)
                    let y = pow(Double.random(in: 0...1, using: &generator), 1.4) * size.height * 0.62
                    let radius = Double.random(in: 1.1...1.9, using: &generator)
                    let period = Double.random(in: 3.5...8, using: &generator)
                    let phase = Double.random(in: 0...(2 * .pi), using: &generator)
                    let wave = reduceMotion ? 0.6 : 0.5 + 0.5 * sin(time * 2 * .pi / period + phase)
                    let opacity = 0.2 + 0.75 * wave

                    // A soft halo, then the star.
                    let halo = radius * 3.2
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - halo, y: y - halo, width: halo * 2, height: halo * 2)),
                        with: .color(.white.opacity(opacity * 0.12))
                    )
                    context.fill(
                        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(.white.opacity(opacity))
                    )
                }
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
    let time: PrayerTimeOfDay

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .bottom) {
                SmoothRidge(points: [
                    .init(x: 0, y: 0.55), .init(x: 0.2, y: 0.78), .init(x: 0.45, y: 0.52),
                    .init(x: 0.7, y: 0.86), .init(x: 1, y: 0.6)
                ])
                .fill(time.duneColors[0])
                .frame(height: 260)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.42), .init(x: 0.3, y: 0.66), .init(x: 0.62, y: 0.5),
                    .init(x: 0.85, y: 0.72), .init(x: 1, y: 0.58)
                ])
                .fill(time.duneColors[1])
                .frame(height: 190)
                .overlay(alignment: .topLeading) {
                    // The tent sits on this dune's crest, its doorway lit from inside.
                    GeometryReader { proxy in
                        Tent(color: time.tentColor, isLit: time.tentIsLit)
                            .frame(width: 58, height: 40)
                            .position(x: proxy.size.width * 0.66, y: proxy.size.height * 0.47)
                    }
                }

                SmoothRidge(points: [
                    .init(x: 0, y: 0.6), .init(x: 0.25, y: 0.38), .init(x: 0.55, y: 0.62),
                    .init(x: 0.8, y: 0.4), .init(x: 1, y: 0.55)
                ])
                .fill(time.duneColors[2])
                .frame(height: 110)
            }
        }
    }
}

/// A small tent silhouette. Once the light fades its doorway glows with lamplight.
private struct Tent: View {
    let color: Color
    let isLit: Bool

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
                .opacity(isLit ? 1 : 0)

            Path { path in
                path.move(to: CGPoint(x: 0, y: 40))
                path.addLine(to: CGPoint(x: 29, y: 2))
                path.addLine(to: CGPoint(x: 58, y: 40))
                path.closeSubpath()
            }
            .fill(color)

            // The doorway.
            Path { path in
                path.move(to: CGPoint(x: 22, y: 40))
                path.addLine(to: CGPoint(x: 29, y: 20))
                path.addLine(to: CGPoint(x: 36, y: 40))
                path.closeSubpath()
            }
            .fill(isLit ? Color(red: 1, green: 0.78, blue: 0.45).opacity(0.9) : Color.black.opacity(0.35))

            // The tent poles crossing at the peak.
            Path { path in
                path.move(to: CGPoint(x: 25, y: -3))
                path.addLine(to: CGPoint(x: 31, y: 6))
                path.move(to: CGPoint(x: 33, y: -3))
                path.addLine(to: CGPoint(x: 27, y: 6))
            }
            .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        .frame(width: 58, height: 40)
    }
}

// MARK: - Hills

private struct HillsScene: View {
    let time: PrayerTimeOfDay

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            ZStack(alignment: .bottom) {
                SmoothRidge(points: [
                    .init(x: 0, y: 0.62), .init(x: 0.28, y: 0.84), .init(x: 0.55, y: 0.66),
                    .init(x: 0.82, y: 0.9), .init(x: 1, y: 0.72)
                ])
                .fill(time.hillColors[0])
                .frame(height: 280)

                // Mist resting between the hills.
                LinearGradient(colors: [.clear, .white.opacity(time.mistOpacity), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 90)
                    .offset(y: -150)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.5), .init(x: 0.35, y: 0.72), .init(x: 0.7, y: 0.5),
                    .init(x: 1, y: 0.68)
                ])
                .fill(time.hillColors[1])
                .frame(height: 200)
                .overlay(alignment: .topLeading) {
                    GeometryReader { proxy in
                        OliveTree(color: time.oliveTreeColor)
                            .frame(width: 70, height: 64)
                            .position(x: proxy.size.width * 0.3, y: proxy.size.height * 0.18)
                    }
                }

                LinearGradient(colors: [.clear, .white.opacity(time.mistOpacity * 0.7), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 60)
                    .offset(y: -80)

                SmoothRidge(points: [
                    .init(x: 0, y: 0.55), .init(x: 0.4, y: 0.4), .init(x: 0.75, y: 0.6),
                    .init(x: 1, y: 0.45)
                ])
                .fill(time.hillColors[2])
                .frame(height: 110)
            }
        }
    }
}

/// A lone olive tree: a short, twisting trunk that forks into a broad, uneven crown.
private struct OliveTree: View {
    let color: Color

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The trunk, leaning and forking into two limbs.
            Path { path in
                path.move(to: CGPoint(x: 33, y: 64))
                path.addQuadCurve(to: CGPoint(x: 30, y: 40), control: CGPoint(x: 28, y: 54))
                path.addQuadCurve(to: CGPoint(x: 22, y: 30), control: CGPoint(x: 27, y: 34))
                path.addLine(to: CGPoint(x: 26, y: 28))
                path.addQuadCurve(to: CGPoint(x: 35, y: 36), control: CGPoint(x: 31, y: 31))
                path.addQuadCurve(to: CGPoint(x: 46, y: 27), control: CGPoint(x: 40, y: 30))
                path.addLine(to: CGPoint(x: 49, y: 30))
                path.addQuadCurve(to: CGPoint(x: 38, y: 42), control: CGPoint(x: 41, y: 35))
                path.addQuadCurve(to: CGPoint(x: 39, y: 64), control: CGPoint(x: 37, y: 54))
                path.closeSubpath()
            }
            .fill(color)

            // The crown: wide, low clusters of leaves over the limbs.
            Group {
                Ellipse().frame(width: 34, height: 18).position(x: 18, y: 26)
                Ellipse().frame(width: 40, height: 22).position(x: 34, y: 18)
                Ellipse().frame(width: 32, height: 17).position(x: 52, y: 24)
                Ellipse().frame(width: 26, height: 14).position(x: 26, y: 13)
                Ellipse().frame(width: 24, height: 13).position(x: 46, y: 12)
            }
            .foregroundStyle(color)
        }
        .frame(width: 70, height: 64)
    }
}

// MARK: - Water

private struct WaterScene: View {
    let time: PrayerTimeOfDay

    var body: some View {
        GeometryReader { proxy in
            let horizon = proxy.size.height * 0.74
            // The sky draws the sun or moon; its light falls on the water beneath it.
            let moonX = proxy.size.width * time.lightX

            ZStack(alignment: .topLeading) {
                // A far shore, low on the horizon.
                SmoothRidge(points: [
                    .init(x: 0, y: 0.3), .init(x: 0.18, y: 0.75), .init(x: 0.4, y: 0.4),
                    .init(x: 0.55, y: 0.2), .init(x: 1, y: 0.35)
                ])
                .fill(time.shoreColor)
                .frame(width: proxy.size.width, height: 26)
                .position(x: proxy.size.width / 2, y: horizon - 13)

                // The sea.
                LinearGradient(colors: time.seaColors, startPoint: .top, endPoint: .bottom)
                .frame(width: proxy.size.width, height: proxy.size.height - horizon)
                .offset(y: horizon)

                // A soft column of moonlight on the water.
                // Fades out on every side, with no visible edge.
                Rectangle()
                    .fill(EllipticalGradient(
                        colors: [time.glintColor.opacity(time == .night ? 0.14 : 0.22), .clear],
                        center: .top,
                        startRadiusFraction: 0,
                        endRadiusFraction: 0.5
                    ))
                    .frame(width: 220, height: (proxy.size.height - horizon) * 1.6)
                    .blur(radius: 18)
                    .position(x: moonX, y: horizon + (proxy.size.height - horizon) * 0.8)
                    .mask(alignment: .top) {
                        // Only on the water, below the horizon.
                        Rectangle().padding(.top, horizon)
                    }

                // Glints where the moon catches small waves: scattered, brighter near the
                // horizon, spreading wider toward the viewer.
                Canvas { context, size in
                    var generator = SeededRandom(seed: 6_19)
                    let depth = size.height - horizon
                    for _ in 0..<90 {
                        let progress = pow(Double.random(in: 0...1, using: &generator), 1.3)
                        let y = horizon + 3 + progress * depth * 0.92
                        let spread = 8 + progress * 60
                        let x = moonX + Double.random(in: -spread...spread, using: &generator)
                        let width = Double.random(in: 4...(10 + progress * 22), using: &generator)
                        let opacity = (1 - progress) * Double.random(in: 0.25...0.7, using: &generator) + 0.04
                        let rect = CGRect(x: x - width / 2, y: y, width: width, height: 1.3)
                        context.fill(Path(roundedRect: rect, cornerRadius: 0.65), with: .color(time.glintColor.opacity(opacity)))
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

// MARK: - Random

/// Repeatable random numbers, so stars and glints stay put between launches.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        // SplitMix64.
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Previews

#Preview("Dunes · Genesis 15:5") {
    PrayerSceneBackground(scene: .dunes).ignoresSafeArea()
}

/// Sample prayer text over a scene, to judge how it reads.
private struct ScenePreviewText: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("FAMILY · 1 OF 3")
                .font(.subheadline.weight(.bold))
                .tracking(2)
                .foregroundStyle(.white.opacity(0.7))
            Text("Mom's surgery")
                .font(.largeTitle.bold())
            Text("Knee replacement on Tuesday.")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.75))
            Text("\u{201C}Heal me, O LORD, and I shall be healed; save me, and I shall be saved.\u{201D}")
                .font(.title3.italic())
            Text("Ask for healing and strength, and for wisdom and skill for everyone giving care.")
                .foregroundStyle(.white.opacity(0.8))
        }
        .foregroundStyle(.white)
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("Dunes · Dawn") {
    ZStack {
        PrayerSceneBackground(scene: .dunes, time: .dawn).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Dunes · Day") {
    ZStack {
        PrayerSceneBackground(scene: .dunes, time: .day).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Dunes · Dusk") {
    ZStack {
        PrayerSceneBackground(scene: .dunes, time: .dusk).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Hills · Dawn") {
    ZStack {
        PrayerSceneBackground(scene: .hills, time: .dawn).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Hills · Day") {
    ZStack {
        PrayerSceneBackground(scene: .hills, time: .day).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Hills · Dusk") {
    ZStack {
        PrayerSceneBackground(scene: .hills, time: .dusk).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Water · Dawn") {
    ZStack {
        PrayerSceneBackground(scene: .water, time: .dawn).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Water · Day") {
    ZStack {
        PrayerSceneBackground(scene: .water, time: .day).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Water · Dusk") {
    ZStack {
        PrayerSceneBackground(scene: .water, time: .dusk).ignoresSafeArea()
        ScenePreviewText()
    }
}

#Preview("Hills · Night") {
    PrayerSceneBackground(scene: .hills).ignoresSafeArea()
}

#Preview("Water · Night") {
    PrayerSceneBackground(scene: .water).ignoresSafeArea()
}
