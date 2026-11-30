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

    var title: String {
        switch self {
        case .rotation: "In Rotation"
        case .nextSession: "Next Session"
        case .everySession: "Every Session"
        case .once: "Once, Then Archive"
        case .onlyWhenTriggered: "Only When Triggered"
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
        case .rotation: "Comes up in turn with your other topics, and in every session on the days you choose."
        case .nextSession: "Part of your next prayer session, then back to the rotation."
        case .everySession: "Part of every prayer session, whatever you pray through."
        case .once: "Part of your next prayer session, then moved to Archived. Its history is kept."
        case .onlyWhenTriggered: "Doesn't appear in suggested sessions. It can still be opened by a reminder, its date, or a topic you choose."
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

/// How a list's topics come up in "Suggested for Your Next Session".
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
        case .fewEachDay: "A Few Each Day"
        case .everyDay: "Every Topic, Every Day"
        case .whenChosen: "Only When Chosen, Except Priorities & Dates"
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
    /// Kept out of ordinary suggestions until a reminder, date, or direct choice includes it.
    var isOnlyWhenTriggered: Bool = false
    /// Weekdays (`Calendar` numbering, 1 is Sunday) the topic is part of every session.
    var prayerWeekdays: [Int] = []
    /// A day the topic is tied to, such as a surgery. It's suggested as the day nears.
    var eventDate: Date?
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

    /// Whether `date` falls on one of the topic's weekdays.
    func isPrayerDay(_ date: Date, calendar: Calendar = .current) -> Bool {
        !prayerWeekdays.isEmpty && prayerWeekdays.contains(calendar.component(.weekday, from: date))
    }

    /// Part of every kind of session on `date`, beyond what a list, topic, or suggestion
    /// choice picks.
    func isAlwaysIncluded(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        guard frequency != .onlyWhenTriggered else { return false }
        return frequency != .rotation || isPrayerDay(date, calendar: calendar)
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
        isOnlyWhenTriggered = false
        updatedAt = date
    }

    /// Stops praying for this topic, keeping its history.
    func archive(at date: Date = .now) {
        archivedAt = date
        isPinned = false
        isForNextSession = false
        // Brought back from Archived, it's an ordinary topic again.
        archivesWhenPrayed = false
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
