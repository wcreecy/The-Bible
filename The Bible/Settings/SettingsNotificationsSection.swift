import SwiftUI

/// Every notification and alarm the app can send, in one place. Each control is the same one
/// shown in its feature's settings, using the same saved setting, so the two always agree.
struct SettingsNotificationsSection: View {
    var body: some View {
        Section {
            NotificationAccessRow()
        } header: {
            Text("Access")
        } footer: {
            Text("Notifications must be allowed for the reminders below.")
        }

        Section {
            VOTDNotificationToggle(showsIcon: true)
        } header: {
            Text("Verse of the Day")
        } footer: {
            Text("Sent at your refresh times, which you can change in Verse of the Day settings.")
        }

        Section {
            StreakReminderRows()
        } header: {
            Text("Reading Streak")
        } footer: {
            Text("Skipped on days you've already met your daily goal.")
        }

        Section {
            ReadingPlanReminderRows()
        } header: {
            Text("Reading Plan")
        } footer: {
            Text("A daily reminder with your next readings. It's skipped once you've read today.")
        }
        Section {
            FlashcardReminderRows()
        } header: {
            Text("Flashcards")
        } footer: {
            Text("Sent only on days when saved verses are due for review.")
        }

        Section {
            PrayerRemindersLinkRow()
        } header: {
            Text("Prayer")
        } footer: {
            Text("Reminders that start a guided prayer or a prayer timer when tapped. They never show what you're praying for.")
        }

        if #available(iOS 26.1, *) {
            Section {
                PrayerTimerAlarmToggle()
            } header: {
                Text("Prayer Timer")
            } footer: {
                Text("Lets the timer ring as an alarm when it finishes.")
            }
        }
    }
}
