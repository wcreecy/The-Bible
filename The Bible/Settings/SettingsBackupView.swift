import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Settings > Back Up & Restore: save a backup file, or add what one holds back to the app.
struct SettingsBackupView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var isChoosingFile = false
    @State private var pendingRestore: PendingRestore?
    @State private var outcome: RestoreOutcome?

    var body: some View {
        SettingsDetailForm(title: "Back Up & Restore") {
            // iCloud sync and a backup sound alike, so say what a backup adds before offering one.
            Section {
                Text("iCloud keeps your devices in step, including anything you delete. A backup is a copy from one moment that you keep, so you can bring back something deleted later, or move your notes and prayer lists without iCloud.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let item = ExploreSection.item(for: .backup) {
                    NavigationLink {
                        ExploreDetailView(item: item)
                    } label: {
                        Label("How Backups Work", systemImage: "info.circle")
                    }
                }
            }

            Section {
                AppBackupSaveButton()
            } header: {
                Text("Back Up")
            } footer: {
                Text(AppBackupSaveButton.footer)
            }

            Section {
                Button {
                    isChoosingFile = true
                } label: {
                    Label("Restore from Backup…", systemImage: "arrow.counterclockwise.icloud")
                }
                .accessibilityIdentifier("restoreBackupButton")
            } header: {
                Text("Restore")
            } footer: {
                Text("Choose a backup file to add its notes, highlights, favorites, bookmark, saved cross references, prayer lists, and reading plans. Anything already here stays as it is; nothing is changed or removed. What’s restored syncs to your other devices.")
            }
        }
        .onAppear { ExploreProgress.markTried(.backup) }
        .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: AppBackupDocument.readableContentTypes) { result in
            open(result)
        }
        .confirmationDialog(
            "Restore This Backup?",
            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
            titleVisibility: .visible,
            presenting: pendingRestore
        ) { pending in
            Button("Restore") { restore(pending.backup) }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text(pending.message)
        }
        .alert(
            outcome?.title ?? "",
            isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } }),
            presenting: outcome
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(outcome.message)
        }
    }

    private func open(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            // Files chosen from outside the app's container need access granted first.
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let backup = try AppBackup.decode(Data(contentsOf: url))
            guard backup.counts.total > 0 else {
                outcome = RestoreOutcome(title: "Nothing to Restore", message: "This backup is empty.")
                return
            }
            pendingRestore = PendingRestore(backup: backup)
        } catch let error as AppBackup.ReadError {
            outcome = RestoreOutcome(title: "Can’t Open Backup", message: error.localizedDescription)
        } catch {
            outcome = RestoreOutcome(title: "Can’t Open Backup", message: "The file couldn’t be read. Please try again.")
        }
    }

    private func restore(_ backup: AppBackup) {
        do {
            let result = try AppBackupRestorer.restore(backup, in: modelContext)
            Haptics.success()
            outcome = RestoreOutcome(
                title: result.added.total > 0 ? "Backup Restored" : "Already Up to Date",
                message: result.message
            )
        } catch {
            outcome = RestoreOutcome(title: "Couldn’t Restore", message: "Nothing was added. Please try again.")
        }
    }
}

private struct PendingRestore: Identifiable {
    let id = UUID()
    let backup: AppBackup

    var message: String {
        let date = backup.createdAt.formatted(date: .long, time: .shortened)
        return "This backup from \(date) has \(backup.counts.summary). Anything missing here is added; nothing here is changed or removed."
    }
}

private struct RestoreOutcome: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

/// Saves a backup file through the system's save panel. Used in Back Up & Restore and before
/// Delete All Data.
struct AppBackupSaveButton: View {
    @Environment(\.modelContext) private var modelContext

    var title: LocalizedStringKey = "Save a Backup"

    @State private var document: AppBackupDocument?
    @State private var filename = ""
    @State private var didSave = false
    @State private var failureMessage: String?

    static let footer: LocalizedStringKey = "Saves your notes, highlights, favorites, bookmark, saved cross references, prayer lists, and reading plans to a file you choose where to keep, such as iCloud Drive. Stats and settings aren’t included. The file isn’t protected by Face ID, so keep it somewhere private."

    var body: some View {
        Button {
            Task { await prepare() }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: didSave ? "checkmark.circle.fill" : "square.and.arrow.down")
                    .foregroundStyle(didSave ? Color.green : Color.accentColor)
            }
        }
        .accessibilityValue(didSave ? Text("Saved") : Text(""))
        .accessibilityIdentifier("saveBackupButton")
        .fileExporter(
            isPresented: Binding(get: { document != nil }, set: { if !$0 { document = nil } }),
            document: document,
            contentType: .json,
            defaultFilename: filename
        ) { result in
            document = nil
            if case .success = result {
                didSave = true
                Haptics.success()
            }
        }
        .alert(
            "Couldn’t Make a Backup",
            isPresented: Binding(get: { failureMessage != nil }, set: { if !$0 { failureMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(failureMessage ?? "")
        }
    }

    private func prepare() async {
        do {
            let backup = try AppBackupMaker.make(in: modelContext)
            filename = backup.suggestedFilename
            document = AppBackupDocument(data: try backup.encoded())
        } catch {
            failureMessage = "Your data couldn’t be read. Please try again."
        }
    }
}
