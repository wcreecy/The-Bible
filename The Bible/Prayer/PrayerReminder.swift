import SwiftUI
import UserNotifications

/// A daily "Time to pray" notification that opens the Prayer List.
///
/// It never names a prayer topic, since notifications show on the lock screen.
@MainActor
enum PrayerReminderScheduler {
    static let enabledKey = "prayerReminderEnabled"
    static let hourKey = "prayerReminderHour"
    static let minuteKey = "prayerReminderMinute"
    static let defaultHour = 7
    /// `userInfo["destination"]` value, so tapping the reminder opens the Prayer List.
    static let destination = "prayerList"

    private static let identifier = "prayer-list-daily-reminder"

    static func refresh() async {
        cancel()

        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: enabledKey) else { return }

        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        var components = DateComponents()
        components.hour = defaults.object(forKey: hourKey) as? Int ?? defaultHour
        components.minute = defaults.object(forKey: minuteKey) as? Int ?? 0

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Time to Pray")
        content.body = String(localized: "Take a few minutes with your prayer list.")
        content.sound = .default
        content.userInfo = ["destination": destination]

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

/// Turns the daily prayer reminder on or off and sets its time.
struct PrayerReminderRows: View {
    @AppStorage(PrayerReminderScheduler.enabledKey) private var reminderEnabled = false
    @AppStorage(PrayerReminderScheduler.hourKey) private var reminderHour = PrayerReminderScheduler.defaultHour
    @AppStorage(PrayerReminderScheduler.minuteKey) private var reminderMinute = 0

    @State private var showsNotificationPermissionAlert = false

    var body: some View {
        Toggle(isOn: reminderBinding) {
            Label("Prayer Reminder", systemImage: "bell")
        }
        .accessibilityIdentifier("prayerReminderToggle")
        .alert("Notifications Are Off", isPresented: $showsNotificationPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for this app in Settings to get prayer reminders.")
        }

        if reminderEnabled {
            DatePicker("Remind Me At", selection: reminderTimeBinding, displayedComponents: .hourAndMinute)
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { reminderEnabled },
            set: { newValue in
                guard newValue else {
                    reminderEnabled = false
                    PrayerReminderScheduler.cancel()
                    return
                }
                Task {
                    let allowed = await VOTDNotificationScheduler.requestAuthorizationIfNeeded()
                    reminderEnabled = allowed
                    if allowed {
                        await PrayerReminderScheduler.refresh()
                    } else {
                        showsNotificationPermissionAlert = true
                    }
                }
            }
        )
    }

    private var reminderTimeBinding: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: reminderHour, minute: reminderMinute, second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let components = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                reminderHour = components.hour ?? PrayerReminderScheduler.defaultHour
                reminderMinute = components.minute ?? 0
                Task { await PrayerReminderScheduler.refresh() }
            }
        )
    }
}

/// The reminder on its own, for the prayer screen's menu.
struct PrayerReminderSettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                PrayerReminderRows()
            } footer: {
                Text("A daily notification that opens your prayer list. It never shows what you're praying for.")
            }
        }
        .navigationTitle("Prayer Reminder")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
        }
    }
}
