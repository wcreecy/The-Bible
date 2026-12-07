import SwiftUI

/// Once, after updating from a version that counted minutes: how stats count days now, and
/// that past reading and prayer came along. Only for someone who had stats then
/// (`LegacyStatsImporter` sets the flag); new installs never see it.
struct StatsChangeNotice: ViewModifier {
    /// False while something else covers the app, such as the prayer screen; the note waits.
    let canShow: Bool

    @AppStorage(AppStorageKey.statsChangeNoticePendingV1) private var isPending = false
    @State private var isPresented = false
    /// Set by See Stats; Stats opens once the sheet has gone.
    @State private var opensStats = false

    func body(content: Content) -> some View {
        content
            // A moment after launch, so it doesn't arrive with the first frame.
            .task(id: isPending && canShow) {
                guard isPending, canShow else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                isPresented = true
            }
            .sheet(isPresented: $isPresented, onDismiss: {
                isPending = false
                if opensStats {
                    opensStats = false
                    AppRouter.shared.open(.stats(.reading))
                }
            }) {
                StatsChangeNoticeSheet { openStats in
                    opensStats = openStats
                    isPresented = false
                }
            }
    }
}

private struct StatsChangeNoticeSheet: View {
    /// Called with whether to open Stats.
    let onFinish: (Bool) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "calendar.badge.checkmark")
                        .font(.system(size: 44))
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Your Stats Now Count Days, Not Minutes")
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("A short reading counts as much as a long one. A day counts after a minute of reading or prayer, on any of your devices.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        point("flame.fill", "Your streak is the days in a row you read. There's no daily goal to set.")
                        point("chart.bar", "Stats shows the days you read and prayed, and the chapters and books you've read.")
                        point("clock.arrow.circlepath", "Your past reading and prayer came with you as days. The oldest days, more than 2 years ago for reading and 6 months for prayer, aren't on the calendar, but your longest streak is kept.")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        onFinish(false)
                    } label: {
                        Text("Continue").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("statsChangeNoticeContinue")

                    Button("See Stats") { onFinish(true) }
                        .accessibilityIdentifier("statsChangeNoticeSeeStats")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
        .presentationDetents([.large])
    }

    private func point(_ systemImage: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(.orange)
        }
    }
}
