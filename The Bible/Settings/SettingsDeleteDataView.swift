import SwiftData
import SwiftUI

/// Settings > Delete Data: a button for each kind of data, and one for everything.
struct SettingsDeleteDataView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var counts: [AppDataCategory: Int] = [:]
    @State private var pendingHold: DataDeletion?
    @State private var pendingQuickDeletion: AppDataCategory?
    @State private var failedDeletion: DataDeletion?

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
                Text("Deletes everything above, plus your pinned verse, prayer reminders, and settings. Deletions also apply to your other devices signed in to iCloud and can't be undone.")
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
                message: deletion.confirmationMessage,
                buttonTitle: "Hold to Delete",
                confirmTitle: deletion.confirmTitle,
                holdDuration: 5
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
            Text(category.confirmationMessage)
        }
        .alert(
            "Couldn’t Delete Data",
            isPresented: Binding(
                get: { failedDeletion != nil },
                set: { if !$0 { failedDeletion = nil } }
            ),
            presenting: failedDeletion
        ) { deletion in
            Button("Try Again") {
                perform(deletion)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Nothing was deleted. Please try again.")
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
            do {
                switch deletion {
                case .category(let category):
                    try AppDataEraser.delete(category, in: modelContext)
                case .allStats:
                    for category in AppDataCategory.stats {
                        try AppDataEraser.delete(category, in: modelContext)
                    }
                case .everything:
                    try await AppDataEraser.deleteEverything(in: modelContext)
                }
                Haptics.success()
            } catch {
                modelContext.rollback()
                failedDeletion = deletion
            }
            refreshCounts()
        }
    }

    private func refreshCounts() {
        var counts: [AppDataCategory: Int] = [:]
        for category in AppDataCategory.allCases {
            counts[category] = AppDataEraser.count(of: category, in: modelContext)
        }
        self.counts = counts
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

    var confirmationMessage: String {
        switch self {
        case .category(let category):
            category.confirmationMessage
        case .allStats:
            "Reading stats, prayer and study time, and game stats will be deleted on all your devices. Your notes, highlights, favorites, bookmarks, prayer list, and reading plans stay."
        case .everything:
            "Your notes, highlights, favorites, bookmarks, prayer list, reading plans, reading stats, prayer and study time, game stats, reminders, and settings will be deleted on all your devices."
        }
    }
}
