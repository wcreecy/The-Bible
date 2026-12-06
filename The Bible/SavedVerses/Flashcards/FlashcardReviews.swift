import SwiftData
import SwiftUI
import UserNotifications

/// When this device's practiced verses fall due, kept in `UserDefaults` so Daily Steps and the
/// reminder can tell what's due without opening SwiftData. Not synced: each device rebuilds
/// it from the synced favorites (`FlashcardReviewMonitor`).
nonisolated struct FlashcardReviewSnapshot: Codable, Equatable, Sendable {
    /// Each practiced verse's next review, earliest first. Skipped verses are left out.
    var dueDates: [Date] = []
    /// New verses that can start today, within the daily limit.
    var newToday = 0

    func dueCount(at date: Date) -> Int {
        dueDates.prefix { $0 <= date }.count
    }

    init(dueDates: [Date] = [], newToday: Int = 0) {
        self.dueDates = dueDates.sorted()
        self.newToday = newToday
    }

    @MainActor
    init(favorites: [Favorite], newPerDay: Int?, now: Date = Date()) {
        let entries = favorites.map { FlashcardDeck.Entry($0) }
        let practiced = favorites.filter { !$0.memorySkipped && $0.memoryPracticedAt != nil }
        self.init(
            dueDates: practiced.compactMap(\.memoryDueAt),
            newToday: FlashcardDeck.counts(for: entries, newPerDay: newPerDay, now: now).newToday
        )
    }

    static func load(from defaults: UserDefaults = .standard) -> FlashcardReviewSnapshot {
        guard let data = defaults.data(forKey: AppStorageKey.flashcardsReviewSnapshot),
              let snapshot = try? JSONDecoder().decode(FlashcardReviewSnapshot.self, from: data) else {
            return FlashcardReviewSnapshot()
        }
        return snapshot
    }

    func save(to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: AppStorageKey.flashcardsReviewSnapshot)
    }
}

/// Keeps `FlashcardReviewSnapshot` and the reminder in step with the favorites, from the root
/// of the app, so they're right even when no Flashcards screen has been opened.
struct FlashcardReviewMonitor: View {
    @Query private var favorites: [Favorite]
    @AppStorage(AppStorageKey.flashcardsNewPerDay) private var newPerDay: FlashcardNewPerDay = .five
    @Environment(\.scenePhase) private var scenePhase

    /// Changes whenever a verse's schedule, or whether it's skipped, does.
    private var signature: [Double] {
        favorites.map { ($0.memoryDueAt?.timeIntervalSince1970 ?? -1) + ($0.memorySkipped ? 0.5 : 0) }
    }

    var body: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear(perform: update)
            .onChange(of: signature) { _, _ in update() }
            .onChange(of: newPerDay) { _, _ in update() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { update() }
            }
    }

    private func update() {
        let snapshot = FlashcardReviewSnapshot(favorites: favorites, newPerDay: newPerDay.limit)
        if snapshot != FlashcardReviewSnapshot.load() {
            snapshot.save()
        }
        Task { await FlashcardReminderScheduler.refresh() }
    }
}

/// An optional daily reminder, at a chosen time, on days when verses are due for review.
///
/// Like the reading plan reminder, one notification is scheduled for each of the next few
/// days, and only for days when something will be due by then.
@MainActor
enum FlashcardReminderScheduler {
    static let defaultHour = 18
    /// `userInfo["destination"]` value, so tapping the reminder opens Flashcards.
    static let destination = "flashcards"

    private static let identifierPrefix = "flashcards-reminder-"
    private static let daysAhead = 7

    static func refresh(now: Date = Date()) async {
        await cancel()

        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppStorageKey.flashcardsReminderEnabled) else { return }

        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        default:
            return
        }

        let snapshot = FlashcardReviewSnapshot.load(from: defaults)
        let hour = defaults.object(forKey: AppStorageKey.flashcardsReminderHour) as? Int ?? defaultHour
        let minute = defaults.object(forKey: AppStorageKey.flashcardsReminderMinute) as? Int ?? 0
        let calendar = Calendar.autoupdatingCurrent
        let today = calendar.startOfDay(for: now)

        for offset in 0..<daysAhead {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fireDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day),
                  fireDate > now else { continue }
            // Only reviews already scheduled are counted, so later days are never overstated.
            let due = snapshot.dueCount(at: fireDate)
            guard due > 0 else { continue }

            let content = UNMutableNotificationContent()
            content.title = String(localized: "Flashcards")
            content.body = due == 1
                ? String(localized: "1 verse is due for review.")
                : String(localized: "\(due) verses are due for review.")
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

/// The flashcards reminder toggle and its time. Shown on the Flashcards start screen and on
/// the Notifications page; both use the same saved settings.
struct FlashcardReminderRows: View {
    @AppStorage(AppStorageKey.flashcardsReminderEnabled) private var reminderEnabled = false
    @AppStorage(AppStorageKey.flashcardsReminderHour) private var reminderHour = FlashcardReminderScheduler.defaultHour
    @AppStorage(AppStorageKey.flashcardsReminderMinute) private var reminderMinute = 0
    var tint: Color?

    @State private var showsNotificationPermissionAlert = false

    var body: some View {
        Toggle(isOn: reminderBinding) {
            Label("Review Reminder", systemImage: "bell.badge")
        }
        .tint(tint)
        .alert("Notifications Are Off", isPresented: $showsNotificationPermissionAlert) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow notifications for this app in Settings to get flashcard reminders.")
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
                    Task { await FlashcardReminderScheduler.cancel() }
                    return
                }
                Task {
                    let allowed = await VOTDNotificationScheduler.requestAuthorizationIfNeeded()
                    reminderEnabled = allowed
                    if allowed {
                        await FlashcardReminderScheduler.refresh()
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
                reminderHour = components.hour ?? FlashcardReminderScheduler.defaultHour
                reminderMinute = components.minute ?? 0
                Task { await FlashcardReminderScheduler.refresh() }
            }
        )
    }
}
