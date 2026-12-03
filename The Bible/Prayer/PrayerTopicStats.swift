import SwiftData
import SwiftUI

/// How a person's prayer topics went this month.
///
/// Counts only: which topics were prayed for most isn't ranked here, so prayer doesn't read
/// as a leaderboard, and topic names stay on the Prayer List.
struct PrayerTopicMonthSummary: Equatable {
    /// Times any topic was prayed for this month.
    var prayedTimes = 0
    /// Topics marked answered this month.
    var answered = 0

    var isEmpty: Bool { prayedTimes == 0 && answered == 0 }

    static func make(
        from topics: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> PrayerTopicMonthSummary {
        guard let month = calendar.dateInterval(of: .month, for: now) else { return PrayerTopicMonthSummary() }
        var summary = PrayerTopicMonthSummary()
        for topic in topics {
            let times = topic.prayedDates.filter { month.contains($0) }.count
            summary.prayedTimes += times
            if let answeredAt = topic.answeredAt, month.contains(answeredAt) {
                summary.answered += 1
            }
        }
        return summary
    }
}

extension PrayerTopic {
    /// Times prayed for in the month containing `now`.
    func prayedTimes(inMonthOf now: Date = .now, calendar: Calendar = .current) -> Int {
        guard let month = calendar.dateInterval(of: .month, for: now) else { return 0 }
        return prayedDates.filter { month.contains($0) }.count
    }
}

/// "Prayed 42 times this month · 3 answered" and a link to the Prayer List, for the Stats
/// screen's prayer card.
struct PrayerTopicStatsSection: View {
    let tint: Color

    @Query private var topics: [PrayerTopic]
    @State private var privacyLock = PrayerPrivacyLock.shared

    var body: some View {
        let summary = PrayerTopicMonthSummary.make(from: topics)

        if privacyLock.isLockEnabled && !privacyLock.isUnlocked {
            Button {
                Task { await privacyLock.unlock() }
            } label: {
                Label("Locked · Unlock", systemImage: "lock.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(tint)
        } else if !topics.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Prayer Topics This Month", systemImage: "list.bullet.rectangle")
                    .font(.subheadline.weight(.semibold))

                Text(Self.headline(summary))
                    .font(.headline)
                    .monospacedDigit()

                Button {
                    AppRouter.shared.open(.prayerList)
                } label: {
                    Label("Open Prayer List", systemImage: "list.bullet.rectangle")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(tint)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.08))
            }
            .accessibilityElement(children: .contain)
        }
    }

    /// Never a row of zeros: an empty month gets an invitation instead.
    static func headline(_ summary: PrayerTopicMonthSummary) -> String {
        guard !summary.isEmpty else { return "Pray through your list to see this month here." }
        let prayed = summary.prayedTimes == 1 ? "Prayed 1 time" : "Prayed \(summary.prayedTimes) times"
        let answered = summary.answered == 1 ? "1 answered" : "\(summary.answered) answered"
        return "\(prayed) · \(answered)"
    }
}
