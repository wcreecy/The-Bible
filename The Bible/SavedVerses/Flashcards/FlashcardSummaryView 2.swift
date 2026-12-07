import SwiftData
import SwiftUI

/// How a session went: cards known on the first try, the ones that needed practice, and
/// where to go next.
struct FlashcardSummaryView: View {
    let session: FlashcardSession<PersistentIdentifier>
    let favoritesByID: [PersistentIdentifier: Favorite]
    /// Memorized verses before the session, to show how many it added.
    let memorizedBefore: Int
    let tint: Color
    let onPracticeAgain: ([PersistentIdentifier]) -> Void
    let onNewSession: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var ringProgress = 0.0

    private var practiced: Int { session.finished.count }

    private var firstTryShare: Double {
        practiced == 0 ? 0 : Double(session.firstTryCount) / Double(practiced)
    }

    private var memorizedNow: Int {
        favoritesByID.values.filter { FlashcardScheduler.stage(of: $0.memory) == .memorized }.count
    }

    private var neededPractice: [Favorite] {
        session.neededPractice.compactMap { favoritesByID[$0] }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header

                HStack(spacing: 10) {
                    MetricChip(title: String(localized: "First Try"), value: session.firstTryCount.formatted(), tint: .green, fillsWidth: true)
                    MetricChip(title: String(localized: "Needed Practice"), value: neededPractice.count.formatted(), tint: .orange, fillsWidth: true)
                    MetricChip(title: String(localized: "Memorized"), value: memorizedText, tint: tint, fillsWidth: true)
                }

                if !practicedVerses.isEmpty {
                    sessionList
                }

                VStack(spacing: 10) {
                    // The most useful next step leads: what needed practice, or else a new session.
                    if neededPractice.isEmpty {
                        newSessionButton
                            .buttonStyle(GameProminentButtonStyle(tint: tint))
                            .hoverEffect(.lift)
                    } else {
                        Button {
                            onPracticeAgain(neededPractice.map(\.persistentModelID))
                        } label: {
                            Label("Practice These Again", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(GameProminentButtonStyle(tint: tint))
                        .hoverEffect(.lift)
                    }
                    Button {
                        onPracticeAgain(session.cards.map(\.id).filter { favoritesByID[$0] != nil })
                    } label: {
                        Label("Replay This Session", systemImage: "arrow.trianglehead.2.clockwise")
                    }
                    .buttonStyle(GameSecondaryButtonStyle(tint: tint))
                    .hoverEffect(.lift)
                    if !neededPractice.isEmpty {
                        newSessionButton
                            .buttonStyle(GameSecondaryButtonStyle(tint: tint))
                            .hoverEffect(.lift)
                    }
                    Button("Done") { dismiss() }
                        .font(.headline)
                        .tint(tint)
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear {
            withAnimation(.spring(response: 1.0, dampingFraction: 0.85).delay(0.15)) {
                ringProgress = firstTryShare
            }
        }
    }

    private var newSessionButton: some View {
        Button(action: onNewSession) {
            Label("New Session", systemImage: "rectangle.on.rectangle.angled")
        }
    }

    private var memorizedText: String {
        let added = memorizedNow - memorizedBefore
        return added > 0 ? "\(memorizedNow.formatted()) (+\(added.formatted()))" : memorizedNow.formatted()
    }

    private var header: some View {
        VStack(spacing: 14) {
            ProgressRing(progress: ringProgress, lineWidth: 12, size: 128, tint: .green) {
                VStack(spacing: 0) {
                    Text("\(session.firstTryCount)/\(practiced)")
                        .font(.title.weight(.bold))
                        .monospacedDigit()
                    Text("first try")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(session.firstTryCount) of \(practiced) known on the first try")

            Text(session.isFinished ? "Session Complete" : "Session Ended")
                .font(.title.weight(.bold))
                .fontDesign(.rounded)
            Text(practiced == 1 ? "You practiced 1 verse." : "You practiced \(practiced) verses.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 8)
    }

    /// Every verse finished this session, the ones that needed practice first, each with
    /// when it comes back.
    private var practicedVerses: [Favorite] {
        let needed = session.neededPractice
        let firstTry = session.finished.filter { !needed.contains($0) }
        return (needed + firstTry).compactMap { favoritesByID[$0] }
    }

    private var sessionList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("This Session")
                .font(.title3.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(Array(practicedVerses.enumerated()), id: \.element.persistentModelID) { index, favorite in
                    if index > 0 { Divider() }
                    sessionRow(favorite)
                }
            }
            .padding(.horizontal, AppDesignMetrics.cardPadding)
            .padding(.vertical, 4)
            .heroCardSurface()
        }
    }

    private func sessionRow(_ favorite: Favorite) -> some View {
        let neededPractice = session.outcomes[favorite.persistentModelID] == .neededPractice
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: neededPractice ? "arrow.counterclockwise.circle.fill" : "checkmark.circle.fill")
                .font(.title3)
                .foregroundStyle(neededPractice ? .orange : .green)
                .accessibilityLabel(neededPractice ? "Needed practice" : "First try")
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(favorite.reference)
                        .font(.headline)
                    Spacer(minLength: 8)
                    if let due = favorite.memoryDueAt {
                        Text(FlashcardScheduler.nextReviewText(for: due))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Text(favorite.currentVerseText)
                    .font(.subheadline)
                    .fontDesign(.serif)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
