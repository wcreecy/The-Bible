import SwiftData
import SwiftUI
import WidgetKit

/// Copies what the Guided Prayer widget shows into the app group, since the widget can't read
/// the app's data. Titles are written only after the person explicitly opts in, and never while
/// the prayer list is locked. Everything else is counts, minutes, and dates.
@MainActor
enum GuidedPrayerWidgetMirror {
    static let key = "guidedPrayerWidget"
    static let widgetKind = "GuidedPrayerWidget"

    /// A session is shown as under way for at most this long, so a session the app never got to
    /// close (it was quit or killed) doesn't read "In session" all day.
    static let sessionLifetime: TimeInterval = 2 * 60 * 60

    /// How many days of verses to write, so the widget can change verses at midnight on its own.
    private static let verseDays = 7
    /// Days of prayer time written, enough for the widget's week of dots for a few days.
    private static let historyDays = 14
    /// How many topics the widget can list, for the large size.
    private static let maxTopics = 5

    /// What the widget reads. Keep in step with `GuidedPrayerWidgetSnapshot` in the widget.
    /// Fields added after the first version are optional, so an older snapshot still decodes.
    struct Snapshot: Codable, Equatable {
        struct Verse: Codable, Equatable {
            /// The start of the day the verse is for.
            let day: Date
            let line: String
            let reference: String
        }

        /// Prayer time recorded on one day.
        struct Day: Codable, Equatable {
            /// The start of the day.
            let day: Date
            let seconds: Int
        }

        /// A topic the next session prays through. Written only when titles are allowed.
        struct Topic: Codable, Equatable {
            let id: String
            let title: String
            let symbol: String
        }

        /// A topic with an event date in the coming week. The title is nil unless titles are allowed.
        struct Dated: Codable, Equatable {
            /// The start of the event's day.
            let day: Date
            let title: String?
        }

        /// The topics prayed for on one day. Titles are nil unless titles are allowed.
        struct PrayedFor: Codable, Equatable {
            /// The start of the day.
            let day: Date
            let count: Int
            let titles: [String]?
        }

        /// Topics the next guided session would pray through, as a count only.
        let topicCount: Int
        /// The latest day with enough prayer recorded to count, as a start of day.
        let lastPrayedDay: Date?
        /// Set while a session is open; the widget stops saying "In session" after this.
        let inSessionUntil: Date?
        let verses: [Verse]
        /// `PrayThroughMode.rawValue` of what the next session prays through.
        var prayThrough: String?
        /// Topics marked Next Session, which join whatever is chosen.
        var nextSessionCount: Int?
        /// The streak as of `lastPrayedDay`, so it holds through the following day.
        var streak: Int?
        /// The last `historyDays` days of prayer time.
        var days: [Day]?
        /// Upcoming prayer reminders, soonest first.
        var reminders: [Date]?
        /// Topics with an event date from today through the next week.
        var dated: [Dated]?
        /// The days topics were answered over the last two months.
        var answeredDays: [Date]?
        /// Topics prayed for today.
        var prayedFor: PrayedFor?
        /// The next session's first topics. Present only when titles are explicitly enabled.
        var topics: [Topic]?
    }

    static func update(
        topics allTopics: [PrayerTopic],
        showsTitles: Bool,
        isInSession: Bool,
        now: Date = Date()
    ) {
        guard let shared = UserDefaults(suiteName: "group.bible.app") else { return }
        let previous = shared.data(forKey: key).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)

        // Keep an unexpired time while the same session continues, so nothing is rewritten.
        var sessionEnd: Date?
        if isInSession {
            sessionEnd = previous?.inSessionUntil.flatMap { $0 > now ? $0 : nil } ?? now.addingTimeInterval(sessionLifetime)
        }

        // The same topics the Home timer card counts, so the two always agree.
        let selection = PrayerSessionLauncher.guidedSelection()
        let sessionTopics = PrayerSessionBuilder.topics(for: selection, from: allTopics, now: now, calendar: calendar)
        let mode = PrayerSessionBuilder.fallsBackToSuggestions(for: selection, from: allTopics, now: now)
            ? PrayThroughMode.suggested
            : selection.mode
        let active = allTopics.filter(\.isActive)

        let weekAhead = calendar.date(byAdding: .day, value: 8, to: today) ?? today
        let dated = active
            .compactMap { topic -> Snapshot.Dated? in
                guard let date = topic.eventDate, date >= today, date < weekAhead else { return nil }
                return Snapshot.Dated(day: calendar.startOfDay(for: date), title: showsTitles ? topic.title : nil)
            }
            .sorted { $0.day < $1.day }

        let twoMonthsAgo = calendar.date(byAdding: .month, value: -2, to: today) ?? today
        let answeredDays = allTopics
            .compactMap(\.answeredAt)
            .filter { $0 >= twoMonthsAgo }
            .map { calendar.startOfDay(for: $0) }
            .sorted()

        let prayedToday = PrayerSessionBuilder.inListOrder(allTopics.filter { topic in
            topic.lastPrayedAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        })

        let stats = PrayerStatsStore.shared
        var snapshot = Snapshot(
            topicCount: sessionTopics.count,
            lastPrayedDay: lastPrayedDay(),
            inSessionUntil: sessionEnd,
            verses: verses(from: now)
        )
        snapshot.prayThrough = mode.rawValue
        snapshot.nextSessionCount = active.filter(\.isForNextSession).count
        snapshot.streak = stats.summary(now: now).currentStreak
        snapshot.days = days(endingOn: today, calendar: calendar)
        snapshot.reminders = reminderDates(after: now, calendar: calendar)
        snapshot.dated = dated
        snapshot.answeredDays = answeredDays
        snapshot.prayedFor = prayedToday.isEmpty ? nil : Snapshot.PrayedFor(
            day: today,
            count: prayedToday.count,
            titles: showsTitles ? prayedToday.map(\.title) : nil
        )
        if showsTitles {
            snapshot.topics = sessionTopics.prefix(maxTopics).map {
                Snapshot.Topic(id: $0.identifier, title: $0.title, symbol: $0.category.systemImage)
            }
        }

        guard snapshot != previous, let data = try? JSONEncoder().encode(snapshot) else { return }
        shared.set(data, forKey: key)
        DebouncedWidgetReloader.shared.reload(kind: widgetKind)
    }

    private static func lastPrayedDay() -> Date? {
        let minimum = PrayerStatsStore.minimumStreakSeconds
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return PrayerStatsStore.shared.dailySeconds()
            .filter { $0.value >= minimum }
            .compactMap { formatter.date(from: $0.key) }
            .max()
    }

    /// Prayer time on each of the last `historyDays` days, oldest first.
    private static func days(endingOn today: Date, calendar: Calendar) -> [Snapshot.Day] {
        let totals = PrayerStatsStore.shared.dailySeconds()
        return (0..<historyDays).reversed().compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: -offset, to: today) else { return nil }
            let seconds = totals[BibleStatsStore.isoDateString(day, calendar: calendar), default: 0]
            return Snapshot.Day(day: day, seconds: seconds)
        }
    }

    /// The next few times a prayer reminder goes off, over the coming week.
    private static func reminderDates(after now: Date, calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        let upcomingDays = (0...7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        var dates: [Date] = []
        for reminder in PrayerReminderStore.shared.reminders {
            let plan = PrayerReminderPlanner.plan(for: reminder, now: now, calendar: calendar)
            for day in upcomingDays where plan.repeatingWeekdays.contains(calendar.component(.weekday, from: day)) {
                if let date = reminder.fireDate(on: day, calendar: calendar) {
                    dates.append(date)
                }
            }
            dates += plan.oneOffDates
        }
        return Array(dates.filter { $0 > now }.sorted().prefix(8))
    }

    /// The prayer verse for each of the next few days, the same one the Home card shows.
    private static func verses(from now: Date) -> [Snapshot.Verse] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        return (0..<verseDays).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let opening = PrayerScriptureCatalog.shared.welcome(on: day, calendar: calendar) else { return nil }
            return Snapshot.Verse(day: day, line: opening.line, reference: opening.reference)
        }
    }
}

/// Keeps the Guided Prayer widget current: when the app opens or goes to the background, when
/// prayer time is recorded, when topics or reminders change, when a session opens or closes,
/// and when the person changes whether titles can be shown.
struct GuidedPrayerWidgetSync: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false
    @AppStorage(AppStorageKey.locksPrayerList) private var locksPrayerList = false
    /// Changes here or on another device change which topics the next session has.
    @AppStorage(AppStorageKey.prayThroughSelection) private var prayThroughData: Data?
    @State private var sessions = PrayerSessionPresenter.shared
    @State private var reminders = PrayerReminderStore.shared
    @Query private var topics: [PrayerTopic]

    private var isInSession: Bool {
        sessions.activeSession != nil || sessions.resumableSession != nil
    }

    /// Changes whenever something the widget shows about a topic changes.
    private var topicsSignature: [String] {
        topics.map { topic in
            [
                topic.identifier,
                topic.title,
                topic.updatedAt?.timeIntervalSinceReferenceDate.description ?? "",
                topic.lastPrayedAt?.timeIntervalSinceReferenceDate.description ?? "",
                topic.answeredAt == nil ? "" : "a",
                topic.archivedAt == nil ? "" : "r",
                topic.isForNextSession ? "n" : ""
            ].joined(separator: "|")
        }
    }

    func body(content: Content) -> some View {
        content
            .onAppear(perform: refresh)
            .onChange(of: scenePhase) { _, _ in refresh() }
            .onChange(of: topicsSignature) { _, _ in refresh() }
            .onChange(of: isInSession) { _, _ in refresh() }
            .onChange(of: reminders.reminders) { _, _ in refresh() }
            .onChange(of: showsTitles) { _, _ in refresh() }
            .onChange(of: locksPrayerList) { _, _ in refresh() }
            .onChange(of: prayThroughData) { _, _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .prayerStatsUpdated)) { _ in refresh() }
    }

    private func refresh() {
        GuidedPrayerWidgetMirror.update(
            topics: topics,
            showsTitles: PrayerPrivacyLock.shared.canShowTitles,
            isInSession: isInSession
        )
    }
}
