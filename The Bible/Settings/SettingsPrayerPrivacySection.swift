import SwiftUI

/// Privacy for prayer requests: whether titles show on glanceable surfaces, and how to have iOS
/// lock the app. The app has no lock of its own.
struct SettingsPrayerPrivacySection: View {
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false

    var body: some View {
        Section {
            Toggle(isOn: $showsTitles) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show Request Titles on Home & Widgets")
                    Text("Show selected prayer request titles on your Home card and Guided Prayer widget. There could be sensitive info.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
                .accessibilityIdentifier("showPrayerTitlesToggle")
        } header: {
            // Not "Prayer Privacy", which the page's title already says.
            Text("Visibility")
        } footer: {
            Text("Request titles are never shown by default. Turn this on only if you want them on Home and widgets.")
        }

        Section {
            Label {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Require Face ID")
                    Text("To keep your prayer requests private, have iOS lock the whole app: touch and hold The Bible’s icon on the Home Screen, then choose Require Face ID.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: "faceid")
            }
                .accessibilityElement(children: .combine)
        } header: {
            Text("Lock the App")
        } footer: {
            Text("On devices without Face ID, the option is Require Touch ID or Require Passcode.")
        }
    }
}
