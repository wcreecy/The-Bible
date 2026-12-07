import SwiftUI
import UserNotifications

/// The Streak Reminder toggle and its time, on the Notifications page.
struct StreakReminderRows: View {
    @AppStorage(StreakReminderScheduler.enabledKey) private var reminderEnabled = false
    @AppStorage(StreakReminderScheduler.hourKey) private var reminderHour = StreakReminderScheduler.defaultHour
    @AppStorage(StreakReminderScheduler.minuteKey) private var reminderMinute = 0

    @State private var showsNotificationPermissionAlert = false

    var body: some View {
        Toggle(isOn: reminderBinding) {
            Label("Streak Reminder", systemImage: "bell.badge")
        }
        .accessibilityIdentifier("streakReminderToggle")
        .alert("Notifications Are Off", isPresented: $showsNotificationPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for this app in Settings to get streak reminders.")
        }

        if reminderEnabled {
            DatePicker(
                "Remind Me At",
                selection: reminderTimeBinding,
                displayedComponents: .hourAndMinute
            )
            .accessibilityIdentifier("streakReminderTimePicker")
        }
    }

    private var reminderBinding: Binding<Bool> {
        Binding(
            get: { reminderEnabled },
            set: { newValue in
                guard newValue else {
                    reminderEnabled = false
                    Task { await StreakReminderScheduler.cancel() }
                    return
                }
                Task {
                    let allowed = await VOTDNotificationScheduler.requestAuthorizationIfNeeded()
                    reminderEnabled = allowed
                    if allowed {
                        await StreakReminderScheduler.refresh()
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
                reminderHour = components.hour ?? StreakReminderScheduler.defaultHour
                reminderMinute = components.minute ?? 0
                Task { await StreakReminderScheduler.refresh() }
            }
        )
    }
}

/// Schedules an evening reminder on days without reading yet.
///
/// Local notifications can't check for reading when they fire, so one is scheduled for
/// each of the next few days, and today's is left out once today counts. The app calls
/// `refresh()` whenever it becomes active or moves to the background.
@MainActor
enum StreakReminderScheduler {
    static let enabledKey = "streakReminderEnabled"
    static let hourKey = "streakReminderHour"
    static let minuteKey = "streakReminderMinute"
    static let defaultHour = 20
    /// `userInfo["destination"]` value, so tapping the reminder opens Home.
    static let destination = "readingStreak"

    private static let identifierPrefix = "reading-streak-reminder-"
    private static let daysAhead = 7

    static func refresh(now: Date = Date()) async {
        await cancel()

        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: enabledKey) else { return }

        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        let hour = defaults.object(forKey: hourKey) as? Int ?? defaultHour
        let minute = defaults.object(forKey: minuteKey) as? Int ?? 0
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: now)
        let summary = StreakTracker.summary(now: now)

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fireDate > now else { continue }
            if offset == 0 && summary.readToday { continue }

            let content = UNMutableNotificationContent()
            // Today's streak is known, so today's reminder can be specific.
            let wording = StreakWording.reminder(current: offset == 0 ? summary.current : 0)
            content.title = wording.title
            content.body = wording.body
            content.sound = .default
            content.userInfo = ["destination": destination]

            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = identifierPrefix + BibleStatsStore.isoDateString(day)
            try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    static func cancel() async {
        let center = UNUserNotificationCenter.current()
        let identifiers = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
}
