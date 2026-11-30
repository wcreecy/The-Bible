import SwiftUI

struct SettingsView: View {
    @AppStorage(AppStorageKey.colorSchemePreference) private var colorSchemePreferenceRaw: String = "system"

    var body: some View {
        Form {
            SettingsDestinationSection(
                title: "Personalize App",
                subtitle: "Appearance, Home layout, launch page, and tips",
                systemImage: "paintbrush"
            ) {
                SettingsPersonalizeAppDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            SettingsDestinationSection(
                title: "Bible & Daily Reading",
                subtitle: "Reader, daily goal, and Verse of the Day",
                systemImage: "book"
            ) {
                SettingsBibleAndDailyReadingDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            SettingsDestinationSection(
                title: "Prayer",
                subtitle: "Timer, reminders, and request privacy",
                systemImage: "hands.sparkles"
            ) {
                SettingsPrayerDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            SettingsDestinationSection(
                title: "Alerts & Access",
                subtitle: "Notifications, reminders, and photo access",
                systemImage: "bell.badge"
            ) {
                SettingsAlertsAndAccessDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            SettingsDestinationSection(
                title: "Data & Privacy",
                subtitle: "iCloud sync, reset options, and privacy policy",
                systemImage: "lock.shield"
            ) {
                SettingsDataAndPrivacyDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            SettingsDestinationSection(
                title: "Support & About",
                subtitle: "Feedback, ratings, credits, and app version",
                systemImage: "heart.text.square"
            ) {
                SettingsSupportAndAboutDetailView()
            }
                .listRowBackground(HeroCardListRowBackground())

            #if DEBUG
            SettingsDeveloperSection()
                .listRowBackground(HeroCardListRowBackground())
            #endif
        }
        .labelStyle(.settingsRow)
        .scrollContentBackground(.hidden)
        .background(AppBackgroundView(tab: .more))
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .formStyle(.grouped)
        .listSectionSpacing(.compact)
        .defaultScrollAnchor(.top)
        .preferredColorScheme((ColorSchemePreference(rawValue: colorSchemePreferenceRaw) ?? .system).colorScheme)
    }
}

/// A single destination in the Settings directory, keeping the first screen easy to scan.
private struct SettingsDestinationSection<Destination: View>: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let systemImage: String
    let destination: Destination

    init(
        title: LocalizedStringResource,
        subtitle: LocalizedStringResource,
        systemImage: String,
        @ViewBuilder destination: () -> Destination
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.destination = destination()
    }

    var body: some View {
        Section {
            NavigationLink {
                destination
            } label: {
                SettingsNavigationRow(
                    title: title,
                    subtitle: subtitle,
                    systemImage: systemImage
                )
            }
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }
        .environment(
            CloudKitManager(containerIdentifier: "iCloud.creecy.bible")
        )
}
