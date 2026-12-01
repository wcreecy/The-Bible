import Foundation
import SwiftData

/// What a prayer topic is about. Picks the verses and prompt a topic is shown with when
/// it has no verses of its own.
/// How often a topic comes up in prayer sessions. Ordered as the editor's menu shows them:
/// the ongoing choices, then the one-time ones. Not stored, so the order can change freely.
nonisolated enum PrayerFrequency: String, CaseIterable, Identifiable, Sendable {
    /// Taking turns with the other topics in the suggestions.
    case rotation
    /// In every session.
    case everySession
    /// In the next session, then back to taking turns.
    case nextSession
    /// In the next session, then archived.
    case once
    /// Only included by a reminder, its date, or direct selection.
    case onlyWhenTriggered

    var id: String { rawValue }

    static let ongoing: [PrayerFrequency] = [.rotation, .everySession, .onlyWhenTriggered]
    static let oneTime: [PrayerFrequency] = [.nextSession, .once]

    /// The choice's name, the same in the editor's switches, the Prayer List, and its menus.
    /// `.rotation` is the automatic default, with no switch of its own.
    var title: String {
        switch self {
        case .rotation: "Automatic"
        case .nextSession: "Next Time I Pray"
        case .everySession: "Every Time I Pray"
        case .once: "Next Time, Then Archive"
        case .onlyWhenTriggered: "Keep Out of Suggestions"
        }
    }

    /// The choice as part of a sentence, for summaries such as "Comes up on its own · Mondays".
    var phrase: String {
        switch self {
        case .rotation: "Comes up on its own"
        case .nextSession: "Next time you pray"
        case .everySession: "Every time you pray"
        case .once: "Next time you pray, then archive"
        case .onlyWhenTriggered: "Kept out of suggestions"
        }
    }

    var systemImage: String {
        switch self {
        case .rotation: "arrow.trianglehead.2.clockwise"
        case .nextSession: "bookmark"
        case .everySession: "pin"
        case .once: "1.circle"
        case .onlyWhenTriggered: "hand.tap"
        }
    }

    /// What the choice does, for the editor's footer.
    var explanation: String {
        switch self {
        case .rotation: "With these off, it comes up on its own: a few topics each time you pray, so every topic gets its turn."
        case .nextSession: "Part of the next time you pray, then back to coming up on its own."
        case .everySession: "Part of every time you pray, whatever you choose to pray through."
        case .once: "Part of the next time you pray, then moved to Archived. Its history is kept."
        case .onlyWhenTriggered: "Stays out of the suggestions. It still comes up on its days or date, with a reminder, and whenever you choose it."
        }
    }
}

nonisolated enum PrayerCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case general
    case health
    case family
    case love
    case guidance
    case provision
    case peace
    case strength
    case comfort
    case faith
    case forgiveness
    case thanksgiving
    case church
    case nation
    case protection

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .health: "Health & Healing"
        case .family: "Family"
        case .love: "Love & Relationships"
        case .guidance: "Guidance & Wisdom"
        case .provision: "Work & Provision"
        case .peace: "Anxiety & Peace"
        case .strength: "Strength & Endurance"
        case .comfort: "Grief & Comfort"
        case .faith: "Faith & Salvation"
        case .forgiveness: "Confession & Forgiveness"
        case .thanksgiving: "Thanksgiving"
        case .church: "Church & Ministry"
        case .nation: "Nation & Leaders"
        case .protection: "Protection & Travel"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "hands.sparkles"
        case .health: "cross.case"
        case .family: "house"
        case .love: "heart.circle"
        case .guidance: "signpost.right"
        case .provision: "briefcase"
        case .peace: "leaf"
        case .strength: "mountain.2"
        case .comfort: "heart"
        case .faith: "flame"
        case .forgiveness: "arrow.uturn.backward.circle"
        case .thanksgiving: "sun.max"
        case .church: "building.columns"
        case .nation: "globe.americas"
        case .protection: "shield"
        }
    }
}

/// How a list's topics come up in "Up Next When You Pray".
nonisolated enum PrayerListSuggestion: String, CaseIterable, Identifiable, Codable, Sendable {
    /// The list shares the day's few suggestions with the other lists.
    case fewEachDay
    /// Every topic in the list is suggested every day.
    case everyDay
    /// The list is prayed through only when chosen. Pinned and dated topics still come up.
    case whenChosen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fewEachDay: "A Few at a Time"
        case .everyDay: "Every Topic, Every Time I Pray"
        case .whenChosen: "Keep Out of Suggestions"
        }
    }

    var systemImage: String {
        switch self {
        case .fewEachDay: "sparkles"
        case .everyDay: "sun.max"
        case .whenChosen: "hand.tap"
        }
    }
}

/// A named group of prayer topics, such as "Family" or "Church".
///
/// Synced through the CloudKit-backed store, so every property has a default and the
/// relationship is optional.
@Model
final class PrayerList {
    /// Stable across launches and devices, so a remembered selection can name the list.
    var identifier: String = UUID().uuidString
    var name: String = ""
    var sortOrder: Int = 0
    var createdAt: Date?
    var suggestionRawValue: String = PrayerListSuggestion.fewEachDay.rawValue

    @Relationship(deleteRule: .cascade, inverse: \PrayerTopic.list)
    var topics: [PrayerTopic]?

    init(name: String, sortOrder: Int = 0) {
        self.name = name
        self.sortOrder = sortOrder
        self.createdAt = Date()
    }

    var suggestion: PrayerListSuggestion {
        get { PrayerListSuggestion(rawValue: suggestionRawValue) ?? .fewEachDay }
        set { suggestionRawValue = newValue.rawValue }
    }

    /// Topics still being prayed for (not answered or archived), in the list's order.
    var activeTopics: [PrayerTopic] {
        (topics ?? [])
            .filter(\.isActive)
            .sorted(by: PrayerTopic.listOrder)
    }
}

/// One thing to pray for.
@Model
final class PrayerTopic {
    /// Stable across launches and devices, so a remembered selection can name the topic.
    var identifier: String = UUID().uuidString
    var title: String = ""
    var notes: String = ""
    var categoryRawValue: String = PrayerCategory.general.rawValue
    /// References such as "Philippians 4:6-7", in the order they were added.
    var verseReferences: [String] = []
    /// Pinned topics are part of every session.
    var isPinned: Bool = false
    /// Part of the next session, whatever it prays through; cleared once it's prayed for.
    var isForNextSession: Bool = false
    /// "Pray Once": part of the next session, then archived once it's prayed for.
    var archivesWhenPrayed: Bool = false
    /// Kept out of ordinary suggestions until its days, a reminder, its date, or a direct
    /// choice includes it.
    var isOnlyWhenTriggered: Bool = false
    /// Weekdays (`Calendar` numbering, 1 is Sunday) the topic is part of every session.
    var prayerWeekdays: [Int] = []
    /// A weekday of each month the topic is part of every session, such as the third
    /// Sunday (see `MonthlyWeekday`). Used instead of `prayerWeekdays`, never with them.
    var prayerMonthlyOrdinal: Int?
    var prayerMonthlyWeekday: Int?
    /// A day the topic is tied to, such as a surgery. It's suggested as the day nears.
    var eventDate: Date?
    /// Moves to Archived once its date has passed (see `archivedAfterEvent(on:)`), for a topic
    /// that's only about that day. Cleared when archived, so an unarchived topic stays.
    var archivesAfterEventDate: Bool = false
    var answeredAt: Date?
    var answerNote: String = ""
    /// When the person stopped praying for this without it being answered.
    var archivedAt: Date?
    var lastPrayedAt: Date?
    var prayedCount: Int = 0
    /// When this topic was prayed for, oldest first, for Stats. Kept to the last
    /// `prayedHistoryLimit` times; `prayedCount` keeps the full total.
    var prayedDates: [Date] = []
    /// "Skip Today" keeps the topic out of sessions until this time (the next midnight).
    var skippedUntil: Date?
    var sortOrder: Int = 0
    var createdAt: Date?
    var updatedAt: Date?

    var list: PrayerList?

    init(title: String, notes: String = "", category: PrayerCategory = .general, list: PrayerList? = nil) {
        self.title = title
        self.notes = notes
        self.categoryRawValue = category.rawValue
        self.list = list
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var category: PrayerCategory {
        get { PrayerCategory(rawValue: categoryRawValue) ?? .general }
        set { categoryRawValue = newValue.rawValue }
    }

    /// How often the topic comes up, as one choice over the fields that store it.
    var frequency: PrayerFrequency {
        get {
            if isOnlyWhenTriggered { return .onlyWhenTriggered }
            if isPinned { return .everySession }
            if archivesWhenPrayed { return .once }
            if isForNextSession { return .nextSession }
            return .rotation
        }
        set {
            isPinned = newValue == .everySession
            archivesWhenPrayed = newValue == .once
            isForNextSession = newValue == .nextSession
            isOnlyWhenTriggered = newValue == .onlyWhenTriggered
        }
    }

    /// The monthly day the topic is prayed for on, if it has one.
    var prayerMonthly: MonthlyWeekday? {
        get {
            guard let prayerMonthlyOrdinal, let prayerMonthlyWeekday else { return nil }
            return MonthlyWeekday(ordinal: prayerMonthlyOrdinal, weekday: prayerMonthlyWeekday)
        }
        set {
            prayerMonthlyOrdinal = newValue?.ordinal
            prayerMonthlyWeekday = newValue?.weekday
        }
    }

    /// "Mondays", "Mon & Thu", or "Every Third Sunday"; nil when it has no days.
    var prayerDaysSummary: String? {
        prayerMonthly?.summary() ?? PrayerWeekdayPicker.summary(of: prayerWeekdays)
    }

    /// Whether `date` falls on one of the topic's weekdays, or its day of the month.
    func isPrayerDay(_ date: Date, calendar: Calendar = .current) -> Bool {
        if let prayerMonthly { return prayerMonthly.matches(date, calendar: calendar) }
        return !prayerWeekdays.isEmpty && prayerWeekdays.contains(calendar.component(.weekday, from: date))
    }

    /// Part of every kind of session on `date`, beyond what a list, topic, or suggestion
    /// choice picks.
    /// Its days count whether it comes up on its own or is kept out of suggestions, so a
    /// kept-out topic with days comes up only on those days.
    func isAlwaysIncluded(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        switch frequency {
        case .rotation, .onlyWhenTriggered:
            isPrayerDay(date, calendar: calendar)
        case .everySession, .nextSession, .once:
            true
        }
    }

    var isAnswered: Bool { answeredAt != nil }
    var isArchived: Bool { archivedAt != nil }
    /// Still being prayed for: neither answered nor archived.
    var isActive: Bool { !isAnswered && !isArchived }

    /// The most prayed-for times kept, about a year of daily prayer.
    static let prayedHistoryLimit = 400

    /// Counts one time praying for this topic.
    func markPrayed(at date: Date = .now) {
        lastPrayedAt = date
        prayedCount += 1
        isForNextSession = false
        if archivesWhenPrayed {
            archive(at: date)
        }
        prayedDates.append(date)
        if prayedDates.count > Self.prayedHistoryLimit {
            prayedDates.removeFirst(prayedDates.count - Self.prayedHistoryLimit)
        }
    }

    /// Whether "Skip Today" is keeping this topic out of sessions.
    func isSkipped(at date: Date = .now) -> Bool {
        guard let skippedUntil else { return false }
        return date < skippedUntil
    }

    /// Leaves the topic out of sessions for the rest of the day.
    func skipToday(now: Date = .now, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        skippedUntil = calendar.date(byAdding: .day, value: 1, to: today)
    }

    func markAnswered(at date: Date = .now, note: String = "") {
        answeredAt = date
        answerNote = note
        archivedAt = nil
        archivesWhenPrayed = false
        archivesAfterEventDate = false
        isOnlyWhenTriggered = false
        updatedAt = date
    }

    /// The last day an "archive after this date" topic is still prayed for: the day after
    /// its date, the end of the window in which the date brings it up.
    func lastDayBeforeArchiving(calendar: Calendar = .current) -> Date? {
        guard archivesAfterEventDate, let eventDate else { return nil }
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: eventDate))
    }

    /// Whether this topic should move to Archived now that its date has passed.
    func isPastItsEvent(at now: Date = .now, calendar: Calendar = .current) -> Bool {
        guard isActive, let lastDay = lastDayBeforeArchiving(calendar: calendar) else { return false }
        return calendar.startOfDay(for: now) > lastDay
    }

    /// Archives every "archive after this date" topic whose date has passed. Returns how many.
    @discardableResult
    static func archivePastEvents(in context: ModelContext, now: Date = .now) -> Int {
        let descriptor = FetchDescriptor<PrayerTopic>(
            predicate: #Predicate { $0.archivesAfterEventDate && $0.archivedAt == nil && $0.answeredAt == nil }
        )
        let due = ((try? context.fetch(descriptor)) ?? []).filter { $0.isPastItsEvent(at: now) }
        guard !due.isEmpty else { return 0 }
        due.forEach { $0.archive(at: now) }
        context.saveLoggingErrors()
        return due.count
    }

    /// Stops praying for this topic, keeping its history.
    func archive(at date: Date = .now) {
        archivedAt = date
        isPinned = false
        isForNextSession = false
        // Brought back from Archived, it's an ordinary topic again.
        archivesWhenPrayed = false
        archivesAfterEventDate = false
        isOnlyWhenTriggered = false
        updatedAt = date
    }

    func unarchive() {
        archivedAt = nil
        updatedAt = Date()
    }

    func markUnanswered() {
        answeredAt = nil
        answerNote = ""
        updatedAt = Date()
    }

    /// The order topics appear in within a list: by position, then oldest first.
    static func listOrder(_ lhs: PrayerTopic, _ rhs: PrayerTopic) -> Bool {
        if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
        return (lhs.createdAt ?? .distantPast) < (rhs.createdAt ?? .distantPast)
    }
}
