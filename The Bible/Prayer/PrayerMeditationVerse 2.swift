import SwiftUI

/// A verse about prayer to dwell on while a plain prayer timer runs: one of the guided
/// session's opening verses, chosen at random when the timer starts (see
/// `PrayerTimerController.verseReference`), in the reader's translation.
struct PrayerMeditationVerse: View {
    let reference: String?
    let tint: Color

    var body: some View {
        if let reference, let passage = PrayerPassageText.passage(for: reference, in: BibleData.books) {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(passage.reference) \(BibleRepository.shared.activeTranslation.abbreviation)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)

                Text("\u{201C}\(passage.text)\u{201D}")
                    .font(.callout.italic())
                    .foregroundStyle(.primary)
                    .lineLimit(5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background {
                RoundedRectangle(cornerRadius: AppDesignMetrics.compactControlCornerRadius, style: .continuous)
                    .fill(tint.opacity(0.08))
            }
            .accessibilityElement(children: .combine)
        }
    }
}
