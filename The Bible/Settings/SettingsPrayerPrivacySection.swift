import SwiftUI

/// Privacy controls for prayer titles on device and glanceable surfaces.
struct SettingsPrayerPrivacySection: View {
    @AppStorage(AppStorageKey.locksPrayerList) private var locksPrayerList = false
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false
    @State private var privacyLock = PrayerPrivacyLock.shared

    var body: some View {
        Section("Prayer") {
            Toggle("Lock Prayer List", isOn: lockBinding)
                .accessibilityIdentifier("lockPrayerListToggle")

            Toggle("Show Request Titles on Home & Widgets", isOn: $showsTitles)
                .disabled(locksPrayerList)
                .accessibilityIdentifier("showPrayerTitlesToggle")
                .onChange(of: locksPrayerList) { _, locked in
                    if locked {
                        showsTitles = false
                    }
                }
        } footer: {
            Text(locksPrayerList
                 ? "Request titles stay hidden on Home and widgets while your Prayer List is locked."
                 : "Request titles are never shown by default. Turn this on only if you want them on Home and widgets.")
        }
    }

    private var lockBinding: Binding<Bool> {
        Binding(
            get: { locksPrayerList },
            set: { shouldLock in
                if shouldLock {
                    Task { _ = await privacyLock.enableLock() }
                } else {
                    privacyLock.disableLock()
                }
            }
        )
    }
}
