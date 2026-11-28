import Foundation
import OSLog

/// The verses and prompts shown in a prayer session, from the bundled `PrayerScripture.json`.
///
/// Scripture always comes from this catalog or from verses the person attached; the text is
/// read from the Bible in their chosen translation.
nonisolated struct PrayerScriptureCatalog: Decodable, Sendable {
    struct Opening: Decodable, Sendable, Hashable {
        let line: String
        let reference: String
        /// The times of day it's shown ("dawn", "day", "dusk", "night"); any time when absent.
        let times: [String]?
    }

    struct CategoryEntry: Decodable, Sendable {
        let id: String
        let prompt: String
        /// Lowercased words or phrases that suggest the category, such as "surgery".
        let keywords: [String]
        let verses: [String]
    }

    let welcome: [Opening]
    let closing: [String]
    let categories: [CategoryEntry]

    static let shared: PrayerScriptureCatalog = load()

    private static let logger = Logger(subsystem: "The Bible", category: "PrayerScripture")

    static func load(bundle: Bundle = .main) -> PrayerScriptureCatalog {
        guard let url = bundle.url(forResource: "PrayerScripture", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(PrayerScriptureCatalog.self, from: data) else {
            logger.error("PrayerScripture.json is missing or invalid.")
            return PrayerScriptureCatalog(welcome: [], closing: [], categories: [])
        }
        return catalog
    }

    func entry(for category: PrayerCategory) -> CategoryEntry? {
        categories.first { $0.id == category.rawValue }
    }

    // MARK: Choosing

    /// The category a topic's words point to, or nil when none match. Each keyword found
    /// counts once; ties go to the category listed first.
    ///
    /// Family words ("Mom", "Dad") usually say who a topic is for rather than what it's
    /// about, so Family is chosen only when nothing else matches: "Grief over Dad" is Comfort.
    func inferredCategory(for text: String) -> PrayerCategory? {
        let padded = " " + Self.normalized(text) + " "
        var best: (category: PrayerCategory, hits: Int)?
        var matchesFamily = false
        for entry in categories {
            guard let category = PrayerCategory(rawValue: entry.id) else { continue }
            let hits = entry.keywords.filter { padded.contains(" \($0) ") }.count
            guard hits > 0 else { continue }
            if category == .family {
                matchesFamily = true
            } else if hits > (best?.hits ?? 0) {
                best = (category, hits)
            }
        }
        return best?.category ?? (matchesFamily ? .family : nil)
    }

    /// The category whose verses and prompt a topic is shown with: its own, or for a
    /// General topic, whatever its title and notes suggest.
    func effectiveCategory(category: PrayerCategory, title: String, notes: String) -> PrayerCategory {
        guard category == .general else { return category }
        return inferredCategory(for: title + " " + notes) ?? .general
    }

    /// One topic waiting for its verse in `dealVerses`.
    struct VerseRequest: Sendable {
        let id: String
        /// Verses the person added to the topic; these are used instead of the category's.
        let attached: [String]
        let category: PrayerCategory
        /// Moves attached verses along one each time the topic is prayed for.
        let prayedCount: Int
    }

    /// Chooses each topic's verse for a session, keyed by request ID.
    ///
    /// Topics with verses of their own show those in turn. The rest are dealt from their
    /// category like cards: no verse is shown twice in a session (or alongside one in
    /// `taken`, such as the welcome verse) until a category runs out. Each category's deck is
    /// shuffled anew every cycle of days and dealt from a spot that moves one a day, so a
    /// topic prayed for daily sees every verse in its category before any comes back.
    func dealVerses(_ requests: [VerseRequest], day: Int, taken: Set<String> = []) -> [String: String] {
        var used = taken
        var dealt: [String: String] = [:]
        // How many topics each category has dealt to so far.
        var positions: [PrayerCategory: Int] = [:]

        for request in requests {
            if !request.attached.isEmpty {
                let reference = request.attached[Self.index(request.prayedCount, count: request.attached.count)]
                dealt[request.id] = reference
                used.insert(reference)
                continue
            }
            let category = entry(for: request.category) != nil ? request.category : .general
            let verses = entry(for: category)?.verses ?? []
            guard !verses.isEmpty else { continue }

            let deck = Self.deck(verses, category: category, cycle: day / verses.count)
            let position = positions[category, default: 0]
            positions[category] = position + 1
            let start = day % verses.count + position
            // The next unused verse from this topic's spot, or its own spot once all are used.
            let reference = (0..<deck.count)
                .lazy
                .map { deck[Self.index(start + $0, count: deck.count)] }
                .first { !used.contains($0) }
                ?? deck[Self.index(start, count: deck.count)]
            dealt[request.id] = reference
            used.insert(reference)
        }
        return dealt
    }

    /// `verses` in a shuffled order that's the same for a category and cycle on every device
    /// and launch, so a reopened session and the person's other devices agree.
    private static func deck(_ verses: [String], category: PrayerCategory, cycle: Int) -> [String] {
        var generator = SeededGenerator(seed: stableHash(category.rawValue) &+ UInt64(bitPattern: Int64(cycle)))
        return verses.shuffled(using: &generator)
    }

    /// FNV-1a. `String.hashValue` changes every launch, so it can't seed a repeatable shuffle.
    private static func stableHash(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf2_9ce4_8422_2325) { hash, byte in
            (hash ^ UInt64(byte)) &* 0x100_0000_01b3
        }
    }

    func prompt(for category: PrayerCategory) -> String? {
        entry(for: category)?.prompt ?? entry(for: .general)?.prompt
    }

    /// The opening for a day and time of day, the same one all day. Where there are openings
    /// written for the time (a morning verse at dawn, an evening one at dusk), days alternate
    /// between those and the general ones, so both are seen often.
    func welcome(on date: Date, timeOfDay: String? = nil, calendar: Calendar = .current) -> Opening? {
        let day = Self.dayNumber(date, calendar: calendar)
        let general = welcome.filter { $0.times == nil }
        let forTime = timeOfDay.map { time in welcome.filter { $0.times?.contains(time) == true } } ?? []
        let useTimeVerses = !forTime.isEmpty && (general.isEmpty || day % 2 == 0)
        let candidates = useTimeVerses ? forTime : (general.isEmpty ? welcome : general)
        guard !candidates.isEmpty else { return nil }
        // Halving the day keeps each list moving one verse per appearance.
        return candidates[Self.index(forTime.isEmpty ? day : day / 2, count: candidates.count)]
    }

    /// The closing blessing shown on a given day.
    func closingReference(on date: Date, calendar: Calendar = .current) -> String? {
        guard !closing.isEmpty else { return nil }
        return closing[Self.index(Self.dayNumber(date, calendar: calendar), count: closing.count)]
    }

    // MARK: Helpers

    private static func index(_ value: Int, count: Int) -> Int {
        ((value % count) + count) % count
    }

    private static func dayNumber(_ date: Date, calendar: Calendar) -> Int {
        localDayNumber(date, calendar: calendar)
    }

    /// Days since a fixed date, changing at local midnight. (`ordinality(of: .day, in: .era)`
    /// changes at a midnight offset from the local one, such as 7 PM in New York.)
    static func localDayNumber(_ date: Date, calendar: Calendar) -> Int {
        let reference = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? .distantPast
        return calendar.dateComponents([.day], from: reference, to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// Lowercased, without accents, with punctuation turned into spaces ("Mom's" → "mom s").
    static func normalized(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        let scalars = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(scalars)
            .split(separator: " ")
            .joined(separator: " ")
    }
}

/// SplitMix64: a small generator that gives the same numbers for the same seed.
nonisolated struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9e37_79b9_7f4a_7c15
        var z = state
        z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
        z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
        return z ^ (z >> 31)
    }
}

extension PrayerScriptureCatalog {
    /// Each topic's verse for a session starting at `date`, keyed by topic identifier, in
    /// the order the topics are shown. `taken` holds verses already on screen, such as the
    /// welcome and closing verses or the verses of topics already in the session.
    @MainActor
    func dealVerses(
        for topics: [PrayerTopic],
        on date: Date,
        taken: Set<String> = [],
        calendar: Calendar = .current
    ) -> [String: String] {
        let requests = topics.map { topic in
            VerseRequest(
                id: topic.identifier,
                attached: topic.verseReferences,
                category: effectiveCategory(category: topic.category, title: topic.title, notes: topic.notes),
                prayedCount: topic.prayedCount
            )
        }
        return dealVerses(requests, day: Self.localDayNumber(date, calendar: calendar), taken: taken)
    }
}

/// A verse or passage ready to show: its reference and its text in the active translation.
struct PrayerPassage: Hashable {
    let reference: String
    let text: String
}

enum PrayerPassageText {
    /// The passage `reference` names, read from `books`; nil when it can't be found.
    static func passage(for reference: String, in books: [Book]) -> PrayerPassage? {
        guard let parsed = PassageReferenceParser.parse(reference),
              let book = books.first(where: { $0.name == parsed.bookName }) else { return nil }

        let verses = book.chapters
            .filter { $0.number >= parsed.startChapter && $0.number <= parsed.endChapter }
            .flatMap { chapter in
                chapter.verses.filter { verse in
                    if verse.isOmitted { return false }
                    guard let startVerse = parsed.startVerse else { return true }
                    if chapter.number == parsed.startChapter, verse.number < startVerse { return false }
                    if chapter.number == parsed.endChapter, let endVerse = parsed.endVerse, verse.number > endVerse {
                        return false
                    }
                    return true
                }
            }

        let text = verses.map(\.text).joined(separator: " ")
        guard !text.isEmpty else { return nil }
        return PrayerPassage(reference: parsed.displayTitle, text: text)
    }
}
