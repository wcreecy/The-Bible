import SwiftUI

struct ReadingHistoryCalendarCard: View {
    let usesCompactLayout: Bool
    @State private var monthAnchor = Date()
    /// The day under the Apple Pencil or pointer, described below the calendar.
    @State private var hoveredDay: Date?

    private var calendar: Calendar {
        var calendar = Calendar.autoupdatingCurrent
        calendar.timeZone = .autoupdatingCurrent
        calendar.firstWeekday = 1
        return calendar
    }

    private var monthStart: Date {
        calendar.date(from: calendar.dateComponents([.year, .month], from: monthAnchor)) ?? monthAnchor
    }

    private var daysGrid: [[Date?]] {
        guard let days = calendar.range(of: .day, in: .month, for: monthStart) else {
            return []
        }

        var weeks: [[Date?]] = []
        var week = Array<Date?>(repeating: nil, count: (calendar.component(.weekday, from: monthStart) - calendar.firstWeekday + 7) % 7)

        for day in days {
            if let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) {
                week.append(date)
            }

            if week.count == 7 {
                weeks.append(week)
                week = []
            }
        }

        if !week.isEmpty {
            week.append(contentsOf: repeatElement(nil, count: 7 - week.count))
            weeks.append(week)
        }

        return weeks
    }

    private var calendarRowSpacing: CGFloat {
        usesCompactLayout ? 4 : 6
    }

    var body: some View {
        // Loaded once per render so each day cell doesn't reload history.
        let summary = StreakTracker.summary()
        let dailyTotals = BibleStatsStore.shared.loadDailyTotals()

        HeroCard(
            title: "Reading History",
            subtitle: nil,
            icon: "calendar",
            tint: .orange
        ) {
            VStack(spacing: usesCompactLayout ? 8 : 12) {
                HStack {
                    Button {
                        changeMonth(by: -1)
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Previous month")

                    Spacer()

                    Text(monthAnchor, format: .dateTime.month(.wide).year())
                        .font(.subheadline.weight(.semibold))

                    Spacer()

                    Button {
                        changeMonth(by: 1)
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Next month")
                }
                .buttonStyle(.borderless)

                HStack(spacing: 4) {
                    ForEach(["S", "M", "T", "W", "Th", "F", "Sa"], id: \.self) { symbol in
                        Text(symbol)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }

                VStack(spacing: calendarRowSpacing) {
                    ForEach(daysGrid.indices, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { column in
                                if let date = daysGrid[row][column] {
                                    ReadingHistoryDay(
                                        date: date,
                                        status: StreaksViewModel.status(for: date, summary: summary, calendar: calendar),
                                        onHoverChange: { isHovering in
                                            if isHovering {
                                                hoveredDay = date
                                            } else if hoveredDay == date {
                                                hoveredDay = nil
                                            }
                                        }
                                    )
                                } else {
                                    Color.clear
                                        .frame(maxWidth: .infinity)
                                        .aspectRatio(1, contentMode: .fit)
                                }
                            }
                        }
                    }
                }

                Label("Marks days you reached your reading goal.", systemImage: "checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if let hoveredDay {
                    Text(hoverDescription(for: hoveredDay, dailyTotals: dailyTotals))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.15), value: hoveredDay)
        }
    }

    /// "Tue, Nov 17 · 12m": the date and what was read that day.
    private func hoverDescription(for date: Date, dailyTotals: [String: Int]) -> String {
        let key = BibleStatsStore.isoDateString(date, calendar: calendar)
        let seconds = max(0, dailyTotals[key, default: 0])
        let day = date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        return seconds > 0 ? "\(day) · \(BibleStatsStore.shared.format(seconds))" : "\(day) · No reading"
    }

    private func changeMonth(by value: Int) {
        monthAnchor = calendar.date(byAdding: .month, value: value, to: monthAnchor) ?? monthAnchor
    }
}

private struct ReadingHistoryDay: View {
    let date: Date
    let status: ReadingWeekStatus
    let onHoverChange: (Bool) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(backgroundColor)

            Text(date, format: .dateTime.day())
                .font(.caption.weight(.semibold))
                .foregroundStyle(foregroundStyle)

            if status == .completed {
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.black))
                    .foregroundStyle(.green)
                    .offset(x: 8, y: -8)
            } else if status == .missed {
                // A quiet dot marks a day without the goal, as on Home, instead of a red ✗.
                Circle()
                    .fill(Color.secondary.opacity(0.5))
                    .frame(width: 4, height: 4)
                    .offset(y: 11)
            }
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .hoverEffect(.highlight)
        .onHover(perform: onHoverChange)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    private var backgroundColor: Color {
        switch status {
        case .completed:
            .green.opacity(0.12)
        case .missed:
            Color.secondary.opacity(0.06)
        case .today:
            .orange.opacity(0.12)
        case .future:
            Color.secondary.opacity(0.06)
        }
    }

    private var foregroundStyle: AnyShapeStyle {
        status == .future ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary)
    }

    private var accessibilityLabel: String {
        let dateLabel = date.formatted(.dateTime.weekday(.wide).month(.wide).day())

        guard let statusLabel = StreakWording.dayStatusAccessibility(status) else {
            return "\(dateLabel), today, daily goal still in progress"
        }
        return "\(dateLabel), \(statusLabel)"
    }
}
