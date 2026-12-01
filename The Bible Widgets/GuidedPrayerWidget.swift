import AppIntents
import SwiftUI
import WidgetKit

/// What the app writes for this widget (`GuidedPrayerWidgetMirror.Snapshot` in the app).
/// Titles are optional and exist only after the person explicitly opts in from the app.
/// Fields added after the first version are optional, so an older snapshot still decodes.
struct GuidedPrayerWidgetSnapshot: Codable, Equatable {
    struct Verse: Codable, Equatable {
        let day: Date
        let line: String
        let reference: String
    }

    struct Day: Codable, Equatable {
        let day: Date
        let seconds: Int
    }

    struct Topic: Codable, Equatable {
        let id: String
        let title: String
        let symbol: String
    }

    struct Dated: Codable, Equatable {
        let day: Date
        let title: String?
    }

    struct PrayedFor: Codable, Equatable {
        let day: Date
        let count: Int
        let titles: [String]?
    }

    let topicCount: Int
    let lastPrayedDay: Date?
    let inSessionUntil: Date?
    let verses: [Verse]
    var prayThrough: String?
    var nextSessionCount: Int?
    var streak: Int?
    var days: [Day]?
    var reminders: [Date]?
    var dated: [Dated]?
    var answeredDays: [Date]?
    var prayedFor: PrayedFor?
    var topics: [Topic]?
}

// MARK: - Appearance

/// The Guided Prayer widget's backgrounds: its own prayer scene, then the same choices as the
/// other widgets. Those raw values match `WidgetBackgroundStyle`, so they must not change.
enum GuidedPrayerWidgetBackgroundOption: String, AppEnum {
    case prayerScene
    case black
    case midnight
    case forest
    case burgundy
    case indigo
    case sunset
    case blackToGray
    case blueToPurple
    case riverstone
    case oliveGold
    case amethyst
    case parchment

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Widget Background"
    }

    static var caseDisplayRepresentations: [GuidedPrayerWidgetBackgroundOption: DisplayRepresentation] {
        [
            .prayerScene: "Prayer Scene",
            .black: "Black",
            .midnight: "Midnight",
            .forest: "Forest",
            .burgundy: "Burgundy",
            .indigo: "Indigo",
            .sunset: "Sunset",
            .blackToGray: "Graphite",
            .blueToPurple: "Aurora",
            .riverstone: "Riverstone",
            .oliveGold: "Olive & Gold",
            .amethyst: "Amethyst",
            .parchment: "Parchment"
        ]
    }
}

struct GuidedPrayerWidgetAppearanceIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget Appearance"
    static var description = IntentDescription(
        "Choose a background for this widget. Prayer Scene follows the time of day."
    )

    @Parameter(title: "Background", default: .prayerScene)
    var background: GuidedPrayerWidgetBackgroundOption
}

// MARK: - Timeline

struct GuidedPrayerEntry: TimelineEntry {
    let date: Date
    let snapshot: GuidedPrayerWidgetSnapshot?
    let backgroundStyleRaw: String

    private var calendar: Calendar { .current }
    private var today: Date { calendar.startOfDay(for: date) }

    var isInSession: Bool {
        guard let until = snapshot?.inSessionUntil else { return false }
        return until > date
    }

    var hasPrayedToday: Bool {
        guard let day = snapshot?.lastPrayedDay else { return false }
        return calendar.isDate(day, inSameDayAs: date)
    }

    /// The day's verse about prayer: the latest one written for today or earlier.
    var verse: GuidedPrayerWidgetSnapshot.Verse? {
        snapshot?.verses.last { $0.day <= today }
    }

    /// The streak, which holds through the day after the last day prayed.
    var streak: Int {
        guard let last = snapshot?.lastPrayedDay,
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: today).day,
              days <= 1 else { return 0 }
        return snapshot?.streak ?? 0
    }

    /// The last seven days, ending today, and whether each counted toward the streak.
    var week: [(day: Date, prayed: Bool)] {
        let recorded = snapshot?.days ?? []
        return (0..<7).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let seconds = recorded.first { calendar.isDate($0.day, inSameDayAs: day) }?.seconds ?? 0
            return (day, seconds >= 60)
        }
    }

    private func seconds(on day: Date) -> Int {
        snapshot?.days?.first { calendar.isDate($0.day, inSameDayAs: day) }?.seconds ?? 0
    }

    var todaySeconds: Int { seconds(on: today) }

    var weekSeconds: Int {
        (0..<7).reduce(0) { total, offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return total }
            return total + seconds(on: day)
        }
    }

    /// Today's next prayer reminder, if one is still to come.
    var nextReminderToday: Date? {
        snapshot?.reminders?.first { $0 > date && calendar.isDate($0, inSameDayAs: date) }
    }

    /// Topics with an event today.
    var datedToday: [GuidedPrayerWidgetSnapshot.Dated] {
        snapshot?.dated?.filter { calendar.isDate($0.day, inSameDayAs: date) } ?? []
    }

    var answeredThisMonth: Int {
        snapshot?.answeredDays?.filter { calendar.isDate($0, equalTo: date, toGranularity: .month) }.count ?? 0
    }

    /// Topics prayed for today, if any.
    var prayedForToday: GuidedPrayerWidgetSnapshot.PrayedFor? {
        guard let prayedFor = snapshot?.prayedFor, calendar.isDate(prayedFor.day, inSameDayAs: date) else { return nil }
        return prayedFor
    }

    /// Whether the snapshot carries titles, which the person explicitly allowed.
    var showsTitles: Bool { snapshot?.topics != nil }
}

struct GuidedPrayerProvider: AppIntentTimelineProvider {
    typealias Entry = GuidedPrayerEntry
    typealias Intent = GuidedPrayerWidgetAppearanceIntent

    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), snapshot: .sample, backgroundStyleRaw: GuidedPrayerWidgetBackgroundOption.prayerScene.rawValue)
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
        let snapshot = loadSnapshot()
        var dates = [now]
        // "Prayed today", the week, and the verse change at midnight, and "In session" can lapse.
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
            dates.append(midnight)
        }
        if let sceneChange = GuidedPrayerWidgetSceneKind.nextChange(after: now, calendar: calendar) {
            dates.append(sceneChange)
        }
        if let until = snapshot?.inSessionUntil, until > now {
            dates.append(until)
        }
        // Once a reminder goes off, show the next one.
        if let reminder = snapshot?.reminders?.first(where: { $0 > now }) {
            dates.append(reminder)
        }
        let entries = Set(dates).sorted().map { makeEntry(date: $0, snapshot: snapshot, configuration: configuration) }
        // The app reloads this widget whenever prayer changes.
        return Timeline(entries: entries, policy: .atEnd)
    }

    private func loadSnapshot() -> GuidedPrayerWidgetSnapshot? {
        UserDefaults(suiteName: "group.bible.app")?.data(forKey: "guidedPrayerWidget")
            .flatMap { try? JSONDecoder().decode(GuidedPrayerWidgetSnapshot.self, from: $0) }
    }

    private func makeEntry(date: Date, snapshot: GuidedPrayerWidgetSnapshot? = nil, configuration: Intent) -> Entry {
        Entry(date: date, snapshot: snapshot ?? loadSnapshot(), backgroundStyleRaw: configuration.background.rawValue)
    }
}

// MARK: - Text

/// The words the widget shows, shared by every size. Topic titles appear only when the
/// snapshot carries them, which the person must have turned on.
private struct GuidedPrayerWidgetText {
    let entry: GuidedPrayerEntry

    var headline: String {
        if entry.isInSession { return "Praying now" }
        if entry.hasPrayedToday { return "Prayed today" }
        return "A moment to pray?"
    }

    var symbol: String {
        if entry.isInSession { return "waveform" }
        return entry.hasPrayedToday ? "checkmark.circle.fill" : "hands.sparkles.fill"
    }

    static func topics(_ count: Int) -> String {
        count == 1 ? "1 topic" : "\(count) topics"
    }

    static func minutes(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        guard minutes >= 60 else { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(rest) min"
    }

    var streak: String? {
        entry.streak > 1 ? "\(entry.streak)-day streak" : nil
    }

    /// Where the next session's topics come from.
    var source: String {
        switch entry.snapshot?.prayThrough {
        case "all": "All topics"
        case "lists": "From your lists"
        case "topics": "Topics you chose"
        default: "Up next when you pray"
        }
    }

    /// Whether `detail` names topics, so it's hidden on the Lock Screen and in StandBy.
    var detailIsPrivate: Bool {
        guard !entry.isInSession else { return false }
        if entry.hasPrayedToday { return entry.prayedForToday?.titles?.isEmpty == false }
        return entry.datedToday.contains { $0.title != nil } || entry.snapshot?.topics?.isEmpty == false
    }

    /// A gentle line under the headline.
    var detail: String {
        if entry.isInSession { return "Tap to return to your prayer." }
        guard let snapshot = entry.snapshot else { return "Open the app to begin." }

        if entry.hasPrayedToday {
            if let prayedFor = entry.prayedForToday {
                if let titles = prayedFor.titles, !titles.isEmpty {
                    return "You prayed for \(Self.list(titles, total: prayedFor.count))."
                }
                return "You prayed for \(Self.topics(prayedFor.count)) · \(Self.minutes(entry.todaySeconds))"
            }
            return "\(Self.minutes(entry.todaySeconds)) in prayer today"
        }

        let datedTitles = entry.datedToday.compactMap(\.title)
        if !datedTitles.isEmpty {
            return "Today: \(datedTitles.formatted(.list(type: .and)))"
        }
        if let titles = snapshot.topics?.map(\.title), !titles.isEmpty {
            return Self.list(titles, total: snapshot.topicCount)
        }
        return countSummary
    }

    /// A few words for the small size, which never names topics.
    var shortDetail: String {
        if entry.isInSession { return "Tap to return" }
        guard let snapshot = entry.snapshot else { return "Open the app" }
        if entry.hasPrayedToday { return "\(Self.minutes(entry.todaySeconds)) today" }
        return snapshot.topicCount > 0 ? Self.topics(snapshot.topicCount) : "A short prayer"
    }

    /// The next session in counts only, such as "6 topics · 2 for next time · 1 event today".
    var countSummary: String {
        guard let snapshot = entry.snapshot else { return "Open the app to begin." }
        guard snapshot.topicCount > 0 else { return "Start with a short prayer." }
        var parts = [Self.topics(snapshot.topicCount)]
        if let next = snapshot.nextSessionCount, next > 0 {
            parts.append("\(next) for next time")
        }
        if !entry.datedToday.isEmpty {
            parts.append(entry.datedToday.count == 1 ? "1 event today" : "\(entry.datedToday.count) events today")
        }
        return parts.joined(separator: " · ")
    }

    /// "Mom, Job search, and 3 more"
    static func list(_ titles: [String], total: Int, shown: Int = 2) -> String {
        let named = Array(titles.prefix(shown))
        let more = max(0, total - named.count)
        guard more > 0 else { return named.formatted(.list(type: .and)) }
        return (named + ["\(more) more"]).formatted(.list(type: .and))
    }

    /// The small line of stats, such as "4-day streak · 35 min this week".
    var stats: String? {
        var parts: [String] = []
        if let streak { parts.append(streak) }
        if entry.weekSeconds >= 60 { parts.append("\(Self.minutes(entry.weekSeconds)) this week") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var reminder: String? {
        guard !entry.hasPrayedToday, let date = entry.nextReminderToday else { return nil }
        return "Reminder at \(date.formatted(date: .omitted, time: .shortened))"
    }

    var answered: String? {
        let count = entry.answeredThisMonth
        guard count > 0 else { return nil }
        return count == 1 ? "1 answered this month" : "\(count) answered this month"
    }
}

// MARK: - Home Screen

struct GuidedPrayerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var widgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    let entry: GuidedPrayerEntry

    private var text: GuidedPrayerWidgetText { GuidedPrayerWidgetText(entry: entry) }
    private var isSmall: Bool { widgetFamily == .systemSmall }
    private var isLarge: Bool { widgetFamily == .systemLarge || widgetFamily == .systemExtraLarge }
    private var option: GuidedPrayerWidgetBackgroundOption {
        GuidedPrayerWidgetBackgroundOption(rawValue: entry.backgroundStyleRaw) ?? .prayerScene
    }
    /// Keep iOS's tinted and monochrome widget treatments legible and system-consistent.
    private var usesPrayerScene: Bool { option == .prayerScene && renderingMode == .fullColor }
    private var backgroundStyle: WidgetBackgroundStyle {
        WidgetBackgroundStyle(rawValue: entry.backgroundStyleRaw) ?? .black
    }
    private var primaryTextColor: Color {
        usesPrayerScene ? .white : backgroundStyle.primaryTextColor(in: renderingMode)
    }
    private var secondaryTextColor: Color { primaryTextColor.opacity(0.75) }
    /// The starting buttons, while there's no session to return to.
    private var showsActions: Bool { !isSmall && !entry.isInSession }

    var body: some View {
        Group {
            switch widgetFamily {
            case .accessoryCircular:
                GuidedPrayerAccessoryCircular(entry: entry)
            case .accessoryRectangular:
                GuidedPrayerAccessoryRectangular(entry: entry, text: text)
            case .accessoryInline:
                GuidedPrayerAccessoryInline(entry: entry, text: text)
            default:
                homeScreenContent
            }
        }
        .widgetURL(GuidedPrayerLaunch.setup.url)
        .containerBackground(for: .widget) {
            switch widgetFamily {
            case .accessoryCircular, .accessoryRectangular, .accessoryInline:
                Color.clear
            default:
                if usesPrayerScene {
                    GuidedPrayerWidgetScene(date: entry.date, usesLandscape: !isSmall, isLarge: isLarge)
                } else {
                    WidgetBackgroundView(style: backgroundStyle)
                }
            }
        }
    }

    private var homeScreenContent: some View {
        VStack(alignment: .leading, spacing: isLarge ? 10 : 6) {
            header

            Spacer(minLength: 0)

            status

            if isLarge {
                largeMiddle
                Spacer(minLength: 0)
            }

            if isSmall {
                GuidedPrayerWeekDots(week: entry.week, color: primaryTextColor, showsLabels: false)
            } else if !isLarge {
                mediumFooter
            } else {
                largeFooter
            }
        }
        .padding(isLarge ? 20 : 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image(systemName: "hands.sparkles.fill")
                .foregroundStyle(Color.indigo)
                .widgetAccentable()
            Text(isSmall ? "Prayer" : "Guided Prayer")
                .foregroundStyle(secondaryTextColor)
                .lineLimit(1)
            Spacer(minLength: 4)
            if !isSmall, entry.streak > 1 {
                Label(entry.streak == 1 ? "1 day" : "\(entry.streak) days", systemImage: "flame.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(secondaryTextColor)
                    .lineLimit(1)
            }
        }
        .font((isSmall ? Font.caption : .subheadline).weight(.semibold))
    }

    private var status: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if entry.hasPrayedToday || entry.isInSession {
                    Image(systemName: text.symbol)
                        .foregroundStyle(Color.indigo)
                        .widgetAccentable()
                }
                Text(text.headline)
                    .foregroundStyle(primaryTextColor)
                    .lineLimit(isSmall ? 2 : 1)
                    .minimumScaleFactor(0.8)
            }
            .font(isSmall ? .headline.weight(.bold) : isLarge ? .title2.weight(.bold) : .title3.weight(.bold))

            // The large size shows its topics or counts below, so its line here names where they
            // come from.
            let listsTopics = isLarge && (entry.snapshot?.topicCount ?? 0) > 0 && !entry.hasPrayedToday && !entry.isInSession
            Text(listsTopics ? text.source : isSmall ? text.shortDetail : text.detail)
                .font(isSmall ? .caption : .subheadline)
                .foregroundStyle(secondaryTextColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitive(!listsTopics && !isSmall && text.detailIsPrivate)
        }
    }

    // MARK: Medium

    @ViewBuilder
    private var mediumFooter: some View {
        if showsActions {
            GuidedPrayerActions(
                hasPrayedToday: entry.hasPrayedToday,
                color: primaryTextColor,
                usesGlass: usesPrayerScene
            )
        } else if let verse = entry.verse {
            GuidedPrayerWidgetVerse(line: verse.line, reference: verse.reference, isLarge: false, color: secondaryTextColor)
        }
    }

    // MARK: Large

    @ViewBuilder
    private var largeMiddle: some View {
        if let topics = entry.snapshot?.topics, !topics.isEmpty, !entry.hasPrayedToday, !entry.isInSession {
            // As many topics as fit: larger text and smaller phones show fewer, so nothing
            // pushes past the widget's edges.
            ViewThatFits(in: .vertical) {
                ForEach([4, 3, 2, 1], id: \.self) { shown in
                    GuidedPrayerTopicRows(
                        topics: topics,
                        total: entry.snapshot?.topicCount ?? topics.count,
                        datedToday: Set(entry.datedToday.compactMap(\.title)),
                        color: primaryTextColor,
                        shown: shown
                    )
                }
            }
        } else {
            let showsChips = !entry.showsTitles || entry.hasPrayedToday
            // The verse and the counts when both fit; otherwise the verse, then the counts.
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 10) {
                    largeVerse
                    if showsChips { GuidedPrayerChips(items: chips, color: primaryTextColor) }
                }
                largeVerse
                if showsChips { GuidedPrayerChips(items: chips, color: primaryTextColor) }
            }
        }
    }

    @ViewBuilder
    private var largeVerse: some View {
        if let verse = entry.verse {
            GuidedPrayerWidgetVerse(line: verse.line, reference: verse.reference, isLarge: true, color: secondaryTextColor)
                .padding(.top, 4)
        }
    }

    /// Counts only, for the large size.
    private var chips: [(symbol: String, text: String)] {
        var items: [(String, String)] = []
        if entry.hasPrayedToday {
            items.append(("clock.fill", "\(GuidedPrayerWidgetText.minutes(entry.todaySeconds)) today"))
        } else if let snapshot = entry.snapshot, snapshot.topicCount > 0, !entry.isInSession {
            items.append(("list.bullet", GuidedPrayerWidgetText.topics(snapshot.topicCount)))
            if let next = snapshot.nextSessionCount, next > 0 {
                items.append(("arrow.turn.down.right", "\(next) for next time"))
            }
            if !entry.datedToday.isEmpty {
                items.append(("calendar", entry.datedToday.count == 1 ? "1 event today" : "\(entry.datedToday.count) events today"))
            }
        }
        if let answered = text.answered {
            items.append(("checkmark.seal.fill", answered))
        }
        return items
    }

    private var largeFooter: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                GuidedPrayerWeekDots(week: entry.week, color: primaryTextColor, showsLabels: true)
                Spacer(minLength: 0)
                if let line = text.reminder ?? weekLine {
                    // A bell and the time alone when "Reminder at …" doesn't fit.
                    ViewThatFits(in: .horizontal) {
                        Text(line)
                            .fixedSize()
                        if let reminder = entry.nextReminderToday, !entry.hasPrayedToday {
                            Label(reminder.formatted(date: .omitted, time: .shortened), systemImage: "bell.fill")
                                .fixedSize()
                        }
                        Text(line)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(secondaryTextColor)
                }
            }
            if showsActions {
                GuidedPrayerActions(
                    hasPrayedToday: entry.hasPrayedToday,
                    color: primaryTextColor,
                    usesGlass: usesPrayerScene
                )
            }
        }
    }

    private var weekLine: String? {
        entry.weekSeconds >= 60 ? "\(GuidedPrayerWidgetText.minutes(entry.weekSeconds)) this week" : nil
    }
}

// MARK: - Pieces

/// One dot for each of the last seven days, filled on the days prayed. Today is the last.
private struct GuidedPrayerWeekDots: View {
    let week: [(day: Date, prayed: Bool)]
    let color: Color
    let showsLabels: Bool

    var body: some View {
        HStack(spacing: showsLabels ? 8 : 5) {
            ForEach(week, id: \.day) { day in
                VStack(spacing: 3) {
                    Circle()
                        .fill(day.prayed ? color : color.opacity(0.18))
                        .overlay {
                            if Calendar.current.isDateInToday(day.day) && !day.prayed {
                                Circle().strokeBorder(color.opacity(0.7), lineWidth: 1.5)
                            }
                        }
                        .frame(width: showsLabels ? 12 : 9, height: showsLabels ? 12 : 9)
                        .widgetAccentable(day.prayed)
                    if showsLabels {
                        Text(day.day.formatted(.dateTime.weekday(.narrow)))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(color.opacity(0.65))
                            .fixedSize()
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Prayed \(week.filter(\.prayed).count) of the last 7 days")
    }
}

/// The ways to start, each opening the app straight into it.
private struct GuidedPrayerActions: View {
    let hasPrayedToday: Bool
    let color: Color
    let usesGlass: Bool

    /// How much each button says, from the full labels down to icons beside Begin.
    private enum Fit: CaseIterable {
        case full
        case short
        case icons
    }

    var body: some View {
        // The widest row that fits, so larger text or a narrower widget never pushes the
        // buttons past the widget's edges.
        ViewThatFits(in: .horizontal) {
            ForEach(Fit.allCases, id: \.self) { fit in
                row(fit)
            }
        }
        .font(.caption.weight(.semibold))
    }

    private func row(_ fit: Fit) -> some View {
        HStack(spacing: fit == .full ? 8 : 6) {
            action(hasPrayedToday ? "Pray Again" : "Begin", symbol: "play.fill", launch: .guided(minutes: nil), isPrimary: true)
            // After praying, a second guided session is just Pray Again.
            if !hasPrayedToday {
                action("5 min", symbol: "timer", launch: .guided(minutes: 5), showsTitle: fit != .icons)
            }
            action(fit == .full ? "10-min Timer" : "Timer", symbol: "clock", launch: .timer(minutes: 10), showsTitle: fit != .icons)
            Spacer(minLength: 0)
        }
    }

    private func action(
        _ title: String,
        symbol: String,
        launch: GuidedPrayerLaunch,
        isPrimary: Bool = false,
        showsTitle: Bool = true
    ) -> some View {
        Link(destination: launch.url) {
            Label(title, systemImage: symbol)
                .labelStyle(GuidedPrayerActionLabelStyle(showsTitle: showsTitle, title: title))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(color)
                .padding(.horizontal, showsTitle ? 11 : 9)
                .padding(.vertical, 7)
                .background {
                    Capsule()
                        .fill(color.opacity(isPrimary ? 0.26 : 0.14))
                        .widgetAccentable(isPrimary)
                }
        }
    }
}

/// The title and icon, or the icon alone when space is tight. The title stays for VoiceOver.
private struct GuidedPrayerActionLabelStyle: LabelStyle {
    let showsTitle: Bool
    let title: String

    func makeBody(configuration: Configuration) -> some View {
        if showsTitle {
            Label(configuration)
                .labelStyle(.titleAndIcon)
        } else {
            configuration.icon
                .accessibilityLabel(title)
        }
    }
}

/// The next session's first topics, each opening a session for just that topic.
private struct GuidedPrayerTopicRows: View {
    let topics: [GuidedPrayerWidgetSnapshot.Topic]
    let total: Int
    let datedToday: Set<String>
    let color: Color
    /// How many topics to name before "+N more".
    var shown = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(topics.prefix(shown), id: \.id) { topic in
                Link(destination: GuidedPrayerLaunch.topic(id: topic.id).url) {
                    HStack(spacing: 8) {
                        Image(systemName: topic.symbol)
                            .font(.caption)
                            .frame(width: 18)
                            .foregroundStyle(color.opacity(0.75))
                            .widgetAccentable()
                        Text(topic.title)
                            .font(.subheadline)
                            .foregroundStyle(color)
                            .lineLimit(1)
                            .privacySensitive()
                        if datedToday.contains(topic.title) {
                            Text("Today")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(color.opacity(0.8))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(color.opacity(0.16)))
                        }
                    }
                }
            }
            if total > min(shown, topics.count) {
                Text("+\(total - min(shown, topics.count)) more")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color.opacity(0.65))
                    .padding(.leading, 26)
            }
        }
        .padding(.top, 2)
    }
}

/// Small counts, such as "6 topics" and "2 answered this month", for the large size.
private struct GuidedPrayerChips: View {
    let items: [(symbol: String, text: String)]
    let color: Color

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items, id: \.text) { item in
                    Label(item.text, systemImage: item.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color.opacity(0.85))
                        .lineLimit(1)
                }
            }
        }
    }
}

private struct GuidedPrayerWidgetVerse: View {
    let line: String
    let reference: String
    let isLarge: Bool
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("“\(line)”")
                .font(isLarge ? .callout : .caption)
                .italic()
                .foregroundStyle(color)
                .lineLimit(isLarge ? 3 : 2)
                .fixedSize(horizontal: false, vertical: true)
            Text(reference)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(color.opacity(0.8))
        }
    }
}

// MARK: - Lock Screen

/// The last seven days as a ring, with a check once today is prayed.
private struct GuidedPrayerAccessoryCircular: View {
    let entry: GuidedPrayerEntry

    var body: some View {
        let prayedDays = entry.week.filter(\.prayed).count
        Gauge(value: Double(prayedDays), in: 0...7) {
            Image(systemName: "hands.sparkles.fill")
        } currentValueLabel: {
            if entry.hasPrayedToday {
                Image(systemName: "checkmark")
                    .font(.title3.weight(.bold))
            } else if entry.streak > 0 {
                Text("\(entry.streak)")
            } else {
                Image(systemName: "hands.sparkles.fill")
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
        .accessibilityLabel(entry.hasPrayedToday ? "Prayed today" : "Not prayed yet today")
        .accessibilityValue("\(prayedDays) of the last 7 days, \(entry.streak)-day streak")
    }
}

/// Status and counts only; topic titles never appear on the Lock Screen.
private struct GuidedPrayerAccessoryRectangular: View {
    let entry: GuidedPrayerEntry
    let text: GuidedPrayerWidgetText

    private var detail: String {
        if entry.isInSession { return "Tap to return" }
        if entry.hasPrayedToday {
            return text.streak ?? "\(GuidedPrayerWidgetText.minutes(entry.todaySeconds)) today"
        }
        return text.reminder ?? text.countSummary
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label("Prayer", systemImage: "hands.sparkles.fill")
                .font(.headline)
                .widgetAccentable()
            Text(text.headline)
                .font(.subheadline.weight(.semibold))
            Text(detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GuidedPrayerAccessoryInline: View {
    let entry: GuidedPrayerEntry
    let text: GuidedPrayerWidgetText

    private var line: String {
        if entry.isInSession { return "In prayer" }
        if entry.hasPrayedToday {
            return text.streak.map { "Prayed today · \($0)" } ?? "Prayed today"
        }
        guard let count = entry.snapshot?.topicCount, count > 0 else { return "A moment to pray?" }
        return "Pray · \(GuidedPrayerWidgetText.topics(count))"
    }

    var body: some View {
        Label(line, systemImage: entry.hasPrayedToday ? "checkmark.circle.fill" : "hands.sparkles.fill")
    }
}

// MARK: - Scene

/// A lightweight version of the current Guided Prayer scene, composed for glanceable widgets.
private struct GuidedPrayerWidgetScene: View {
    let date: Date
    let usesLandscape: Bool
    var isLarge = false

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
                    .fill(LinearGradient(colors: time.waterColors, startPoint: .top, endPoint: .bottom))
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

struct GuidedPrayerWidget: Widget {
    let kind = "GuidedPrayerWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: GuidedPrayerWidgetAppearanceIntent.self,
            provider: GuidedPrayerProvider()
        ) { entry in
            GuidedPrayerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Guided Prayer")
        .description("Your prayer week at a glance, with quick ways to begin.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline
        ])
    }
}

/// A Control Center and Lock Screen button that opens a guided prayer session.
struct StartPrayerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartPrayerControl") {
            ControlWidgetButton(action: OpenGuidedPrayerIntent(target: .session)) {
                Label("Pray", systemImage: "hands.sparkles.fill")
            }
        }
        .displayName("Start Prayer")
        .description("Begin a guided prayer.")
    }
}

private extension GuidedPrayerWidgetSnapshot {
    static var sample: GuidedPrayerWidgetSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var snapshot = GuidedPrayerWidgetSnapshot(
            topicCount: 6,
            lastPrayedDay: calendar.date(byAdding: .day, value: -1, to: today),
            inSessionUntil: nil,
            verses: [Verse(day: today, line: "Bring your needs to God and pray for one another.", reference: "James 5:16")]
        )
        snapshot.prayThrough = "suggested"
        snapshot.nextSessionCount = 2
        snapshot.streak = 4
        snapshot.days = (0..<14).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            return Day(day: day, seconds: offset == 0 || offset == 5 ? 0 : 600)
        }
        snapshot.reminders = calendar.date(bySettingHour: 20, minute: 0, second: 0, of: today).map { [$0] }
        snapshot.dated = [Dated(day: today, title: nil)]
        snapshot.answeredDays = [today]
        return snapshot
    }

    /// The sample with titles, as when the person has allowed them.
    static var sampleWithTitles: GuidedPrayerWidgetSnapshot {
        var snapshot = sample
        let today = Calendar.current.startOfDay(for: Date())
        snapshot.dated = [Dated(day: today, title: "Dad’s surgery")]
        snapshot.topics = [
            Topic(id: "1", title: "Dad’s surgery", symbol: "cross.case.fill"),
            Topic(id: "2", title: "Job search", symbol: "briefcase.fill"),
            Topic(id: "3", title: "Sarah and the kids", symbol: "heart.fill"),
            Topic(id: "4", title: "Our church", symbol: "building.columns.fill"),
            Topic(id: "5", title: "Patience", symbol: "leaf.fill")
        ]
        return snapshot
    }

    /// After praying today.
    static var samplePrayed: GuidedPrayerWidgetSnapshot {
        var snapshot = sampleWithTitles
        let today = Calendar.current.startOfDay(for: Date())
        snapshot = GuidedPrayerWidgetSnapshot(
            topicCount: snapshot.topicCount,
            lastPrayedDay: today,
            inSessionUntil: nil,
            verses: snapshot.verses,
            prayThrough: snapshot.prayThrough,
            nextSessionCount: 0,
            streak: 5,
            days: snapshot.days?.map { Calendar.current.isDate($0.day, inSameDayAs: today) ? Day(day: $0.day, seconds: 720) : $0 },
            reminders: nil,
            dated: snapshot.dated,
            answeredDays: snapshot.answeredDays,
            prayedFor: PrayedFor(day: today, count: 5, titles: ["Dad’s surgery", "Job search", "Sarah and the kids", "Our church", "Patience"]),
            topics: snapshot.topics
        )
        return snapshot
    }
}

#if DEBUG
#Preview("Guided Prayer – medium", as: .systemMedium) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sampleWithTitles, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – small", as: .systemSmall) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – large", as: .systemLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sampleWithTitles, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "midnight")
}

#Preview("Guided Prayer – extra large", as: .systemExtraLarge) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – Lock Screen rectangular", as: .accessoryRectangular) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}

#Preview("Guided Prayer – Lock Screen circular", as: .accessoryCircular) {
    GuidedPrayerWidget()
} timeline: {
    GuidedPrayerEntry(date: .now, snapshot: .sample, backgroundStyleRaw: "prayerScene")
    GuidedPrayerEntry(date: .now, snapshot: .samplePrayed, backgroundStyleRaw: "prayerScene")
}
#endif
