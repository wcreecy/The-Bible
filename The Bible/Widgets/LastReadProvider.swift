import AppIntents
import Foundation
import WidgetKit


enum LastReadWidgetBackgroundOption: String, AppEnum {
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

    static var caseDisplayRepresentations: [LastReadWidgetBackgroundOption: DisplayRepresentation] {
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

struct LastReadWidgetAppearanceIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Widget Appearance"
    static var description = IntentDescription(
        "Choose a background for this widget."
    )

    @Parameter(title: "Background", default: .black)
    var background: LastReadWidgetBackgroundOption
}

struct LastReadEntry: TimelineEntry {
    let date: Date
    /// True when the entry is the bookmark (an exact verse); false for the reading position.
    var isBookmark = false
    let text: String
    let book: String
    let chapter: Int
    let verse: Int
    /// The translation the text is in, such as "kjv".
    var translation = "kjv"
    /// The bookmark, shown as a row beside a reading position, such as "Psalms 23:1".
    var bookmarkReference: String?
    var bookmarkText: String?
    let backgroundStyleRaw: String
    /// Tells Smart Rotate when this widget belongs at the top of a stack.
    var relevance: TimelineEntryRelevance? = nil
}

/// When reading starts each day, shared through the app group so the Last Read widget
/// can rise to the top of a Smart Stack around the reader's usual time.
enum ReadingTimeHistory {
    private static let key = "readingStartMinutes"
    private static let daysKept = 14
    /// Fewer days than this isn't enough to call it a habit.
    private static let minimumDays = 3

    private static var shared: UserDefaults? { UserDefaults(suiteName: AppIdentifiers.appGroup) }

    /// Records the first reading of `date`'s day as minutes after midnight.
    static func recordReading(at date: Date, calendar: Calendar = .current) {
        guard let shared else { return }
        var history = shared.dictionary(forKey: key) as? [String: Int] ?? [:]
        let day = dayKey(for: date, calendar: calendar)
        guard history[day] == nil else { return }

        let parts = calendar.dateComponents([.hour, .minute], from: date)
        history[day] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        // Keys sort by date, so this keeps the most recent days.
        let recent = Set(history.keys.sorted().suffix(daysKept))
        shared.set(history.filter { recent.contains($0.key) }, forKey: key)
    }

    /// Whether reading has already started on `date`'s day on this device.
    static func hasRead(on date: Date, calendar: Calendar = .current) -> Bool {
        let history = shared?.dictionary(forKey: key) as? [String: Int] ?? [:]
        return history[dayKey(for: date, calendar: calendar)] != nil
    }

    /// The usual start time as minutes after midnight (the median of recent days),
    /// or nil until there are enough days to tell.
    static func usualStartMinutes() -> Int? {
        let history = shared?.dictionary(forKey: key) as? [String: Int] ?? [:]
        guard history.count >= minimumDays else { return nil }
        let sorted = history.values.sorted()
        return sorted[sorted.count / 2]
    }

    private static func dayKey(for date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 1970, parts.month ?? 1, parts.day ?? 1)
    }
}

struct LastReadProvider: AppIntentTimelineProvider {
    typealias Entry = LastReadEntry
    typealias Intent = LastReadWidgetAppearanceIntent

    func placeholder(in context: Context) -> Entry {
        Entry(
            date: Date(),
            isBookmark: true,
            text: "The LORD is my shepherd; I shall not want.",
            book: "Psalms",
            chapter: 23,
            verse: 1,
            backgroundStyleRaw: LastReadWidgetBackgroundOption.black.rawValue
        )
    }

    func snapshot(for configuration: Intent, in context: Context) async -> Entry {
        loadEntry(configuration: configuration)
    }

    func timeline(for configuration: Intent, in context: Context) async -> Timeline<Entry> {
        let now = Date()
        let refresh = Calendar.current.date(byAdding: .hour, value: 6, to: now)
            ?? now.addingTimeInterval(21_600)
        let entry = loadEntry(configuration: configuration, date: now)
        guard !entry.book.isEmpty else {
            return Timeline(entries: [entry], policy: .after(refresh))
        }

        let resting = TimelineEntryRelevance(score: Self.restingScore)
        guard let window = nextReadingWindow(after: now) else {
            return Timeline(entries: [entry.with(date: now, relevance: resting)], policy: .after(refresh))
        }

        // Same content throughout; only how strongly Smart Rotate favors it changes.
        var entries: [Entry] = []
        if window.contains(now) {
            let remaining = window.end.timeIntervalSince(now)
            entries.append(entry.with(date: now, relevance: TimelineEntryRelevance(score: Self.readingTimeScore, duration: remaining)))
        } else {
            entries.append(entry.with(date: now, relevance: resting))
            entries.append(entry.with(date: window.start, relevance: TimelineEntryRelevance(score: Self.readingTimeScore, duration: window.duration)))
        }
        entries.append(entry.with(date: window.end, relevance: resting))
        return Timeline(entries: entries, policy: .after(min(refresh, window.end)))
    }

    /// Relevance scores are compared only with this app's other widgets.
    private static let restingScore: Float = 10
    private static let readingTimeScore: Float = 60
    /// The boost starts a little before the usual time and lasts this long.
    private static let leadMinutes = 30
    private static let windowMinutes = 90

    /// The next window around the reader's usual start time, skipping today once
    /// reading has already started.
    private func nextReadingWindow(after now: Date) -> DateInterval? {
        guard let usual = ReadingTimeHistory.usualStartMinutes() else { return nil }
        let calendar = Calendar.current
        for dayOffset in 0...1 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: now)),
                  let start = calendar.date(byAdding: .minute, value: usual - Self.leadMinutes, to: day) else { continue }
            let window = DateInterval(start: start, duration: TimeInterval(Self.windowMinutes * 60))
            if window.end <= now { continue }
            if ReadingTimeHistory.hasRead(on: day, calendar: calendar) { continue }
            return window
        }
        return nil
    }

    private func loadEntry(configuration: Intent, date: Date = Date()) -> Entry {
        let backgroundStyleRaw = configuration.background.resolvedRawValue
        // The app works out Continue Reading, by the same rule as its Home card, and writes the
        // result here: the bookmark, or the chapter last read with the bookmark beside it.
        let shared = UserDefaults(suiteName: AppIdentifiers.appGroup)
        guard let kind = shared?.string(forKey: AppStorageKey.continueReadingKind) else {
            // Before the app has written a result (just after updating), show the reading position.
            return Entry(
                date: date,
                text: shared?.string(forKey: AppStorageKey.lastReadText) ?? "",
                book: shared?.string(forKey: AppStorageKey.lastReadBook) ?? "",
                chapter: shared?.integer(forKey: AppStorageKey.lastReadChapter) ?? 0,
                verse: shared?.integer(forKey: AppStorageKey.lastReadVerse) ?? 0,
                translation: shared?.string(forKey: AppStorageKey.bibleTranslation) ?? "kjv",
                backgroundStyleRaw: backgroundStyleRaw
            )
        }
        return Entry(
            date: date,
            isBookmark: kind == "bookmark",
            text: shared?.string(forKey: AppStorageKey.continueReadingText) ?? "",
            book: shared?.string(forKey: AppStorageKey.continueReadingBook) ?? "",
            chapter: shared?.integer(forKey: AppStorageKey.continueReadingChapter) ?? 0,
            verse: shared?.integer(forKey: AppStorageKey.continueReadingVerse) ?? 0,
            translation: shared?.string(forKey: AppStorageKey.continueReadingTranslation) ?? "kjv",
            bookmarkReference: shared?.string(forKey: AppStorageKey.continueReadingBookmarkReference),
            bookmarkText: shared?.string(forKey: AppStorageKey.continueReadingBookmarkText),
            backgroundStyleRaw: backgroundStyleRaw
        )
    }
}

private extension LastReadEntry {
    func with(date: Date, relevance: TimelineEntryRelevance) -> LastReadEntry {
        LastReadEntry(
            date: date,
            isBookmark: isBookmark,
            text: text,
            book: book,
            chapter: chapter,
            verse: verse,
            translation: translation,
            bookmarkReference: bookmarkReference,
            bookmarkText: bookmarkText,
            backgroundStyleRaw: backgroundStyleRaw,
            relevance: relevance
        )
    }
}
