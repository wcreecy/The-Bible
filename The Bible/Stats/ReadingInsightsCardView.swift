import SwiftUI

struct ReadingInsightsCardView: View {
    let insights: ReadingInsights
    /// Average session length per active day over the last 7 days.
    let dailyAverageSessions: [(date: Date, seconds: Int)]
    let averageSessionSeconds: Int
    let formatSeconds: (Int) -> String

    var body: some View {
        // Which days had reading lives in the Reading History card, so this one sticks to
        // the numbers.
        HeroCard(title: "Reading Insights", icon: "lightbulb", tint: .yellow) {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metric(title: "Days in a row", value: dayCount(insights.currentStreak),
                           accessibilityTitle: "Days in a row reaching your reading goal")
                    metric(title: "Longest run", value: dayCount(insights.bestStreak),
                           accessibilityTitle: "Longest run of days reaching your reading goal")
                    metric(title: "Goal reached", value: goalDaysText,
                           accessibilityTitle: "Days you reached your reading goal in the last 30 days")
                    metric(title: "Usual time", value: insights.consistentTimeLabel,
                           accessibilityTitle: "Usual reading time")
                }

                Text(Self.countingNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Divider()

                AverageSessionSection(
                    dailyAverages: dailyAverageSessions,
                    avgSessionSeconds: averageSessionSeconds,
                    formatSeconds: formatSeconds
                )
            }
        }
    }

    private func dayCount(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    /// How the streak and goal days are counted, shown under the metrics.
    static let countingNote = "A day counts when you reach that day's reading goal. Changing your goal doesn't rewrite past days."

    private var goalDaysText: String {
        ReadingInsights.goalDaysText(met: insights.goalDaysMet, evaluated: insights.evaluatedGoalDays)
    }

    /// A short label over its value. `accessibilityTitle` is the full name VoiceOver reads.
    private func metric(title: String, value: String, accessibilityTitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(10)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(accessibilityTitle): \(value)")
    }
}
