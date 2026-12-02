import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Text

/// The words the widget shows, shared by every size. Topic titles appear only when the
/// snapshot carries them, which the person must have turned on.
struct GuidedPrayerWidgetText {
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
struct GuidedPrayerWeekDots: View {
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
struct GuidedPrayerActions: View {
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
struct GuidedPrayerActionLabelStyle: LabelStyle {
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
struct GuidedPrayerTopicRows: View {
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
struct GuidedPrayerChips: View {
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

struct GuidedPrayerWidgetVerse: View {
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
struct GuidedPrayerAccessoryCircular: View {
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
struct GuidedPrayerAccessoryRectangular: View {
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

struct GuidedPrayerAccessoryInline: View {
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
