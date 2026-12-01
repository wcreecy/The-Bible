import SwiftUI

/// Privacy controls for prayer titles on device and glanceable surfaces.
struct SettingsPrayerPrivacySection: View {
    @AppStorage(AppStorageKey.locksPrayerList) private var locksPrayerList = false
    @AppStorage(AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces) private var showsTitles = false
    @State private var privacyLock = PrayerPrivacyLock.shared

    var body: some View {
        Section {
            Toggle(isOn: lockBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Lock Prayer List")
                    Text("Require Face ID, Touch ID, or your device passcode to view prayer requests as there could be sensitive info shown.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
                .accessibilityIdentifier("lockPrayerListToggle")

            Toggle(isOn: $showsTitles) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text("Show Request Titles on Home & Widgets")
                        if locksPrayerList {
                            Image(systemName: "lock.fill")
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                        }
                    }
                    Text(titleSharingDescription)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
                .disabled(locksPrayerList)
                .accessibilityIdentifier("showPrayerTitlesToggle")
                .onChange(of: locksPrayerList) { _, locked in
                    if locked {
                        showsTitles = false
                    }
                }
        } header: {
            // Not "Prayer Privacy", which the page's title already says.
            Text("Lock & Visibility")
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

    private var titleSharingDescription: String {
        if locksPrayerList {
            return "Turn off Lock Prayer List to show request titles on glanceable surfaces."
        }
        return "Show selected prayer request titles on your Home card and Guided Prayer widget. There could be sensitive info."
    }
}
