import SwiftData
import SwiftUI

/// Settings > Delete Data: a button for each kind of data, and one for everything.
struct SettingsDeleteDataView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.persistenceStoreMode) private var storeMode

    @State private var counts: [AppDataCategory: Int] = [:]
    @State private var pendingHold: DataDeletion?
    @State private var pendingQuickDeletion: AppDataCategory?
    @State private var failedDeletion: FailedDeletion?

    var body: some View {
        SettingsDetailForm(title: "Delete Data") {
            Section {
                ForEach(AppDataCategory.content) { category in
                    row(for: category)
                }
            } header: {
                Text("Your Content")
            } footer: {
                Text("Things you wrote, saved, or set up. They can't be rebuilt once deleted.")
            }

            Section {
                ForEach(AppDataCategory.stats) { category in
                    row(for: category)
                }
                Button(role: .destructive) {
                    request(.allStats)
                } label: {
                    Label("Delete All Stats", systemImage: "chart.bar.xaxis")
                }
                .foregroundStyle(.red)
                .accessibilityIdentifier("deleteAllStatsButton")
            } header: {
                Text("Stats")
            } footer: {
                Text("What the app records as you read, pray, and play. Deleting stats leaves your content alone.")
            }

            Section {
                Button(role: .destructive) {
                    request(.everything)
                } label: {
                    Label("Delete All Data", systemImage: "trash")
                }
                .foregroundStyle(.red)
                .accessibilityIdentifier("deleteAllDataButton")
            } footer: {
                Text(DataDeletion.everythingFooter(storeMode: storeMode))
            }
        }
        // Presented from the page, outside the Form. The Form builds and rebuilds its sections
        // as it lays out, and a sheet attached to a section can end up presented twice, which
        // makes the first one dismiss itself.
        .task { refreshCounts() }
        // Holding a button takes the place of the alerts and the typed word.
        .sheet(item: $pendingHold) { deletion in
            HoldToConfirmSheet(
                title: deletion.confirmationTitle,
                message: deletion.confirmationMessage(storeMode: storeMode),
                buttonTitle: "Hold to Delete",
                confirmTitle: deletion.confirmTitle,
                holdDuration: 5,
                accessory: deletion == .everything ? AnyView(DeleteAllBackupOffer()) : nil
            ) {
                perform(deletion)
            }
        }
        .confirmationDialog(
            pendingQuickDeletion?.confirmationTitle ?? "",
            isPresented: Binding(
                get: { pendingQuickDeletion != nil },
                set: { if !$0 { pendingQuickDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingQuickDeletion
        ) { category in
            Button("Delete \(category.title)", role: .destructive) {
                perform(.category(category))
            }
            Button("Cancel", role: .cancel) {}
        } message: { category in
            Text(category.confirmationMessage(storeMode: storeMode))
        }
        .alert(
            failedDeletion?.title ?? "",
            isPresented: Binding(
                get: { failedDeletion != nil },
                set: { if !$0 { failedDeletion = nil } }
            ),
            presenting: failedDeletion
        ) { failure in
            Button("Try Again") {
                retry(failure)
            }
            Button("Cancel", role: .cancel) {}
        } message: { failure in
            Text(failure.message)
        }
    }

    private func row(for category: AppDataCategory) -> some View {
        let count = counts[category]
        let isEmpty = count == 0
        return Button {
            request(.category(category))
        } label: {
            LabeledContent {
                if let count {
                    Text(count, format: .number)
                }
            } label: {
                Label {
                    Text(category.title)
                    Text(category.summary)
                } icon: {
                    Image(systemName: category.systemImage)
                        .foregroundStyle(isEmpty ? Color.secondary : Color.red)
                }
            }
        }
        .foregroundStyle(.primary)
        .disabled(isEmpty)
        .accessibilityHint(isEmpty ? "Nothing to delete" : "Deletes \(category.title.lowercased())")
        .accessibilityIdentifier("deleteData-\(category.rawValue)")
    }

    private func request(_ deletion: DataDeletion) {
        Task {
            // Deleting the prayer list must not be a way around its lock.
            if deletion.needsPrayerListAuthentication {
                guard await PrayerPrivacyLock.shared.authenticateToDelete() else { return }
            }
            switch deletion {
            case .category(let category) where !category.needsHoldToConfirm:
                pendingQuickDeletion = category
            default:
                pendingHold = deletion
            }
        }
    }

    private func perform(_ deletion: DataDeletion) {
        Task {
            let result: AppDataDeletionResult
            switch deletion {
            case .category(let category):
                result = AppDataEraser.delete([category], in: modelContext)
            case .allStats:
                result = AppDataEraser.delete(AppDataCategory.stats, in: modelContext)
            case .everything:
                result = await AppDataEraser.deleteEverything(in: modelContext)
            }
            finish(result, isDeletingEverything: deletion == .everything)
        }
    }

    /// Tries again with just what's left; what was already deleted stays deleted.
    private func retry(_ failure: FailedDeletion) {
        Task {
            let remaining = failure.result.failed
            let result = failure.isDeletingEverything
                ? await AppDataEraser.deleteEverything(remaining, in: modelContext)
                : AppDataEraser.delete(remaining, in: modelContext)
            finish(result, isDeletingEverything: failure.isDeletingEverything)
        }
    }

    private func finish(_ result: AppDataDeletionResult, isDeletingEverything: Bool) {
        if result.failed.isEmpty {
            Haptics.success()
        } else {
            failedDeletion = FailedDeletion(result: result, isDeletingEverything: isDeletingEverything)
        }
        refreshCounts()
    }

    private func refreshCounts() {
        var counts: [AppDataCategory: Int] = [:]
        for category in AppDataCategory.allCases {
            counts[category] = AppDataEraser.count(of: category, in: modelContext)
        }
        self.counts = counts
    }
}

/// The last chance to keep a copy before everything is deleted.
private struct DeleteAllBackupOffer: View {
    var body: some View {
        VStack(spacing: 4) {
            AppBackupSaveButton(title: "Save a Backup First")
                .buttonStyle(.bordered)
            Text("Keeps your notes, prayer list, and more in a file you can restore from in Settings › Back Up & Restore.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }
}

/// A deletion that didn't finish: what it deleted, and what Try Again still has to do.
private struct FailedDeletion: Identifiable {
    let id = UUID()
    let result: AppDataDeletionResult
    /// Delete All Data, which still has the pinned verse, reminders, and settings to delete.
    let isDeletingEverything: Bool

    var title: String {
        result.deleted.isEmpty ? "Couldn’t Delete Data" : "Some Data Wasn’t Deleted"
    }

    var message: String {
        result.failureMessage(waitingOnEverythingElse: isDeletingEverything)
    }
}

/// What a confirmation is about to delete: one category, every stat, or everything.
private enum DataDeletion: Identifiable, Hashable {
    case category(AppDataCategory)
    case allStats
    case everything

    var id: Self { self }

    var needsPrayerListAuthentication: Bool {
        switch self {
        case .category(let category): category.needsPrayerListAuthentication
        case .allStats: false
        case .everything: true
        }
    }

    var confirmationTitle: String {
        switch self {
        case .category(let category): category.confirmationTitle
        case .allStats: "Delete All Stats?"
        case .everything: "Delete All Data?"
        }
    }

    /// The destructive choice when confirming without holding.
    var confirmTitle: String {
        switch self {
        case .category(let category): "Delete \(category.title)"
        case .allStats: "Delete All Stats"
        case .everything: "Delete All Data"
        }
    }

    func confirmationMessage(storeMode: PersistenceStoreMode) -> String {
        switch self {
        case .category(let category):
            category.confirmationMessage(storeMode: storeMode)
        case .allStats:
            "Reading stats, prayer and study time, and game stats will be deleted on all your devices. Your notes, highlights, favorites, bookmarks, prayer list, and reading plans stay."
        case .everything:
            if storeMode == .cloudKit {
                "Your notes, highlights, favorites, bookmarks, prayer list, reading plans, and all stats will be deleted on all your devices, along with prayer reminders set to sync. Your pinned verse, unfinished games, and settings are reset on this device."
            } else {
                "Your reading plans and all stats will be deleted on all your devices, along with prayer reminders set to sync. iCloud sync for your library is off, so your notes, highlights, favorites, bookmarks, and prayer list are deleted on this device, along with your pinned verse, unfinished games, and settings."
            }
        }
    }

    /// What Delete All Data reaches, for the footer under it.
    static func everythingFooter(storeMode: PersistenceStoreMode) -> String {
        let reach = storeMode == .cloudKit
            ? "Your content, stats, and synced reminders are also deleted on your other devices signed in to iCloud; the rest is reset on this device only."
            : "Stats, reading plans, and synced reminders are also deleted on your other devices signed in to iCloud; the rest is deleted on this device only."
        return "Deletes everything above, plus your pinned verse, prayer reminders, unfinished games, and settings. \(reach) This can’t be undone."
    }
}
