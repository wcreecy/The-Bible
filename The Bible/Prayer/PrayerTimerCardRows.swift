import SwiftUI

// Rows and controls shown inside `PrayerTimerCard`.

/// A compact, tinted capsule that shares the row's width evenly with its neighbors.
struct PresetCapsuleStyle: ButtonStyle {
    let tint: Color
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(tint.opacity(configuration.isPressed ? 0.24 : 0.14), in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.6)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.85), value: configuration.isPressed)
    }
}

// MARK: - Prayer list

/// What a guided session will pray through, while Guided is chosen: where the topics come
/// from and how many there are. No titles or list names, which may be private. It opens Prepare
/// to Pray so the next session's selection can be reviewed or edited.
struct GuidedPrayThroughSummary: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let mode: PrayThroughMode
    /// How many topics the session will open.
    let topicCount: Int
    /// The topics' titles, only when the person has allowed titles on Home; nil otherwise.
    let titles: [String]?
    /// The chosen lists or topics have nothing left today, so the suggestions are used.
    let fallsBack: Bool
    let tint: Color
    /// Opens Prepare to Pray for the current guided selection.
    let onPrepareTopics: (() -> Void)?

    private var source: String {
        "Next Guided Prayer"
    }

    /// "Zoe's Health, Zoe's Protection, Mom's Health +2" when titles are allowed, else the count.
    private var countText: String {
        if let titles, !titles.isEmpty {
            let shown = titles.prefix(3).formatted(.list(type: .and, width: .narrow))
            return titles.count > 3 ? "\(shown) +\(titles.count - 3)" : shown
        }
        switch topicCount {
        case 0: return "Choose topics or try a starter prayer"
        case 1: return "1 topic"
        default: return "\(topicCount) topics"
        }
    }

    private var fallbackNote: String? {
        guard fallsBack else { return nil }
        return mode == .lists
            ? "nothing left in your chosen lists today"
            : "nothing left in your chosen topics today"
    }

    var body: some View {
        if let onPrepareTopics {
            Button(action: onPrepareTopics) {
                content(showsLink: true)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Prepare to Pray")
            .accessibilityIdentifier("prayerTimerCardPrepareGuidedRow")
        } else {
            content(showsLink: false)
                .accessibilityElement(children: .combine)
        }
    }

    /// The same symbols as the "Pray Through" choices in setup.
    private var sourceImage: String {
        guard !fallsBack else { return "sparkles" }
        switch mode {
        case .suggested, .timerOnly: return "sparkles"
        case .all: return "square.stack"
        case .lists: return "list.bullet"
        case .topics: return "checklist"
        }
    }

    /// The source and its count in a tinted row, like the running timer's row, so it reads as
    /// one tappable thing rather than loose lines of text.
    private func content(showsLink: Bool) -> some View {
        // At accessibility sizes the icon tile is dropped so the words have the width.
        let isLarge = dynamicTypeSize.isAccessibilitySize

        return HStack(spacing: 12) {
            if !isLarge {
                Image(systemName: sourceImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(source)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(fallbackNote.map { "\(countText) · \($0)" } ?? countText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .privacySensitive(titles != nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if showsLink {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(10)
        .background(
            tint.opacity(0.08),
            in: RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous))
    }
}

/// "Pray through a list of topics · Set up ›", in Prayer mode before there are any topics.
struct PrayerListInvitationLine: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text("Pray for a list of topics")
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Group {
                    Text("Set up")
                        .fontWeight(.semibold)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                }
                .foregroundStyle(.indigo)
            }
            .font(.footnote)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Set up a prayer list to pray for")
        .accessibilityHint("Opens your prayer list")
        .accessibilityIdentifier("prayerTimerCardPrayerListInvitation")
    }
}

// MARK: - Guided opening verse

/// Previews the same daily scripture shown on a new guided session's welcome page.
struct GuidedOpeningVerse: View {
    var body: some View {
        TimelineView(.periodic(from: Calendar.current.startOfDay(for: .now), by: 60)) { context in
            if let opening = PrayerScriptureCatalog.shared.welcome(on: context.date) {
                let passage = PrayerPassageText.passage(for: opening.reference, in: BibleData.books)
                VStack(alignment: .leading, spacing: 4) {
                    if let passage {
                        Text("\u{201C}\(passage.text)\u{201D}")
                            .font(.callout.italic())
                            .lineLimit(3)
                        Text("\(passage.reference) \(BibleRepository.shared.activeTranslation.abbreviation)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(opening.reference)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: - Stats summary

/// This week's time, streak, and last session for the chosen kind of session; or an
/// invitation before any history.
struct PrayerStatsSummaryRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let kind: PrayerTimerKind
    let tint: Color

    /// Bumped when prayer stats change (including from another device).
    @State private var revision = 0

    var body: some View {
        let _ = revision
        let summary = PrayerStatsStore.store(for: kind).summary()

        content(summary)
            // Refresh on appear too, in case stats changed while Home was hidden.
            .onAppear { revision += 1 }
            .onChange(of: AppDataChanges.shared.prayerStats) {
                revision += 1
            }
    }

    @ViewBuilder
    private func content(_ summary: PrayerStatsSummary) -> some View {
        if summary.hasHistory {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(spacing: 0))
            layout {
                stat(prayerMinutesText(summary.weekSeconds), caption: kind == .prayer ? "Prayer this week" : "Study this week", systemImage: "clock.fill")
                stat(
                    summary.currentStreak == 1 ? "1 day" : "\(summary.currentStreak) days",
                    caption: "\(kind.title) streak",
                    systemImage: "flame.fill"
                )
                stat(prayerMinutesText(summary.lastSessionSeconds), caption: "Last session", systemImage: "clock.arrow.circlepath")
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if kind == .prayer {
                    Text("Your prayer time will appear here after your first session.")
                } else {
                    Text("Your study time will appear here after your first session.")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func stat(_ value: String, caption: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            } icon: {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
            }
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
