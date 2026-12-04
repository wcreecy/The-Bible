import AppIntents
import Foundation
import SwiftUI
import WidgetKit
import OSLog

private let verseWidgetLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "The Bible Widgets",
    category: "VerseWidgetTimeline"
)

enum VerseWidgetBackgroundOption: String, AppEnum {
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

    static var caseDisplayRepresentations: [VerseWidgetBackgroundOption: DisplayRepresentation] {
        [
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

    var resolvedRawValue: String { rawValue }
}

struct VerseWidgetAppearanceIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget Appearance"
    static var description = IntentDescription(
        "Choose a background for this widget."
    )

    @Parameter(title: "Background", default: .black)
    var background: VerseWidgetBackgroundOption
}

struct VerseWidgetEntry: TimelineEntry {
    let date: Date
    let text: String
    let book: String
    let chapter: Int
    let verse: Int
    let fontColor: Color
    let backgroundStyleRaw: String
    /// Tells Smart Rotate when this widget belongs at the top of a stack.
    var relevance: TimelineEntryRelevance? = nil

    /// The heading reads "Word of the Night" from this hour until `morningHour`.
    static let eveningHour = 18
    static let morningHour = 5

    static func isEvening(_ date: Date, calendar: Calendar = .current) -> Bool {
        let hour = calendar.component(.hour, from: date)
        return hour >= eveningHour || hour < morningHour
    }
}

struct VerseProvider: AppIntentTimelineProvider {
    typealias Entry = VerseWidgetEntry
    typealias Intent = VerseWidgetAppearanceIntent

    func placeholder(in context: Context) -> Entry {
        Entry(
            date: Date(),
            text: "For God so loved the world...",
            book: "John",
            chapter: 3,
            verse: 16,
            fontColor: .primary,
            backgroundStyleRaw: VerseWidgetBackgroundOption.black.rawValue
        )
    }

    func snapshot(for configuration: Intent, in context: Context) async -> Entry {
        loadCurrentEntry(configuration: configuration)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry> {
        let now = Date()
        let refresh = nextAutoRefreshDate(from: now)
        verseWidgetLogger.debug("Built Verse widget timeline; next refresh interval=\(refresh.timeIntervalSince(now), privacy: .public)s.")

        // A new verse is worth surfacing for a few hours, then the widget settles back.
        let changedAt = UserDefaults(suiteName: AppIdentifiers.appGroup)?.object(forKey: AppStorageKey.verseOfDayChangedAt) as? Date
        let boostEnd = changedAt?.addingTimeInterval(Self.newVerseBoost)

        // The verse only changes at `refresh`, but the heading switches between Verse of the Day
        // and Word of the Night on its own schedule, so each switch needs an entry too.
        var dates: Set<Date> = [now]
        if let boostEnd, boostEnd > now, boostEnd < refresh {
            dates.insert(boostEnd)
        }
        dates.formUnion(headingChangeDates(after: now, before: refresh))

        let entries = dates.sorted().map { date in
            var entry = loadCurrentEntry(configuration: configuration, date: date)
            if let boostEnd, boostEnd > date {
                entry.relevance = TimelineEntryRelevance(
                    score: Self.newVerseScore,
                    duration: boostEnd.timeIntervalSince(date)
                )
            } else {
                entry.relevance = TimelineEntryRelevance(score: Self.restingScore)
            }
            return entry
        }
        return Timeline(entries: entries, policy: .after(refresh))
    }

    /// Each evening and morning start between `start` and `end`, when the heading changes.
    private func headingChangeDates(after start: Date, before end: Date) -> [Date] {
        let calendar = Calendar.current
        let firstDay = calendar.startOfDay(for: start)
        // A timeline lasts at most about a day, so three days covers every switch in it.
        return (0...2).flatMap { dayOffset -> [Date] in
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: firstDay) else { return [] }
            return [VerseWidgetEntry.morningHour, VerseWidgetEntry.eveningHour].compactMap {
                calendar.date(bySettingHour: $0, minute: 0, second: 0, of: day)
            }
        }
        .filter { $0 > start && $0 < end }
    }

    /// Relevance scores are compared only with this app's other widgets.
    private static let restingScore: Float = 10
    private static let newVerseScore: Float = 70
    private static let newVerseBoost: TimeInterval = 3 * 60 * 60

    private func loadCurrentEntry(configuration: Intent, date: Date = Date()) -> Entry {
        let shared = UserDefaults(suiteName: AppIdentifiers.appGroup)
        let book = shared?.string(forKey: AppStorageKey.verseOfDayBook) ?? "John"
        let chapter = shared?.integer(forKey: AppStorageKey.verseOfDayChapter) ?? 1
        let verse = shared?.integer(forKey: AppStorageKey.verseOfDayNumber) ?? 1
        let text = shared?.string(forKey: AppStorageKey.verseOfDayText) ?? "For God so loved the world..."

        return Entry(
            date: date,
            text: text,
            book: book,
            chapter: chapter,
            verse: verse,
            fontColor: .primary,
            backgroundStyleRaw: configuration.background.resolvedRawValue
        )
    }

    private func nextAutoRefreshDate(from now: Date = Date()) -> Date {
        let defaults = UserDefaults(suiteName: AppIdentifiers.appGroup)
        let frequency = defaults?.string(forKey: AppStorageKey.verseOfDayRefreshFrequency) ?? "custom"
        let h1 = defaults?.object(forKey: AppStorageKey.verseOfDayRefresh1Hour) as? Int ?? 6
        let m1 = defaults?.object(forKey: AppStorageKey.verseOfDayRefresh1Minute) as? Int ?? 0
        let h2 = defaults?.object(forKey: AppStorageKey.verseOfDayRefresh2Hour) as? Int ?? 18
        let m2 = defaults?.object(forKey: AppStorageKey.verseOfDayRefresh2Minute) as? Int ?? 0
        verseWidgetLogger.debug("Read Verse widget schedule; frequency=\(frequency, privacy: .public), first=\(h1, privacy: .public):\(m1, privacy: .public), second=\(h2, privacy: .public):\(m2, privacy: .public).")

        func dateForToday(hour: Int, minute: Int, from date: Date) -> Date? {
            let calendar = Calendar.current
            let base = calendar.dateComponents([.year, .month, .day], from: date)
            return calendar.date(
                from: DateComponents(
                    year: base.year,
                    month: base.month,
                    day: base.day,
                    hour: hour,
                    minute: minute,
                    second: 0
                )
            )
        }

        let calendar = Calendar.current
        if frequency == "hourly" {
            let startOfHour = calendar.dateInterval(of: .hour, for: now)?.start ?? now
            return calendar.date(byAdding: .hour, value: 1, to: startOfHour)
                ?? now.addingTimeInterval(3_600)
        }

        guard let firstRefresh = dateForToday(hour: h1, minute: m1, from: now) else {
            return now.addingTimeInterval(3_600)
        }
        if now < firstRefresh {
            return firstRefresh
        }

        if frequency == "custom",
           let secondRefresh = dateForToday(hour: h2, minute: m2, from: now),
           now < secondRefresh {
            return secondRefresh
        }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        return dateForToday(hour: h1, minute: m1, from: tomorrow)
            ?? now.addingTimeInterval(86_400)
    }
}
