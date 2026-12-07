import SwiftUI

/// What a timer session is for. Only prayer timers start now, and only prayer counts toward
/// prayer days. `study` stays so a study timer left running by an earlier version still
/// finishes, and its Live Activity still reads.
nonisolated enum PrayerTimerKind: String, CaseIterable, Identifiable, Sendable {
    case prayer
    case study

    var id: String { rawValue }

    var title: String {
        switch self {
        case .prayer: "Prayer"
        case .study: "Study"
        }
    }

    var systemImage: String {
        switch self {
        case .prayer: "hands.sparkles.fill"
        case .study: "graduationcap.fill"
        }
    }

    /// Name shown in the Live Activity.
    var sessionName: String { "\(title) Timer" }
    var finishedTitle: String { "\(title) Timer Finished" }
    var finishedMessage: String { "Your \(title.lowercased()) timer has finished." }
}

extension Notification.Name {
    /// Posted when prayer days change, locally or from another device.
    static let prayerStatsUpdated = Notification.Name("prayerStatsUpdated")
}

/// Prayer days for the Stats screen: this week, the streak, and the topics prayed for. Prayer
/// is counted in days, not minutes, so a short prayer counts as much as a long one.
struct PrayerStatsCard: View {
    private let weekdaySymbols = ["S", "M", "T", "W", "Th", "F", "Sa"]

    /// Bumped when prayer days change so the card is recomputed.
    @State private var revision = 0

    /// How a prayer day is counted, always shown on the card.
    static let countingNote = "A day counts after a minute of prayer, with the prayer timer or a guided prayer."

    /// "3 of 7": days this week, Sunday to Saturday.
    static func daysText(_ days: Int) -> String {
        "\(min(max(0, days), 7)) of 7"
    }

    /// "1 day" / "4 days"
    static func dayCount(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    var body: some View {
        let _ = revision
        let calendar = ActivityDayStore.calendar
        let record = ActivityDayStore.prayer.load()
        let streak = record.streak(calendar: calendar)
        let week = Self.currentWeek(calendar: calendar)
        let today = calendar.startOfDay(for: Date())
        let daysThisWeek = week.filter { $0 <= today && record.contains($0, calendar: calendar) }.count

        HeroCard(
            title: "Prayer",
            subtitle: nil,
            icon: PrayerTimerKind.prayer.systemImage,
            tint: .indigo
        ) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    metric("This Week", value: Self.daysText(daysThisWeek), systemImage: "calendar")
                    metric("Streak", value: Self.dayCount(streak.current), systemImage: "flame.fill")
                }

                HStack(spacing: 6) {
                    ForEach(Array(week.enumerated()), id: \.offset) { index, day in
                        let prayed = record.contains(day, calendar: calendar)
                        VStack(spacing: 4) {
                            Image(systemName: prayed ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(prayed ? AnyShapeStyle(Color.indigo) : AnyShapeStyle(.quaternary))
                            Text(weekdaySymbols[index])
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            "\(day.formatted(.dateTime.weekday(.wide))), \(prayed ? "prayed" : "no prayer recorded")"
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    if record.days.isEmpty {
                        Text("Start the timer on Home, or pray through your Prayer List, and the days you pray appear here.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if streak.best > 0 {
                        Text("Longest run: \(Self.dayCount(streak.best))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Text(Self.countingNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                PrayerTopicStatsSection(tint: .indigo)
            }
        }
        // Refresh on appear too, in case prayer days changed while Stats was hidden.
        .onAppear { revision += 1 }
        .onChange(of: AppDataChanges.shared.prayerStats) {
            revision += 1
        }
    }

    /// This week's days, Sunday first.
    static func currentWeek(now: Date = Date(), calendar: Calendar) -> [Date] {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: interval.start) }
    }

    private func metric(_ title: String, value: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background {
            RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                .fill(Color.indigo.opacity(0.08))
        }
        .accessibilityElement(children: .combine)
    }
}
