import Foundation
import SwiftData

/// What a prayer topic is about. Picks the verses and prompt a topic is shown with when
/// it has no verses of its own.
nonisolated enum PrayerCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case general
    case health
    case family
    case guidance
    case provision
    case peace
    case comfort
    case faith
    case forgiveness
    case thanksgiving
    case church
    case protection

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .health: "Health & Healing"
        case .family: "Family"
        case .guidance: "Guidance & Wisdom"
        case .provision: "Work & Provision"
        case .peace: "Anxiety & Peace"
        case .comfort: "Grief & Comfort"
        case .faith: "Faith & Salvation"
        case .forgiveness: "Confession & Forgiveness"
        case .thanksgiving: "Thanksgiving"
        case .church: "Church & Ministry"
        case .protection: "Protection & Travel"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "hands.sparkles"
        case .health: "cross.case"
        case .family: "house"
        case .guidance: "signpost.right"
        case .provision: "briefcase"
        case .peace: "leaf"
        case .comfort: "heart"
        case .faith: "flame"
        case .forgiveness: "arrow.uturn.backward.circle"
        case .thanksgiving: "sun.max"
        case .church: "building.columns"
        case .protection: "shield"
        }
    }
}

/// How a list's topics come up in "Suggested for Today".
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
        case .whenChosen: "Only When Chosen"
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
        updatedAt = date
    }

    /// Stops praying for this topic, keeping its history.
    func archive(at date: Date = .now) {
        archivedAt = date
        isPinned = false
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
