import SwiftUI

/// Prayer requests can be personal. The app doesn't lock them itself: iOS can require Face ID
/// to open the whole app, which also covers the app switcher. Request titles stay off Home and
/// the Guided Prayer widget unless the person turns them on.
enum PrayerPrivacy {
    /// Whether request titles may appear on Home and the Guided Prayer widget. Off by default.
    static var showsTitlesOnGlanceableSurfaces: Bool {
        UserDefaults.standard.bool(forKey: AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces)
    }

    /// Whether prayer reminders say their own name on the Lock Screen. Off by default: a name
    /// is typed freely, so it could say what's being prayed for.
    nonisolated static var namesRemindersInNotifications: Bool {
        UserDefaults.standard.bool(forKey: AppStorageKey.namesPrayerRemindersInNotifications)
    }

    /// Earlier versions had their own Prayer List lock. Once, someone who had it on is told it's
    /// gone and how to have iOS lock the app instead; then the old setting is removed.
    static func retireAppLockIfNeeded(in defaults: UserDefaults) {
        guard defaults.object(forKey: AppStorageKey.retiredLocksPrayerList) != nil else { return }
        if defaults.bool(forKey: AppStorageKey.retiredLocksPrayerList) {
            defaults.set(true, forKey: AppStorageKey.prayerLockRemovalNoticePending)
            defaults.set(false, forKey: AppStorageKey.prayerPrivacyNoteDismissed)
        }
        defaults.removeObject(forKey: AppStorageKey.retiredLocksPrayerList)
    }
}

/// Shown at the top of the Prayer List until dismissed: how to keep requests private.
struct PrayerPrivacyNote: View {
    @AppStorage(AppStorageKey.prayerPrivacyNoteDismissed) private var isDismissed = false
    @AppStorage(AppStorageKey.prayerLockRemovalNoticePending) private var lockWasRemoved = false

    var body: some View {
        if !isDismissed {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Label(
                        lockWasRemoved ? "The Prayer List Lock Has Moved" : "Keeping Your Prayers Private",
                        systemImage: "lock.shield"
                    )
                    .font(.headline)

                    Text(lockWasRemoved
                         ? "The Bible no longer has its own lock. To keep using Face ID, have iOS lock the whole app: touch and hold The Bible’s icon on the Home Screen, then choose Require Face ID."
                         : "Prayer requests can be personal. To require Face ID to open the app, touch and hold The Bible’s icon on the Home Screen, then choose Require Face ID.")

                    Text("Your requests stay off Home and the Guided Prayer widget unless you choose to show them in Settings › Prayer Privacy.")
                        .foregroundStyle(.secondary)

                    Button("Got It") {
                        withAnimation {
                            isDismissed = true
                            lockWasRemoved = false
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .font(.subheadline)
                .padding(.vertical, 4)
            }
        }
    }
}
