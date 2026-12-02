import Foundation
import SwiftUI

struct StatsSeriesBuilder {
    enum Aggregation { case daily, weekly, monthly, yearly }

    static func averageSessionLength(sessions: [ReadingSessionsStore.Session]) -> Int {
        let durations = sessionDurations(sessions: sessions)
        guard !durations.isEmpty else { return 0 }
        return durations.reduce(0, +) / durations.count
    }

    static func sessionDurations(sessions: [ReadingSessionsStore.Session]) -> [Int] {
        let filtered = sessions.filter(ReadingSessionsStore.isValid)
        let grouped = Dictionary(grouping: filtered) { session in
            session.readingSessionID.map { "session:\($0.uuidString)" }
                ?? "legacy:\(session.start.timeIntervalSinceReferenceDate):\(session.end.timeIntervalSinceReferenceDate):\(session.book):\(session.chapter ?? 0)"
        }
        return grouped.values.map { group in
            group.reduce(0) { $0 + ReadingSessionsStore.duration(of: $1) }
        }.sorted()
    }

    static func dailyAverageSessionLengths(
        sessions: [ReadingSessionsStore.Session],
        days: Int,
        now: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) -> [(date: Date, seconds: Int)] {
        guard days > 0 else { return [] }

        let startDate = ReadingSessionsStore.startDate(
            forLastDays: days,
            now: now,
            calendar: calendar
        )
        let recentSessions = sessions.filter {
            ReadingSessionsStore.isValid($0) && $0.start >= startDate && $0.start <= now
        }
        let sessionsByDay = Dictionary(grouping: recentSessions) {
            calendar.startOfDay(for: $0.start)
        }

        return sessionsByDay.compactMap { date, sessionsForDay in
            let durations = sessionDurations(sessions: sessionsForDay)
            guard !durations.isEmpty else { return nil }
            return (date: date, seconds: durations.reduce(0, +) / durations.count)
        }
        .sorted { $0.date < $1.date }
    }

    static func computeGenreTotals(from perBook: [String: Int]) -> [(genre: String, seconds: Int)] {
        var buckets: [BibleBookGroup: Int] = [:]
        for (book, seconds) in perBook {
            guard let group = BibleBookGroup.containing(book) else { continue }
            buckets[group, default: 0] += max(0, seconds)
        }
        return BibleBookGroup.allCases.map { group in (genre: group.name, seconds: buckets[group, default: 0]) }
    }
}
