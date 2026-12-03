import SwiftUI

struct WeeklyReadingSummaryCard: View {
    let thisWeekSeconds: Int
    let activeDays: Int
    let topBook: String?
    /// Days with prayer in the last 7, or nil when there's no prayer history to mention.
    var prayerDays: Int? = nil
    let formatSeconds: (Int) -> String

    private var weekSeconds: Int { max(0, thisWeekSeconds) }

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
                        topBookMetric
                        timeMetric
                    }

                    VStack(spacing: 10) {
                        daysReadMetric
                        topBookMetric
                        timeMetric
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

    /// How the card's days and time are counted, shown under the tiles.
    static let countingNote = "A day counts if you read at all. Reading time counts while a chapter is open and pauses after 5 minutes without a touch."

    /// "You read on 5 of the last 7 days." Days lead rather than minutes, so a short reading
    /// counts as much as a long one.
    static func headline(activeDays: Int) -> String {
        "You read on \(min(max(0, activeDays), 7)) of the last 7 days."
    }

    /// The Days Read tile's value: "—" rather than a large 0, like the other tiles when empty.
    static func daysReadValue(_ days: Int) -> String {
        days > 0 ? "\(min(days, 7))" : "—"
    }

    /// "You prayed on 3 of the last 7 days."
    static func prayerLine(days: Int) -> String {
        "You prayed on \(min(max(0, days), 7)) of the last 7 days."
    }

    static func headlineDetail(topBook: String?) -> String {
        guard let topBook else { return "Keep reading to discover your most-read book." }
        return "Most of your time was in \(topBook)."
    }

    // MARK: - Views

    private var summaryHeadline: some View {
        VStack(alignment: .leading, spacing: 4) {
            if weekSeconds > 0 {
                Text(Self.headline(activeDays: activeDays))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()

                Text(Self.headlineDetail(topBook: topBook))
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
            value: Self.daysReadValue(activeDays),
            detail: activeDays > 0 ? "of the last 7" : "last 7 days",
            systemImage: "calendar",
            tint: .blue
        )
    }

    private var topBookMetric: some View {
        WeeklyReadingMetric(
            title: "Most Read",
            value: topBook ?? "—",
            detail: topBook == nil ? "Keep reading to see it" : "last 7 days",
            systemImage: "book.closed.fill",
            tint: .orange
        )
    }

    private var timeMetric: some View {
        WeeklyReadingMetric(
            title: "Time",
            value: weekSeconds > 0 ? formatSeconds(weekSeconds) : "—",
            detail: "last 7 days",
            systemImage: "clock",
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
            WeeklyReadingSummaryCard(
                thisWeekSeconds: 3_900,
                activeDays: 5,
                topBook: "John",
                prayerDays: 3,
                formatSeconds: { "\($0 / 3_600)h \(($0 % 3_600) / 60)m" }
            )
            WeeklyReadingSummaryCard(
                thisWeekSeconds: 0,
                activeDays: 0,
                topBook: nil,
                formatSeconds: { "\($0 / 60)m" }
            )
        }
        .padding()
    }
}
