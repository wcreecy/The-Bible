import SwiftData
import SwiftUI

/// The Games tab's way into flashcards: what's due, and a button to practice.
struct FlashcardsGameCard: View {
    let favorites: [Favorite]
    var usesExpandedLayout = false
    let onPractice: () -> Void
    let onOpenFavorites: () -> Void

    @AppStorage(AppStorageKey.flashcardsNewPerDay) private var newPerDay: FlashcardNewPerDay = .five

    private let tint = FlashcardMetrics.tint

    private var counts: FlashcardDeck.Counts {
        FlashcardDeck.counts(for: favorites.map { FlashcardDeck.Entry($0) }, newPerDay: newPerDay.limit)
    }

    /// The whole card is one plain button. The Games tab is a `List`, and a row holding a
    /// button with any other style turns the entire row into one tap target, which sent
    /// taps here to the wrong control.
    var body: some View {
        Button(action: favorites.isEmpty ? onOpenFavorites : onPractice) {
            HeroCard(
                title: "Flashcards",
                subtitle: "Memorize your saved verses",
                icon: "rectangle.on.rectangle.angled",
                tint: tint,
                titleFont: usesExpandedLayout ? .title3 : .headline
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    if favorites.isEmpty {
                        Text("Favorite a verse to start memorizing it here.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        actionLabel("Open Saved Verses", systemImage: "heart", isProminent: false)
                    } else {
                        FlashcardCountsRow(counts: counts, tint: tint)

                        Text(status)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        actionLabel(counts.due > 0 ? "Review Due Verses" : "Practice", systemImage: "play.fill", isProminent: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .contentShape(.rect(cornerRadius: AppDesignMetrics.cardCornerRadius))
        }
        .buttonStyle(.plain)
        .pencilHoverCard()
        .accessibilityElement(children: .combine)
        .accessibilityHint(favorites.isEmpty ? "Opens Saved Verses" : "Opens Flashcards")
    }

    /// Looks like the game buttons, but isn't one: the card around it is the button.
    private func actionLabel(_ title: LocalizedStringKey, systemImage: String, isProminent: Bool) -> some View {
        Label(title, systemImage: systemImage)
            .font(.headline.weight(.semibold))
            .foregroundStyle(isProminent ? .white : tint)
            .padding(.vertical, 12)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity)
            .background(
                isProminent ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.16)),
                in: .rect(cornerRadius: AppDesignMetrics.cardCornerRadius)
            )
    }

    private var status: String {
        if counts.due > 0 {
            return counts.due == 1 ? String(localized: "1 verse is due for review.") : String(localized: "\(counts.due) verses are due for review.")
        }
        if counts.newToday > 0 {
            return counts.newToday == 1 ? String(localized: "1 new verse is ready to learn today.") : String(localized: "\(counts.newToday) new verses are ready to learn today.")
        }
        if counts.new > 0 {
            return String(localized: "All caught up for today. More new verses start tomorrow.")
        }
        if let next = counts.nextDue {
            return String(localized: "All caught up. The next review is \(next.formatted(.relative(presentation: .named))).")
        }
        return String(localized: "All caught up.")
    }
}

#Preview {
    let due = Favorite(bookName: "Psalms", chapterNumber: 23, verseNumber: 1, verseText: "The LORD is my shepherd; I shall not want.")
    due.memory = FlashcardMemory(level: 2, dueAt: .now.addingTimeInterval(-3_600), practicedAt: .now.addingTimeInterval(-86_400 * 4))
    let new = Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God so loved the world")
    return VStack(spacing: 16) {
        FlashcardsGameCard(favorites: [due, new], onPractice: {}, onOpenFavorites: {})
        FlashcardsGameCard(favorites: [], onPractice: {}, onOpenFavorites: {})
    }
    .padding()
    .modelContainer(for: Favorite.self, inMemory: true)
}

/// Total, Due, New, and Memorized, in one row when they fit and two rows when they don't, such
/// as at larger text sizes. Total comes first because the others don't add up to it: verses
/// practiced but not yet due are in none of them.
struct FlashcardCountsRow: View {
    let counts: FlashcardDeck.Counts
    let tint: Color
    var spacing: CGFloat = 8

    var body: some View {
        ViewThatFits(in: .horizontal) {
            EqualWidthRow(spacing: spacing) {
                totalChip
                dueChip
                newChip
                memorizedChip
            }
            Grid(horizontalSpacing: spacing, verticalSpacing: spacing) {
                GridRow {
                    totalChip
                    dueChip
                }
                GridRow {
                    newChip
                    memorizedChip
                }
            }
        }
    }

    private var totalChip: some View {
        MetricChip(title: String(localized: "Total"), value: counts.total.formatted(), tint: .secondary, fillsWidth: true)
    }

    private var dueChip: some View {
        MetricChip(title: String(localized: "Due"), value: counts.due.formatted(), tint: .orange, fillsWidth: true)
    }

    private var newChip: some View {
        MetricChip(title: String(localized: "New"), value: counts.new.formatted(), tint: tint, fillsWidth: true)
    }

    private var memorizedChip: some View {
        MetricChip(title: String(localized: "Memorized"), value: counts.memorized.formatted(), tint: .green, fillsWidth: true)
    }
}

/// Lays its children out in one row at equal widths. Its ideal width is the widest child's,
/// times the number of children, so `ViewThatFits` only picks it when every label fits whole.
private struct EqualWidthRow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let widest = sizes.map(\.width).max() ?? 0
        let ideal = widest * CGFloat(subviews.count) + spacing * CGFloat(max(subviews.count - 1, 0))
        return CGSize(width: proposal.width ?? ideal, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let width = (bounds.width - spacing * CGFloat(subviews.count - 1)) / CGFloat(subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + CGFloat(index) * (width + spacing), y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
        }
    }
}
