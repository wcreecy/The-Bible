import Foundation
import SwiftData

/// What a prayer request is about. Picks the verses and prompt a request is shown with when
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

/// A named group of prayer requests, such as "Family" or "Church".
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

    @Relationship(deleteRule: .cascade, inverse: \PrayerRequest.list)
    var requests: [PrayerRequest]?

    init(name: String, sortOrder: Int = 0) {
        self.name = name
        self.sortOrder = sortOrder
        self.createdAt = Date()
    }

    /// Requests not yet answered, in the list's order.
    var activeRequests: [PrayerRequest] {
        (requests ?? [])
            .filter { !$0.isAnswered }
            .sorted(by: PrayerRequest.listOrder)
    }
}

/// One thing to pray for.
@Model
final class PrayerRequest {
    /// Stable across launches and devices, so a remembered selection can name the request.
    var identifier: String = UUID().uuidString
    var title: String = ""
    var notes: String = ""
    var categoryRawValue: String = PrayerCategory.general.rawValue
    /// References such as "Philippians 4:6-7", in the order they were added.
    var verseReferences: [String] = []
    /// Pinned requests are part of every session.
    var isPinned: Bool = false
    /// A day the request is tied to, such as a surgery. It's suggested as the day nears.
    var eventDate: Date?
    var answeredAt: Date?
    var answerNote: String = ""
    var lastPrayedAt: Date?
    var prayedCount: Int = 0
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

    /// Counts one time praying for this request.
    func markPrayed(at date: Date = .now) {
        lastPrayedAt = date
        prayedCount += 1
    }

    func markAnswered(at date: Date = .now, note: String = "") {
        answeredAt = date
        answerNote = note
        updatedAt = date
    }

    func markUnanswered() {
        answeredAt = nil
        answerNote = ""
        updatedAt = Date()
    }

    /// The order requests appear in within a list: by position, then oldest first.
    static func listOrder(_ lhs: PrayerRequest, _ rhs: PrayerRequest) -> Bool {
        if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
        return (lhs.createdAt ?? .distantPast) < (rhs.createdAt ?? .distantPast)
    }
}
