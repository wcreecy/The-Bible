import SwiftData
import SwiftUI
import WidgetKit

/// Copies what the Guided Prayer widget shows into the app group, since the widget can't read
/// the app's data. Titles are written only after the person explicitly opts in, and never while
/// the prayer list is locked.
@MainActor
enum GuidedPrayerWidgetMirror {
    static let key = "guidedPrayerWidget"
    static let widgetKind = "GuidedPrayerWidget"

    /// A session is shown as under way for at most this long, so a session the app never got to
    /// close (it was quit or killed) doesn't read "In session" all day.
    static let sessionLifetime: TimeInterval = 2 * 60 * 60

    /// How many days of verses to write, so the widget can change verses at midnight on its own.
    private static let verseDays = 7

    /// What the widget reads. Keep in step with `GuidedPrayerWidgetSnapshot` in the widget.
    struct Snapshot: Codable, Equatable {
        struct Verse: Codable, Equatable {
            /// The start of the day the verse is for.
            let day: Date
            let line: String
            let reference: String
        }

        /// Requests that would be prayed through, as a count only.
        let topicCount: Int
        /// The latest day with enough prayer recorded to count, as a start of day.
        let lastPrayedDay: Date?
        /// Set while a session is open; the widget stops saying "In session" after this.
        let inSessionUntil: Date?
        /// Optional request titles, present only when glanceable titles are explicitly enabled.
        let topicTitles: [String]?
        let verses: [Verse]
    }

    static func update(topicCount: Int, topicTitles: [String]? = nil, isInSession: Bool, now: Date = Date()) {
        guard let shared = UserDefaults(suiteName: "group.bible.app") else { return }
        let previous = shared.data(forKey: key).flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }

        // Keep an unexpired time while the same session continues, so nothing is rewritten.
        var sessionEnd: Date?
        if isInSession {
            sessionEnd = previous?.inSessionUntil.flatMap { $0 > now ? $0 : nil } ?? now.addingTimeInterval(sessionLifetime)
        }

        let snapshot = Snapshot(
            topicCount: topicCount,
            lastPrayedDay: lastPrayedDay(),
            inSessionUntil: sessionEnd,
            topicTitles: topicTitles,
            verses: verses(from: now)
        )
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
/// prayer time is recorded, when requests change, and when a session opens or closes.
struct GuidedPrayerWidgetSync: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var sessions = PrayerSessionPresenter.shared
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil }) private var activeTopics: [PrayerTopic]

    private var isInSession: Bool {
        sessions.activeSession != nil || sessions.resumableSession != nil
    }

    func body(content: Content) -> some View {
        content
            .onAppear(perform: refresh)
            .onChange(of: scenePhase) { _, _ in refresh() }
            .onChange(of: activeTopics.count) { _, _ in refresh() }
            .onChange(of: isInSession) { _, _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: .prayerStatsUpdated)) { _ in refresh() }
    }

    private func refresh() {
        let titles = PrayerPrivacyLock.shared.canShowTitles
            ? Array(activeTopics.prefix(3).map(\.title))
            : nil
        GuidedPrayerWidgetMirror.update(topicCount: activeTopics.count, topicTitles: titles, isInSession: isInSession)
    }
}
