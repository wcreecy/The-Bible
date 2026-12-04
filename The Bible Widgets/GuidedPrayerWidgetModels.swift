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
        if let sceneChange = PrayerTimeOfDay.nextChange(after: now, calendar: calendar) {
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
        UserDefaults(suiteName: AppIdentifiers.appGroup)?.data(forKey: AppStorageKey.guidedPrayerWidget)
            .flatMap { try? JSONDecoder().decode(GuidedPrayerWidgetSnapshot.self, from: $0) }
    }

    private func makeEntry(date: Date, snapshot: GuidedPrayerWidgetSnapshot? = nil, configuration: Intent) -> Entry {
        Entry(date: date, snapshot: snapshot ?? loadSnapshot(), backgroundStyleRaw: configuration.background.rawValue)
    }
}

/// Sample data for the widget placeholder and previews.
extension GuidedPrayerWidgetSnapshot {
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
