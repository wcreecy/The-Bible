import SwiftUI
import WidgetKit

/// What the app writes for this widget (`GuidedPrayerWidgetMirror.Snapshot` in the app).
/// Titles are optional and exist only after the person explicitly opts in from the app.
struct GuidedPrayerWidgetSnapshot: Codable, Equatable {
    struct Verse: Codable, Equatable {
        let day: Date
        let line: String
        let reference: String
    }

    let topicCount: Int
    let lastPrayedDay: Date?
    let inSessionUntil: Date?
    let topicTitles: [String]?
    let verses: [Verse]
}

struct GuidedPrayerEntry: TimelineEntry {
    let date: Date
    let snapshot: GuidedPrayerWidgetSnapshot?
    let backgroundStyleRaw: String

    var isInSession: Bool {
        guard let until = snapshot?.inSessionUntil else { return false }
        return until > date
    }

    var hasPrayedToday: Bool {
        guard let day = snapshot?.lastPrayedDay else { return false }
        return Calendar.current.isDate(day, inSameDayAs: date)
    }

    /// The day's verse about prayer: the latest one written for today or earlier.
    var verse: GuidedPrayerWidgetSnapshot.Verse? {
        let today = Calendar.current.startOfDay(for: date)
        return snapshot?.verses.last { $0.day <= today }
    }
}

struct GuidedPrayerProvider: AppIntentTimelineProvider {
    typealias Entry = GuidedPrayerEntry
    typealias Intent = LastReadWidgetAppearanceIntent

    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), snapshot: .sample, backgroundStyleRaw: LastReadWidgetBackgroundOption.black.rawValue)
    }

    func snapshot(for configuration: Intent, in context: Context) async -> Entry {
        let entry = makeEntry(date: Date(), configuration: configuration)
        return context.isPreview && entry.snapshot == nil
            ? Entry(date: entry.date, snapshot: .sample, backgroundStyleRaw: entry.backgroundStyleRaw)
            : entry
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry> {
        let now = Date()
        let calendar = Calendar.current
        var dates = [now]
        // "Prayed today" and the verse change at midnight, and "In session" can lapse.
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
            dates.append(midnight)
        }
        if let sceneChange = GuidedPrayerWidgetSceneKind.nextChange(after: now, calendar: calendar) {
            dates.append(sceneChange)
        }
        if let until = loadSnapshot()?.inSessionUntil, until > now {
            dates.append(until)
        }
        let entries = dates.sorted().map { makeEntry(date: $0, configuration: configuration) }
        // The app reloads this widget whenever prayer changes.
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func loadSnapshot() -> GuidedPrayerWidgetSnapshot? {
        UserDefaults(suiteName: "group.bible.app")?.data(forKey: "guidedPrayerWidget")
            .flatMap { try? JSONDecoder().decode(GuidedPrayerWidgetSnapshot.self, from: $0) }
    }

    private func makeEntry(date: Date, configuration: Intent) -> Entry {
        Entry(date: date, snapshot: loadSnapshot(), backgroundStyleRaw: configuration.background.resolvedRawValue)
    }
}

struct GuidedPrayerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: GuidedPrayerEntry

    private var isSmall: Bool { widgetFamily == .systemSmall }
    private var isLarge: Bool { widgetFamily == .systemLarge || widgetFamily == .systemExtraLarge }
    /// Keep iOS's tinted and monochrome widget treatments legible and system-consistent.
    private var usesPrayerScene: Bool { renderingMode == .fullColor }
    private var backgroundStyle: WidgetBackgroundStyle {
        WidgetBackgroundStyle(rawValue: entry.backgroundStyleRaw) ?? .black
    }
    private var primaryTextColor: Color {
        usesPrayerScene ? .white : backgroundStyle.primaryTextColor(in: renderingMode)
    }
    private var secondaryTextColor: Color { primaryTextColor.opacity(0.7) }

    private var headline: String {
        if entry.isInSession { return "In session" }
        if entry.hasPrayedToday { return "Prayed today" }
        return "A moment to pray?"
    }

    /// A gentle line under the headline. Request titles are opt-in and redacted on the Lock Screen.
    private var detail: String {
        if entry.isInSession { return "Tap to return" }
        if entry.hasPrayedToday { return "Come back whenever you like." }
        if let titles = entry.snapshot?.topicTitles, !titles.isEmpty {
            return titles.formatted(.list(type: .and, width: .short))
        }
        guard let count = entry.snapshot?.topicCount else { return "Open the app to begin." }
        if count == 0 { return "Start with a short prayer." }
        return "\(count) \(count == 1 ? "request" : "requests") to pray through"
    }

    private var symbol: String {
        if entry.isInSession { return "waveform" }
        return entry.hasPrayedToday ? "checkmark.circle.fill" : "hands.sparkles.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isLarge ? 12 : 6) {
            HStack(spacing: 6) {
                Image(systemName: "hands.sparkles.fill")
                    .foregroundStyle(Color.indigo)
                    .widgetAccentable()
                Text(isSmall ? "Prayer" : "Guided Prayer")
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)
            }
            .font((isSmall ? Font.caption : .subheadline).weight(.semibold))

            Spacer(minLength: isLarge ? 4 : 0)

            HStack(spacing: 6) {
                if entry.hasPrayedToday || entry.isInSession {
                    Image(systemName: symbol)
                        .foregroundStyle(Color.indigo)
                        .widgetAccentable()
                }
                Text(headline)
                    .foregroundStyle(primaryTextColor)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .font(isSmall ? .headline.weight(.bold) : .title3.weight(.bold))

            GuidedPrayerWidgetDetail(
                detail: detail,
                isSmall: isSmall,
                isLarge: isLarge,
                isPrivate: entry.snapshot?.topicTitles?.isEmpty == false,
                color: secondaryTextColor
            )

            if !isSmall, let verse = entry.verse {
                GuidedPrayerWidgetVerse(
                    line: verse.line,
                    reference: verse.reference,
                    isLarge: isLarge,
                    color: secondaryTextColor
                )
            }
        }
        .padding(isLarge ? 20 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "thebible://prayer"))
        .containerBackground(for: .widget) {
            if usesPrayerScene {
                GuidedPrayerWidgetScene(date: entry.date, usesLandscape: !isSmall)
            } else {
                WidgetBackgroundView(style: backgroundStyle)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A lightweight version of the current Guided Prayer scene, composed for glanceable widgets.
private struct GuidedPrayerWidgetScene: View {
    let date: Date
    let usesLandscape: Bool

    private var scene: GuidedPrayerWidgetSceneKind { .forDay(of: date) }
    private var time: GuidedPrayerWidgetTime { .at(date) }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: time.skyColors, startPoint: .top, endPoint: .bottom)

                if usesLandscape {
                    celestialBody(in: proxy.size)
                    landscape(in: proxy.size)
                }

                // The app scene has a scrim too; this one is deeper for small widget text.
                Color.black.opacity(0.38)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func celestialBody(in size: CGSize) -> some View {
        Circle()
            .fill(time.celestialColor)
            .frame(width: min(size.width, size.height) * 0.16, height: min(size.width, size.height) * 0.16)
            .opacity(time == .night ? 0.75 : 0.6)
            .position(x: size.width * 0.72, y: size.height * 0.22)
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
                    .fill(LinearGradient(colors: time.waterColors, startPoint: .top, endPoint: .bottom))
                    .frame(height: size.height * 0.34)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(.white.opacity(0.2))
                            .frame(height: 1)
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

/// Keeps the widget's scene rotation in step with the app without sharing the app target's views.
private enum GuidedPrayerWidgetSceneKind: CaseIterable {
    case dunes
    case hills
    case water

    static func forDay(of date: Date, calendar: Calendar = .current) -> Self {
        let shifted = calendar.date(byAdding: .hour, value: -5, to: date) ?? date
        let reference = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? .distantPast
        let day = calendar.dateComponents([.day], from: reference, to: calendar.startOfDay(for: shifted)).day ?? 0
        let scenes = allCases
        return scenes[((day % scenes.count) + scenes.count) % scenes.count]
    }

    static func nextChange(after date: Date, calendar: Calendar = .current) -> Date? {
        let today = calendar.startOfDay(for: date)
        return (0...1)
            .compactMap { offset in calendar.date(byAdding: .day, value: offset, to: today) }
            .flatMap { day in [5, 8, 17, 20].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day) } }
            .first { $0 > date }
    }
}

private enum GuidedPrayerWidgetTime: Equatable {
    case dawn
    case day
    case dusk
    case night

    static func at(_ date: Date, calendar: Calendar = .current) -> Self {
        switch calendar.component(.hour, from: date) {
        case 5..<8: .dawn
        case 8..<17: .day
        case 17..<20: .dusk
        default: .night
        }
    }

    var skyColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.06, green: 0.08, blue: 0.22), Color(red: 0.78, green: 0.48, blue: 0.50), Color(red: 0.96, green: 0.72, blue: 0.50)]
        case .day: [Color(red: 0.13, green: 0.28, blue: 0.52), Color(red: 0.50, green: 0.66, blue: 0.80)]
        case .dusk: [Color(red: 0.08, green: 0.07, blue: 0.24), Color(red: 0.84, green: 0.40, blue: 0.38), Color(red: 0.97, green: 0.60, blue: 0.34)]
        case .night: [Color(red: 0.01, green: 0.02, blue: 0.07), Color(red: 0.10, green: 0.14, blue: 0.26)]
        }
    }

    var celestialColor: Color {
        switch self {
        case .dawn: Color(red: 1, green: 0.86, blue: 0.62)
        case .day: Color(red: 1, green: 0.98, blue: 0.9)
        case .dusk: Color(red: 1, green: 0.7, blue: 0.42)
        case .night: Color(red: 0.88, green: 0.9, blue: 1)
        }
    }

    var duneColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.44, green: 0.30, blue: 0.38), Color(red: 0.28, green: 0.19, blue: 0.29), Color(red: 0.13, green: 0.09, blue: 0.17)]
        case .day: [Color(red: 0.70, green: 0.56, blue: 0.42), Color(red: 0.58, green: 0.44, blue: 0.32), Color(red: 0.42, green: 0.31, blue: 0.23)]
        case .dusk: [Color(red: 0.40, green: 0.22, blue: 0.32), Color(red: 0.24, green: 0.13, blue: 0.24), Color(red: 0.10, green: 0.06, blue: 0.14)]
        case .night: [Color(red: 0.17, green: 0.15, blue: 0.29), Color(red: 0.11, green: 0.10, blue: 0.20), Color(red: 0.05, green: 0.05, blue: 0.11)]
        }
    }

    var hillColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.40, green: 0.36, blue: 0.48), Color(red: 0.24, green: 0.23, blue: 0.34), Color(red: 0.11, green: 0.11, blue: 0.18)]
        case .day: [Color(red: 0.42, green: 0.55, blue: 0.47), Color(red: 0.30, green: 0.43, blue: 0.34), Color(red: 0.19, green: 0.30, blue: 0.22)]
        case .dusk: [Color(red: 0.38, green: 0.24, blue: 0.38), Color(red: 0.22, green: 0.14, blue: 0.26), Color(red: 0.10, green: 0.06, blue: 0.14)]
        case .night: [Color(red: 0.15, green: 0.22, blue: 0.32), Color(red: 0.08, green: 0.12, blue: 0.19), Color(red: 0.04, green: 0.06, blue: 0.11)]
        }
    }

    var waterColors: [Color] {
        switch self {
        case .dawn: [Color(red: 0.58, green: 0.42, blue: 0.48), Color(red: 0.13, green: 0.11, blue: 0.23)]
        case .day: [Color(red: 0.24, green: 0.43, blue: 0.59), Color(red: 0.10, green: 0.21, blue: 0.35)]
        case .dusk: [Color(red: 0.66, green: 0.36, blue: 0.36), Color(red: 0.12, green: 0.06, blue: 0.18)]
        case .night: [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.02, green: 0.03, blue: 0.08)]
        }
    }
}

private struct GuidedPrayerWidgetDetail: View {
    let detail: String
    let isSmall: Bool
    let isLarge: Bool
    let isPrivate: Bool
    let color: Color

    var body: some View {
        Text(detail)
            .font(isSmall ? .caption : .subheadline)
            .foregroundStyle(color)
            .lineLimit(isLarge ? 3 : 2)
            .privacySensitive(isPrivate)
    }
}

private struct GuidedPrayerWidgetVerse: View {
    let line: String
    let reference: String
    let isLarge: Bool
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if isLarge {
                Text("TODAY'S PRAYER")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(color.opacity(0.8))
            }
            Text("“\(line)”")
                .font(isLarge ? .body : .caption)
                .foregroundStyle(color)
                .lineLimit(isLarge ? 4 : 2)
            Text(reference)
                .font(.caption.weight(.semibold))
                .foregroundStyle(color.opacity(0.8))
        }
        .padding(.top, isLarge ? 4 : 2)
    }
}

struct GuidedPrayerWidget: Widget {
    let kind = "GuidedPrayerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: LastReadWidgetAppearanceIntent.self,
            provider: GuidedPrayerProvider()
        ) { entry in
            GuidedPrayerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Guided Prayer")
        .description("A gentle way to begin praying. Opens the guided prayer setup.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

private extension GuidedPrayerWidgetSnapshot {
    static let sample = GuidedPrayerWidgetSnapshot(
        topicCount: 5,
        lastPrayedDay: nil,
        inSessionUntil: nil,
        topicTitles: nil,
        verses: [Verse(day: Calendar.current.startOfDay(for: Date()), line: "Bring your needs to God and pray for one another.", reference: "James 5:16")]
    )
}

#if DEBUG
#Preview("Guided Prayer – medium", as: .systemMedium) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "black")
}

#Preview("Guided Prayer – small", as: .systemSmall) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "black")
}

#Preview("Guided Prayer – large", as: .systemLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "black")
}

#Preview("Guided Prayer – extra large", as: .systemExtraLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "black")
}
#endif
