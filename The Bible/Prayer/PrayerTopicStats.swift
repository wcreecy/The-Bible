import SwiftData
import SwiftUI

/// How a person's prayer topics went this month.
struct PrayerTopicMonthSummary: Equatable {
    struct TopTopic: Equatable {
        let title: String
        let times: Int
    }

    /// Times any topic was prayed for this month.
    var prayedTimes = 0
    /// Topics marked answered this month.
    var answered = 0
    /// The most prayed-for topics this month, most first.
    var topTopics: [TopTopic] = []

    var isEmpty: Bool { prayedTimes == 0 && answered == 0 }

    static func make(
        from topics: [PrayerTopic],
        now: Date = .now,
        calendar: Calendar = .current,
        topCount: Int = 3
    ) -> PrayerTopicMonthSummary {
        guard let month = calendar.dateInterval(of: .month, for: now) else { return PrayerTopicMonthSummary() }
        var summary = PrayerTopicMonthSummary()
        var counts: [(title: String, times: Int)] = []
        for topic in topics {
            let times = topic.prayedDates.filter { month.contains($0) }.count
            summary.prayedTimes += times
            if times > 0 { counts.append((topic.title, times)) }
            if let answeredAt = topic.answeredAt, month.contains(answeredAt) {
                summary.answered += 1
            }
        }
        summary.topTopics = counts
            .sorted { $0.times != $1.times ? $0.times > $1.times : $0.title < $1.title }
            .prefix(topCount)
            .map { TopTopic(title: $0.title, times: $0.times) }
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

/// "Prayed 42 times this month · 3 answered", with the most prayed-for topics, for the
/// Stats screen's prayer card.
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

                Text(headline(summary))
                    .font(.headline)
                    .monospacedDigit()

                if !summary.topTopics.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(summary.topTopics, id: \.title) { topic in
                            HStack {
                                Text(topic.title)
                                    .lineLimit(1)
                                Spacer()
                                Text(topic.times == 1 ? "1 time" : "\(topic.times) times")
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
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

    private func headline(_ summary: PrayerTopicMonthSummary) -> String {
        let prayed = summary.prayedTimes == 1 ? "Prayed 1 time" : "Prayed \(summary.prayedTimes) times"
        let answered = summary.answered == 1 ? "1 answered" : "\(summary.answered) answered"
        return "\(prayed) · \(answered)"
    }
}
