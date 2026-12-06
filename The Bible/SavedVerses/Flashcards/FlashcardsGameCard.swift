import SwiftUI

/// The Games tab's way into flashcards: what's due, and a button to practice.
struct FlashcardsGameCard: View {
    let favorites: [Favorite]
    var usesExpandedLayout = false
    let onPractice: () -> Void
    let onOpenFavorites: () -> Void

    private let tint = Color.purple

    private var counts: FlashcardDeck.Counts {
        FlashcardDeck.counts(for: favorites.map { FlashcardDeck.Entry($0) })
    }

    var body: some View {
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

                    Button(action: onOpenFavorites) {
                        Label("Open Saved Verses", systemImage: "heart")
                    }
                    .buttonStyle(GameSecondaryButtonStyle(tint: tint))
                } else {
                    HStack(spacing: 8) {
                        MetricChip(title: String(localized: "Due"), value: counts.due.formatted(), tint: .orange, fillsWidth: true)
                        MetricChip(title: String(localized: "New"), value: counts.new.formatted(), tint: tint, fillsWidth: true)
                        MetricChip(title: String(localized: "Memorized"), value: counts.memorized.formatted(), tint: .green, fillsWidth: true)
                    }

                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Button(action: onPractice) {
                        Label(counts.due > 0 ? "Review Due Verses" : "Practice", systemImage: "play.fill")
                    }
                    .buttonStyle(GameProminentButtonStyle(tint: tint))
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var status: String {
        if counts.due > 0 {
            return counts.due == 1 ? String(localized: "1 verse is due for review.") : String(localized: "\(counts.due) verses are due for review.")
        }
        if counts.new > 0 {
            return counts.new == 1 ? String(localized: "1 verse is waiting to be learned.") : String(localized: "\(counts.new) verses are waiting to be learned.")
        }
        if let next = counts.nextDue {
            return String(localized: "All caught up. The next review is \(next.formatted(.relative(presentation: .named))).")
        }
        return String(localized: "All caught up.")
    }
}
