import SwiftUI

/// Time spent on each activity, today and all time.
///
/// The activities can overlap (reading keeps counting while a prayer timer runs), so the
/// card compares them side by side rather than claiming they add up to a whole.
struct ReadingAndGamesComparisonCard: View {
    @Environment(\.scenePhase) private var scenePhase

    private struct Snapshot: Equatable {
        let today: [TimeActivity: Int]
        let allTime: [TimeActivity: Int]

        static let empty = Snapshot(today: [:], allTime: [:])
    }

    @State private var snapshot = Snapshot.empty

    var body: some View {
        HeroCard(
            title: "Your Time",
            subtitle: "Time by activity",
            icon: "chart.bar.xaxis",
            tint: .teal
        ) {
            VStack(spacing: 12) {
                ActivityUsageBar(title: "Today", seconds: snapshot.today)
                ActivityUsageBar(title: "All Time", seconds: snapshot.allTime)
            }
            .onAppear {
                refresh()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                refresh()
            }
            .onNotification(UIApplication.willEnterForegroundNotification) {
                refresh()
            }
            .onChange(of: AppDataChanges.shared.bibleStats) {
                refresh()
            }
            .onChange(of: AppDataChanges.shared.gameStats) {
                refresh()
            }
            .onChange(of: AppDataChanges.shared.studyTime) {
                refresh()
            }
            .onChange(of: AppDataChanges.shared.prayerStats) {
                refresh()
            }
        }
    }

    private func refresh(now: Date = .now) {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent

        let dailyReadingTotals = BibleStatsStore.shared.loadDailyTotals()
        // Prayer only: study timer sessions run alongside reading and study screens, which
        // are already counted here.
        let dailyPrayerTotals = PrayerStatsStore.shared.dailySeconds()
        let todayKey = BibleStatsStore.isoDateString(now, calendar: calendar)

        snapshot = Snapshot(
            today: [
                .reading: max(0, dailyReadingTotals[todayKey, default: 0]),
                .study: StudyTimeTracker.shared.seconds(on: now),
                .prayer: max(0, dailyPrayerTotals[todayKey, default: 0]),
                .games: GameStats.shared.playSeconds(on: now)
            ],
            allTime: [
                .reading: dailyReadingTotals.values.reduce(0) { $0 + max(0, $1) },
                .study: StudyTimeTracker.shared.allTimeSeconds,
                .prayer: dailyPrayerTotals.values.reduce(0) { $0 + max(0, $1) },
                .games: GameStats.shared.allTimePlaySeconds
            ]
        )
    }
}

/// An activity on the Your Time card, in the order its segments and legend appear.
private enum TimeActivity: CaseIterable {
    case reading
    case study
    case prayer
    case games

    var title: LocalizedStringResource {
        switch self {
        case .reading: "Reading"
        case .study: "Study"
        case .prayer: "Prayer"
        case .games: "Games"
        }
    }

    /// Matches each activity's own card: blue Bible Reading Time, indigo Prayer & Study, purple Games.
    var tint: Color {
        switch self {
        case .reading: .blue
        case .study: .mint
        case .prayer: .indigo
        case .games: .purple
        }
    }
}

private struct ActivityUsageBar: View {
    let title: LocalizedStringResource
    let seconds: [TimeActivity: Int]

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Narrowest a segment can be, so a small share of the time is still visible.
    private let minimumSegmentWidth: CGFloat = 6
    private let segmentSpacing: CGFloat = 3

    private func value(_ activity: TimeActivity) -> Int { max(0, seconds[activity, default: 0]) }
    private var total: Int { TimeActivity.allCases.reduce(0) { $0 + value($1) } }
    private var activeActivities: [TimeActivity] { TimeActivity.allCases.filter { value($0) > 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            // At large text sizes the total moves under the title rather than truncating it.
            ViewThatFits(in: .horizontal) {
                HStack {
                    titleLabel
                    Spacer()
                    totalText
                }

                VStack(alignment: .leading, spacing: 2) {
                    titleLabel
                    totalText
                }
            }

            GeometryReader { proxy in
                let active = activeActivities
                let spacing = active.count > 1 ? segmentSpacing : 0
                let availableWidth = max(0, proxy.size.width - spacing * CGFloat(max(0, active.count - 1)))
                let widths = segmentWidths(for: active, availableWidth: availableWidth)

                HStack(spacing: spacing) {
                    ForEach(active, id: \.self) { activity in
                        Rectangle()
                            .fill(activity.tint.gradient)
                            .frame(width: widths[activity, default: 0])
                    }

                    if active.isEmpty {
                        Rectangle()
                            .fill(Color.secondary.opacity(0.15))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)

            // Two columns fit four activities on a phone; at accessibility text sizes they stack.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(TimeActivity.allCases, id: \.self) { activity in
                        legend(activity)
                    }
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 12, alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                    alignment: .leading,
                    spacing: 4
                ) {
                    ForEach(TimeActivity.allCases, id: \.self) { activity in
                        legend(activity)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.teal.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.teal.opacity(0.2), lineWidth: 1)
        )
    }

    private var titleLabel: some View {
        Label(title, systemImage: "chart.bar.xaxis")
            .font(.subheadline.weight(.semibold))
            .fixedSize()
    }

    private var totalText: some View {
        Text(formattedUsage(total))
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .fixedSize()
    }

    private func legend(_ activity: TimeActivity) -> some View {
        ActivityUsageLegend(title: activity.title, seconds: value(activity), tint: activity.tint)
    }

    /// Each segment's width in proportion to its time. Segments that would be narrower than
    /// the minimum get the minimum, and the rest share what's left in proportion.
    private func segmentWidths(for active: [TimeActivity], availableWidth: CGFloat) -> [TimeActivity: CGFloat] {
        let total = active.reduce(0) { $0 + value($1) }
        guard total > 0 else { return [:] }

        let small = Set(active.filter {
            availableWidth * CGFloat(value($0)) / CGFloat(total) < minimumSegmentWidth
        })
        let remainingWidth = max(0, availableWidth - minimumSegmentWidth * CGFloat(small.count))
        let remainingTotal = active.filter { !small.contains($0) }.reduce(0) { $0 + value($1) }

        var widths: [TimeActivity: CGFloat] = [:]
        for activity in active {
            if small.contains(activity) {
                widths[activity] = minimumSegmentWidth
            } else if remainingTotal > 0 {
                widths[activity] = remainingWidth * CGFloat(value(activity)) / CGFloat(remainingTotal)
            }
        }
        return widths
    }

    private var accessibilityText: Text {
        let parts = TimeActivity.allCases.map { activity in
            String(localized: "\(String(localized: activity.title)) \(formattedUsage(value(activity)))", comment: "An activity and its time, e.g. “Prayer 12m”.")
        }
        return Text("\(String(localized: title)). \(parts.formatted(.list(type: .and)))")
    }
}

private struct ActivityUsageLegend: View {
    let title: LocalizedStringResource
    let seconds: Int
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(tint)
                .frame(width: 8, height: 8)

            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(formattedUsage(seconds))
                .font(.caption.weight(.semibold))
                .monospacedDigit()
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "45s" under a minute, otherwise "12m" or "1h 5m".
private func formattedUsage(_ seconds: Int) -> String {
    let safeSeconds = max(0, seconds)
    if safeSeconds < 60 {
        return "\(safeSeconds)s"
    }

    let hours = safeSeconds / 3_600
    let minutes = (safeSeconds % 3_600) / 60
    return hours > 0 ? "\(hours)h \(minutes)m" : "\(minutes)m"
}

#Preview("Activity bars") {
    VStack(spacing: 12) {
        // Games is a small share here, to show the minimum segment width.
        ActivityUsageBar(title: "Today", seconds: [.reading: 1_800, .study: 600, .prayer: 900, .games: 30])
        ActivityUsageBar(title: "All Time", seconds: [.reading: 180_000, .study: 42_000, .prayer: 65_000, .games: 21_000])
        ActivityUsageBar(title: "Empty", seconds: [:])
    }
    .padding()
}
