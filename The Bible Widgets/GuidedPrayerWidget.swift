import SwiftUI
import WidgetKit

/// What the app writes for this widget (`GuidedPrayerWidgetMirror.Snapshot` in the app).
/// Only counts and dates: the widget never sees a request's title or a list's name.
struct GuidedPrayerWidgetSnapshot: Codable, Equatable {
    struct Verse: Codable, Equatable {
        let day: Date
        let line: String
        let reference: String
    }

    let topicCount: Int
    let lastPrayedDay: Date?
    let inSessionUntil: Date?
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
    private var backgroundStyle: WidgetBackgroundStyle {
        WidgetBackgroundStyle(rawValue: entry.backgroundStyleRaw) ?? .black
    }
    private var primaryTextColor: Color { backgroundStyle.primaryTextColor(in: renderingMode) }
    private var secondaryTextColor: Color { primaryTextColor.opacity(0.7) }

    private var headline: String {
        if entry.isInSession { return "In session" }
        if entry.hasPrayedToday { return "Prayed today" }
        return "A moment to pray?"
    }

    /// A gentle line under the headline. Only a count is ever shown, never what the requests are.
    private var detail: String {
        if entry.isInSession { return "Tap to return" }
        if entry.hasPrayedToday { return "Come back whenever you like." }
        guard let count = entry.snapshot?.topicCount else { return "Open the app to begin." }
        if count == 0 { return "Start with a short prayer." }
        return "\(count) \(count == 1 ? "request" : "requests") to pray through"
    }

    private var symbol: String {
        if entry.isInSession { return "waveform" }
        return entry.hasPrayedToday ? "checkmark.circle.fill" : "hands.sparkles.fill"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hands.sparkles.fill")
                    .foregroundStyle(Color.indigo)
                    .widgetAccentable()
                Text(isSmall ? "Prayer" : "Guided Prayer")
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)
            }
            .font((isSmall ? Font.caption : .subheadline).weight(.semibold))

            Spacer(minLength: 0)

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

            Text(detail)
                .font(isSmall ? .caption : .subheadline)
                .foregroundStyle(secondaryTextColor)
                .lineLimit(2)

            if !isSmall, let verse = entry.verse {
                Text("“\(verse.line)” · \(verse.reference)")
                    .font(.caption)
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(2)
                    .padding(.top, 2)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(URL(string: "thebible://prayer"))
        .containerBackground(for: .widget) {
            WidgetBackgroundView(style: backgroundStyle)
        }
        .accessibilityElement(children: .combine)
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
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

private extension GuidedPrayerWidgetSnapshot {
    static let sample = GuidedPrayerWidgetSnapshot(
        topicCount: 5,
        lastPrayedDay: nil,
        inSessionUntil: nil,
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
#endif
