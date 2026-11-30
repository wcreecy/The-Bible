import SwiftUI

struct SettingsResetDataSection: View {
    @State private var pendingReset: AppActivityCategory?

    var body: some View {
        Section(
            header: Text("Reset Data").foregroundStyle(.primary),
            footer: Text("Reset your all-time game statistics or reading and study stats. These actions cannot be undone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        ) {
            Button(role: .destructive) {
                pendingReset = .games
            } label: {
                Label("Reset All Game Stats", systemImage: "trash")
            }

            Button(role: .destructive) {
                pendingReset = .reading
            } label: {
                Label("Reset All Reading Stats", systemImage: "trash")
            }
        }
        .headerProminence(.increased)
        // Holding a button takes the place of the alerts and the typed word.
        .sheet(item: $pendingReset) { category in
            HoldToConfirmSheet(
                title: category.confirmationTitle,
                message: category.confirmationMessage,
                buttonTitle: "Hold to Reset",
                confirmTitle: category.confirmTitle,
                holdDuration: 5
            ) {
                performReset(category)
            }
        }
    }

    private func performReset(_ category: AppActivityCategory) {
        switch category {
        case .games:
            // Full wipe: counters, daily maps (overall + per-game), and last played.
            iCloudSyncCoordinator.shared.resetAllGameDataToZero()
        case .reading:
            // Clears local data and iCloud copies, then stamps a reset epoch so
            // older devices cannot restore the deleted reading history.
            // Also clears prayer and study time on every device, since they appear under Reading Stats.
            iCloudSyncCoordinator.shared.resetAllBibleStatsAndSessions()
        }

        // Reading time comes from reading stats and game time from the game ledger,
        // so each reset above also clears the matching Your Stats card totals.
        Haptics.success()
    }
}

private enum AppActivityCategory: Identifiable {
    case reading
    case games

    var id: Self { self }

    var displayName: String {
        switch self {
        case .reading: "reading and study statistics"
        case .games: "game statistics"
        }
    }

    var confirmationTitle: String {
        switch self {
        case .reading: "Reset All Reading Stats?"
        case .games: "Reset All Game Stats?"
        }
    }

    /// The destructive choice when confirming without holding.
    var confirmTitle: String {
        switch self {
        case .reading: "Reset Reading Stats"
        case .games: "Reset Game Stats"
        }
    }

    var confirmationMessage: String {
        switch self {
        case .reading:
            "All reading statistics, progress, sessions, and study time will be removed, along with prayer and study timer time on every device."
        case .games:
            "All game data will be removed: all-time counters, daily activity, streaks, accuracy trends, per-game charts, and last played."
        }
    }
}
