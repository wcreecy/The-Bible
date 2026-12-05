import SwiftUI

/// Privacy for prayer requests: whether titles show on glanceable surfaces, and how to have iOS
/// lock the app. The app has no lock of its own.
struct SettingsPrayerPrivacySection: View {
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false
    @AppStorage(AppStorageKey.namesPrayerRemindersInNotifications) private var namesReminders = false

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

            Toggle(isOn: $namesReminders) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show Reminder Names in Notifications")
                    Text("Prayer reminders say their name, such as Morning Prayer, instead of only Time to Pray. Names can be seen on the Lock Screen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("namePrayerRemindersToggle")
            .onChange(of: namesReminders) {
                // Reminders already scheduled say the old words until they're replaced.
                Task { await PrayerReminderScheduler.refresh() }
            }
        } header: {
            // Not "Prayer Privacy", which the page's title already says.
            Text("Visibility")
        } footer: {
            Text("Request titles and reminder names are never shown by default. Turn these on only if you want them seen at a glance.")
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
