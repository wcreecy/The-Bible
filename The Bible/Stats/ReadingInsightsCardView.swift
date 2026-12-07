import SwiftUI

struct ReadingInsightsCardView: View {
    let insights: ReadingInsights

    var body: some View {
        // Which days had reading lives in the Reading History card, so this one sticks to
        // the numbers.
        HeroCard(title: "Reading Insights", icon: "lightbulb", tint: .yellow) {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    metric(title: "Days in a row", value: dayCount(insights.currentStreak),
                           accessibilityTitle: "Days in a row with reading")
                    metric(title: "Longest run", value: dayCount(insights.bestStreak),
                           accessibilityTitle: "Longest run of days with reading")
                    metric(title: "Last 30 days", value: recentDaysText,
                           accessibilityTitle: "Days you read in the last 30 days")
                    metric(title: "This year", value: dayCount(insights.daysReadThisYear),
                           accessibilityTitle: "Days you read this year")
                }

                Text(Self.countingNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func dayCount(_ days: Int) -> String {
        days == 1 ? "1 day" : "\(days) days"
    }

    /// How the days are counted, shown under the metrics.
    static let countingNote = "A day counts after a minute of reading, on any of your devices. A short reading counts as much as a long one."

    private var recentDaysText: String {
        ReadingInsights.daysText(read: insights.recentDaysRead, counted: insights.recentDaysCounted)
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
