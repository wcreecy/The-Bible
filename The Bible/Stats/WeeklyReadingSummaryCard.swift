import SwiftUI

/// The last 7 days of reading, in days and chapters. Minutes aren't counted, so a short
/// reading counts as much as a long one.
struct WeeklyReadingSummaryCard: View {
    let activeDays: Int
    /// Chapters finished for the first time in the last 7 days.
    let chaptersFinished: Int
    let currentStreak: Int
    /// Days with prayer in the last 7, or nil when there's no prayer history to mention.
    var prayerDays: Int? = nil

    var body: some View {
        HeroCard(
            title: "Your Week",
            subtitle: "Your last 7 days of reading",
            icon: "sparkles",
            tint: .teal
        ) {
            VStack(alignment: .leading, spacing: 14) {
                summaryHeadline

                // Days only, and never a 0: the prayer card has the details.
                if let prayerDays, prayerDays > 0 {
                    Label(Self.prayerLine(days: prayerDays), systemImage: PrayerTimerKind.prayer.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.indigo)
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        daysReadMetric
                        chaptersMetric
                        streakMetric
                    }

                    VStack(spacing: 10) {
                        daysReadMetric
                        chaptersMetric
                        streakMetric
                    }
                }

                Text(Self.countingNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Wording

    /// How the card's days are counted, shown under the tiles.
    static let countingNote = "A day counts after a minute of reading. A chapter counts the first time you've read every verse."

    /// "You read on 5 of the last 7 days." A short reading counts as much as a long one.
    static func headline(activeDays: Int) -> String {
        "You read on \(min(max(0, activeDays), 7)) of the last 7 days."
    }

    /// Tile values: "—" rather than a large 0.
    static func countValue(_ count: Int) -> String {
        count > 0 ? "\(count)" : "—"
    }

    /// "You prayed on 3 of the last 7 days."
    static func prayerLine(days: Int) -> String {
        "You prayed on \(min(max(0, days), 7)) of the last 7 days."
    }

    static func headlineDetail(chaptersFinished: Int) -> String {
        switch chaptersFinished {
        case 0: "Every day in the Word counts, whatever you read."
        case 1: "You finished a chapter this week."
        default: "You finished \(chaptersFinished) chapters this week."
        }
    }

    // MARK: - Views

    private var summaryHeadline: some View {
        VStack(alignment: .leading, spacing: 4) {
            if activeDays > 0 {
                Text(Self.headline(activeDays: activeDays))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()

                Text(Self.headlineDetail(chaptersFinished: chaptersFinished))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                Text("Your reading week starts with one chapter.")
                    .font(.title3.weight(.bold))

                Text("Open the Bible whenever you're ready.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var daysReadMetric: some View {
        WeeklyReadingMetric(
            title: "Days Read",
            value: Self.countValue(min(activeDays, 7)),
            detail: activeDays > 0 ? "of the last 7" : "last 7 days",
            systemImage: "calendar",
            tint: .blue
        )
    }

    private var chaptersMetric: some View {
        WeeklyReadingMetric(
            title: "Chapters",
            value: Self.countValue(chaptersFinished),
            detail: "finished",
            systemImage: "book.closed.fill",
            tint: .orange
        )
    }

    private var streakMetric: some View {
        WeeklyReadingMetric(
            title: "Streak",
            value: Self.countValue(currentStreak),
            detail: currentStreak == 1 ? "day in a row" : "days in a row",
            systemImage: "flame.fill",
            tint: .teal
        )
    }
}

private struct WeeklyReadingMetric: View {
    let title: LocalizedStringResource
    let value: String
    let detail: String
    let systemImage: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .lineLimit(1)

            Text(value)
                .font(.title3.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(minWidth: 96, maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(tint.opacity(0.08))
        )
        .accessibilityElement(children: .combine)
    }
}

#Preview("Your Week") {
    ScrollView {
        VStack(spacing: 16) {
            WeeklyReadingSummaryCard(activeDays: 5, chaptersFinished: 9, currentStreak: 4, prayerDays: 3)
            WeeklyReadingSummaryCard(activeDays: 0, chaptersFinished: 0, currentStreak: 0)
        }
        .padding()
    }
}
