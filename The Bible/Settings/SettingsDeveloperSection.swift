import SwiftUI

#if DEBUG
struct SettingsDeveloperSection: View {
    var body: some View {
        Section {
            NavigationLink {
                SettingsDeveloperToolsView()
            } label: {
                SettingsNavigationRow(
                    title: "Developer Tools",
                    subtitle: "Sample data, resets, streaks, notifications, sync, and diagnostics",
                    systemImage: "wrench.and.screwdriver"
                )
            }
        } header: {
            Label("Developer", systemImage: "hammer")
        } footer: {
            Text("Debug builds only. This section is not included in App Store builds.")
        }
    }
}
#endif
