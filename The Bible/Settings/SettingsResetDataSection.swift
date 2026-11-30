import SwiftUI

struct SettingsResetDataSection: View {
    @State private var pendingReset: AppActivityCategory?
    @State private var isChoosingReset = false

    var body: some View {
        Section(
            header: Text("Reset Data").foregroundStyle(.primary),
            footer: Text("Choose the activity data you want to reset. These actions cannot be undone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        ) {
            Button {
                isChoosingReset = true
            } label: {
                Label("Reset Activity Data…", systemImage: "trash")
            }
            .foregroundStyle(.red)
        }
        .headerProminence(.increased)
        .confirmationDialog("Reset Activity Data", isPresented: $isChoosingReset, titleVisibility: .visible) {
            Button("Reset Reading & Study Data", role: .destructive) {
                pendingReset = .reading
            }
            Button("Reset Game Data", role: .destructive) {
                pendingReset = .games
            }
            Button("Reset Both", role: .destructive) {
                pendingReset = .both
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose what you want to remove. You'll review the exact data one more time before resetting it.")
        }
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
        case .both:
            iCloudSyncCoordinator.shared.resetAllGameDataToZero()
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
    case both

    var id: Self { self }

    var displayName: String {
        switch self {
        case .reading: "reading and study statistics"
        case .games: "game statistics"
        case .both: "reading, study, and game statistics"
        }
    }

    var confirmationTitle: String {
        switch self {
        case .reading: "Reset Reading & Study Data?"
        case .games: "Reset Game Data?"
        case .both: "Reset All Activity Data?"
        }
    }

    /// The destructive choice when confirming without holding.
    var confirmTitle: String {
        switch self {
        case .reading: "Reset Reading & Study Data"
        case .games: "Reset Game Data"
        case .both: "Reset All Activity Data"
        }
    }

    var confirmationMessage: String {
        switch self {
        case .reading:
            "All reading statistics, progress, sessions, and study time will be removed, along with prayer and study timer time on every device."
        case .games:
            "All game data will be removed: all-time counters, daily activity, streaks, accuracy trends, per-game charts, and last played."
        case .both:
            "All reading, study, prayer timer, and game data will be removed on every device."
        }
    }
}
