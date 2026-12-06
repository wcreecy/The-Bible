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

                if !neededPractice.isEmpty {
                    practiceList
                }

                VStack(spacing: 10) {
                    if !neededPractice.isEmpty {
                        Button {
                            onPracticeAgain(neededPractice.map(\.persistentModelID))
                        } label: {
                            Label("Practice These Again", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(GameProminentButtonStyle(tint: tint))
                    }
                    Button(action: onNewSession) {
                        Label("New Session", systemImage: "rectangle.on.rectangle.angled")
                    }
                    .buttonStyle(neededPractice.isEmpty ? AnyButtonStyle(GameProminentButtonStyle(tint: tint)) : AnyButtonStyle(GameSecondaryButtonStyle(tint: tint)))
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

    private var practiceList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Needed Practice")
                .font(.title3.weight(.semibold))
            VStack(spacing: 0) {
                ForEach(Array(neededPractice.enumerated()), id: \.element.persistentModelID) { index, favorite in
                    if index > 0 { Divider() }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(favorite.reference)
                            .font(.headline)
                        Text(favorite.currentVerseText)
                            .font(.subheadline)
                            .fontDesign(.serif)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, AppDesignMetrics.cardPadding)
            .padding(.vertical, 4)
            .heroCardSurface()
        }
    }
}

/// Lets one button switch between two styles.
private struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<Style: ButtonStyle>(_ style: Style) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
