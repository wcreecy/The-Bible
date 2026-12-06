// HomeCardID.swift
import Foundation

/// Saved in people's Home layouts by raw value. A retired card's ID stops decoding; see
/// "Retired cards" in `HomeLayoutStore` for what its place becomes.
enum HomeCardID: String, CaseIterable, Identifiable, Codable, Hashable {
    case verseOfDay, resumeReading, readingPlan, study, today, savedVerses, recentNotes, streaks, timer, dailyFocus, setup

    var id: String { rawValue }

    var title: String {
        switch self {
        case .verseOfDay: return "Verse of the Day"
        case .dailyFocus: return "Today's Intention"
        case .timer: return "Prayer"
        case .today: return "Daily Steps"
        case .savedVerses: return "Saved Verses"
        case .recentNotes: return "Recent Notes"
        case .resumeReading: return "Continue Reading"
        case .readingPlan: return "Reading Plan"
        case .study: return "Study"
        case .streaks: return "Your Progress"
        case .setup: return "Welcome"
        }
    }

    var systemImage: String {
        switch self {
        case .verseOfDay: return "sun.max"
        case .dailyFocus: return "target"
        case .timer: return "hands.sparkles"
        case .today: return "checklist"
        case .savedVerses: return "heart.text.clipboard"
        case .recentNotes: return "note.text"
        case .resumeReading: return "bookmark.fill"
        case .readingPlan: return "calendar.badge.checkmark"
        case .study: return "text.book.closed"
        case .streaks: return "flame.fill"
        case .setup: return "list.bullet.clipboard"
        }
    }
}
