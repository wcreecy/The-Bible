import SwiftUI

/// Home's Your Progress card: the reading streak, this week, and whether today counts yet.
/// Other activities live on their own Stats cards, so reading isn't compared with games here.
struct StreaksCard: View {
    /// Opens Reading Stats from See All or a tap on the card.
    var onOpenStats: () -> Void = {}
    /// Opens the reader at the bookmarked verse.
    var onReadNow: () -> Void = {}

    @State private var vm = StreaksViewModel()
    @State private var celebratingMilestone: Int?
    /// The highest milestone already celebrated for the current streak.
    @AppStorage(AppStorageKey.streakCelebratedMilestone) private var celebratedMilestone = 0

    var body: some View {
        // Reading this redraws the card when reading stats change.
        let _ = vm.revision
        // One pass over reading history per render; everything below reads from it.
        let summary = StreakTracker.summary()
        let weekDates = vm.currentWeekDates()

        HeroCard(
            title: HomeCardID.streaks.title,
            subtitle: nil,
            icon: HomeCardID.streaks.systemImage,
            tint: .orange,
            trailingAccessory: {
                Button(action: onOpenStats) {
                    Label("See All", systemImage: "chevron.right")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.orange)
                .accessibilityLabel("See all stats")
            }
        ) {
            VStack(alignment: .leading, spacing: 14) {
                StreakHeadline(
                    current: summary.current,
                    daysReadThisWeek: vm.daysRead(in: weekDates, summary: summary),
                    lastRun: summary.lastRun,
                    milestone: StreakMilestone.reached(by: summary.current)
                )

                if let celebratingMilestone {
                    MilestoneBanner(milestone: celebratingMilestone) {
                        withAnimation(.snappy) { self.celebratingMilestone = nil }
                    }
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                } else if summary.current > 0 {
                    NextMilestoneLabel(current: summary.current)
                }

                TodayProgressSection(
                    summary: summary,
                    dates: weekDates,
                    statusForDate: { vm.weekStatus(for: $0, summary: summary) }
                )

                if !summary.readToday {
                    Button(action: onReadNow) {
                        Label("Read Now", systemImage: "book.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GameProminentButtonStyle(tint: .orange))
                    .accessibilityHint("Opens the reader at your bookmark")
                    .accessibilityIdentifier("homeStreakReadNowButton")
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpenStats)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Open Reading Stats", onOpenStats)
        .onChange(of: summary.current, initial: true) { _, current in
            updateMilestone(for: current)
        }
        .sensoryFeedback(.success, trigger: celebratingMilestone) { _, newValue in
            newValue != nil
        }
    }

    /// Celebrates the first time the current streak reaches a milestone. When a streak
    /// ends, the saved milestone drops back so the next streak celebrates again.
    private func updateMilestone(for current: Int) {
        let reached = StreakMilestone.reached(by: current)
        if reached < celebratedMilestone {
            celebratedMilestone = reached
        } else if reached > celebratedMilestone {
            celebratedMilestone = reached
            withAnimation(.spring(duration: 0.5, bounce: 0.35)) {
                celebratingMilestone = reached
            }
        }
    }
}

/// "1 day" / "12 days".
private func dayCount(_ days: Int) -> String {
    days == 1 ? "1 day" : "\(days) days"
}

// MARK: - Headline

/// The running streak, or once it has ended, this week's reading days and the last run in the
/// past tense, so a break never shows as a large 0. The best streak lives in Reading Insights.
private struct StreakHeadline: View {
    let current: Int
    let daysReadThisWeek: Int
    let lastRun: Int
    let milestone: Int

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if current > 0 {
                    count(current, unit: current == 1 ? "day" : "days")
                    caption(StreakWording.currentRunCaption)
                } else {
                    if daysReadThisWeek > 0 {
                        count(daysReadThisWeek, unit: StreakWording.daysReadThisWeekUnit(daysReadThisWeek))
                    } else {
                        Text(StreakWording.quietWeekHeadline)
                            .font(.title2.weight(.bold))
                    }
                    caption(StreakWording.endedRunCaption(lastRun: lastRun))
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                if milestone > 0 {
                    Label(StreakMilestone.title(for: milestone), systemImage: "medal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private func count(_ value: Int, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value, format: .number)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(value)))
                .foregroundStyle(.orange)
            Text(unit)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var accessibilityLabel: String {
        guard current > 0 else {
            let week = daysReadThisWeek > 0
                ? "\(daysReadThisWeek) \(StreakWording.daysReadThisWeekUnit(daysReadThisWeek))"
                : StreakWording.quietWeekHeadline
            return "\(week). \(StreakWording.endedRunCaption(lastRun: lastRun))"
        }
        var parts = ["\(StreakWording.currentRunCaption), \(dayCount(current))"]
        if milestone > 0 { parts.append("Milestone reached, \(StreakMilestone.title(for: milestone))") }
        return parts.joined(separator: ". ")
    }
}

// MARK: - Milestones

private struct NextMilestoneLabel: View {
    let current: Int

    var body: some View {
        Label(StreakWording.nextMilestone(after: current), systemImage: "flag.checkered")
            .font(.footnote)
            .foregroundStyle(.secondary)
    }
}

private struct MilestoneBanner: View {
    let milestone: Int
    let onDismiss: () -> Void

    @State private var bounce = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "medal.fill")
                .font(.title)
                .foregroundStyle(.orange, .yellow)
                .symbolEffect(.bounce, options: .repeat(2), value: bounce)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(StreakMilestone.title(for: milestone))!")
                    .font(.headline)
                Text("Well done. Every day in the Word counts.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(6)
                    // About a 44-point tap area for a small glyph, without changing the layout.
                    .padding(10)
                    .contentShape(Rectangle())
                    .padding(-10)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Dismiss celebration")
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.orange.opacity(0.25), Color.yellow.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        }
        .accessibilityElement(children: .combine)
        .onAppear { bounce.toggle() }
    }
}

// MARK: - This week and today

private struct TodayProgressSection: View {
    let summary: StreakSummary
    let dates: [Date]
    let statusForDate: (Date) -> ReadingWeekStatus

    private let weekdaySymbols = ["S", "M", "T", "W", "Th", "F", "Sa"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This Week")
                .font(.subheadline.weight(.semibold))

            HStack(spacing: 4) {
                ForEach(Array(dates.enumerated()), id: \.element) { index, date in
                    ReadingWeekDay(
                        weekdaySymbol: weekdaySymbols[index],
                        date: date,
                        status: statusForDate(date)
                    )
                }
            }
            .animation(.easeInOut, value: summary.readToday)

            Divider()

            TodayStatusLine(summary: summary)
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                .fill(Color.orange.opacity(0.08))
        }
    }
}

/// Whether today counts yet. Any reading does, so there's no amount left to show.
private struct TodayStatusLine: View {
    let summary: StreakSummary

    var body: some View {
        Group {
            if summary.readToday {
                Label(StreakWording.readToday, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            } else {
                Label {
                    Text(StreakWording.notYetToday(current: summary.current))
                } icon: {
                    Image(systemName: summary.current > 0 ? "flame.fill" : "book.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}

private struct ReadingWeekDay: View {
    let weekdaySymbol: String
    let date: Date
    let status: ReadingWeekStatus

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Text(weekdaySymbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(status == .future ? .tertiary : .secondary)

                if status == .completed {
                    HanddrawnCheckMark()
                        .frame(width: weekdaySymbol.count == 1 ? 24 : 32, height: 22)
                }
            }
            .frame(height: 22)
            .accessibilityHidden(true)

            ZStack {
                dayBackground

                Text(date, format: .dateTime.day())
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(numberStyle)
                    .monospacedDigit()
            }
            .frame(maxWidth: 32)
            .aspectRatio(1, contentMode: .fit)

            // A quiet dot marks a missed day instead of a red ✗.
            Circle()
                .fill(Color.secondary.opacity(status == .missed ? 0.5 : 0))
                .frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder
    private var dayBackground: some View {
        switch status {
        case .completed:
            Circle().fill(Color.green.opacity(0.18))
        case .today:
            // Today is ringed until it counts, when it turns green like the other days read.
            Circle()
                .stroke(Color.orange.opacity(0.6), lineWidth: 2)
        case .missed, .future:
            EmptyView()
        }
    }

    private var numberStyle: AnyShapeStyle {
        switch status {
        case .future:
            AnyShapeStyle(.tertiary)
        case .missed:
            AnyShapeStyle(.secondary)
        default:
            AnyShapeStyle(.primary)
        }
    }

    private var accessibilityLabel: String {
        let dateLabel = date.formatted(.dateTime.weekday(.wide).month(.wide).day())
        return "\(dateLabel), \(StreakWording.dayStatusAccessibility(status))"
    }
}

private struct HanddrawnCheckMark: View {
    var body: some View {
        Canvas { context, size in
            let stroke = StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round)

            func drawLine(_ points: [CGPoint], opacity: Double, offset: CGSize = .zero) {
                var path = Path()
                guard let first = points.first else { return }

                path.move(to: CGPoint(x: first.x + offset.width, y: first.y + offset.height))
                for point in points.dropFirst() {
                    path.addLine(to: CGPoint(x: point.x + offset.width, y: point.y + offset.height))
                }

                context.stroke(path, with: .color(Color.green.opacity(opacity)), style: stroke)
            }

            drawLine(
                [
                    CGPoint(x: size.width * 0.12, y: size.height * 0.55),
                    CGPoint(x: size.width * 0.39, y: size.height * 0.80),
                    CGPoint(x: size.width * 0.88, y: size.height * 0.18)
                ],
                opacity: 0.9
            )
            drawLine(
                [
                    CGPoint(x: size.width * 0.14, y: size.height * 0.49),
                    CGPoint(x: size.width * 0.40, y: size.height * 0.74),
                    CGPoint(x: size.width * 0.86, y: size.height * 0.14)
                ],
                opacity: 0.42,
                offset: CGSize(width: 0.6, height: 0.4)
            )
        }
        .allowsHitTesting(false)
    }
}
