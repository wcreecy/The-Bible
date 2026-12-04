import SwiftUI

struct SettingsView: View {
    @AppStorage(AppStorageKey.colorSchemePreference) private var colorSchemePreferenceRaw: String = "system"
    @State private var searchText = ""

    private var trimmedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        Form {
            Group {
                if trimmedSearchText.isEmpty {
                    SettingsAppLinksSection()
                    SettingsBibleLinksSection()
                    SettingsPrayerLinksSection()
                    SettingsGamesLinksSection()
                    SettingsNotificationsAndPermissionsSection()
                    SettingsDataManagementLinksSection()
                    SettingsAboutSection()

                    #if DEBUG
                    SettingsDeveloperSection()
                    #endif
                } else {
                    SettingsSearchResults(query: trimmedSearchText)
                }
            }
            .listRowBackground(HeroCardListRowBackground())
        }
        .labelStyle(.settingsRow)
        .scrollContentBackground(.hidden)
        .background(AppBackgroundView(tab: .more))
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .defaultScrollAnchor(.top)
        .searchable(text: $searchText, prompt: "Search Settings")
        .preferredColorScheme((ColorSchemePreference(rawValue: colorSchemePreferenceRaw) ?? .system).colorScheme)
    }
}

#Preview {
    NavigationStack { SettingsView() }
        .environment(
            CloudKitManager(containerIdentifier: AppIdentifiers.iCloudContainer)
        )
}
