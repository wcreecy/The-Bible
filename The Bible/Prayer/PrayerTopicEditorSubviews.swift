import SwiftData
import SwiftUI
import UIKit

/// Summarizes a nested topic setting without adding another full section to the editor.
struct PrayerTopicEditorNavigationRow: View {
    let title: LocalizedStringKey
    let subtitle: String
    let systemImage: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.tint)
        }
    }
}

/// The topic's category, with the one its words suggest when it's still General.
struct PrayerTopicCategorySection: View {
    @Binding var category: PrayerCategory
    let suggestedCategory: PrayerCategory?

    var body: some View {
        Section {
            Picker(selection: $category) {
                ForEach(PrayerCategory.allCases) { category in
                    Label(category.title, systemImage: category.systemImage).tag(category)
                }
            } label: {
                Label("Category", systemImage: category.systemImage)
            }
            if let suggestedCategory {
                suggestion(suggestedCategory)
                    .listRowBackground(Color.accentColor.opacity(0.1))
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        // Appears, changes, and goes as the title is typed, so it's noticed.
        .animation(.snappy, value: suggestedCategory)
    }

    /// A tinted card under the picker: the suggested category, and a button to use it.
    private func suggestion(_ suggested: PrayerCategory) -> some View {
        HStack(spacing: 12) {
            Image(systemName: suggested.systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Label("Suggested", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Text(suggested.title)
                    .font(.body.weight(.semibold))
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button("Use") {
                Haptics.selection()
                withAnimation(.snappy) { category = suggested }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Use \(suggested.title)")
            .accessibilityIdentifier("prayerTopicUseSuggestedCategoryButton")
        }
        .padding(.vertical, 4)
    }
}

/// The topic's own verses, shown on the prayer screen in turn.
struct PrayerTopicVersesSection: View {
    @Binding var verseReferences: [String]
    @State private var showsVersePicker = false

    var body: some View {
        Section {
            ForEach(verseReferences, id: \.self) { reference in
                VStack(alignment: .leading, spacing: 4) {
                    Text(reference)
                        .font(.subheadline.weight(.semibold))
                    if let passage = PrayerPassageText.passage(for: reference, in: BibleData.books) {
                        Text(passage.text)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(3)
                    }
                }
            }
            .onDelete { verseReferences.remove(atOffsets: $0) }

            Button("Find a Verse…", systemImage: "magnifyingglass") {
                showsVersePicker = true
            }
            .accessibilityIdentifier("prayerTopicFindVerseButton")
        } header: {
            Text("Verses")
        } footer: {
            Text(verseReferences.isEmpty
                 ? "Without verses of your own, the prayer screen shows a verse for the category."
                 : "The prayer screen shows one of these each time, in turn.")
        }
        .sheet(isPresented: $showsVersePicker) {
            NavigationStack {
                PrayerVersePickerView(references: $verseReferences)
            }
        }
    }
}

/// Keeps the topic's activity details available without competing with editing controls.
struct PrayerTopicHistoryCard: View {
    let prayedCount: Int
    let prayedThisMonthCount: Int
    let lastPrayedAt: Date?
    let createdAt: Date?
    @State private var isExpanded = false

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $isExpanded) {
                LabeledContent(
                    "Prayed For",
                    value: prayedCount == 1 ? "1 time" : "\(prayedCount) times"
                )
                LabeledContent(
                    "This Month",
                    value: prayedThisMonthCount == 1 ? "1 time" : "\(prayedThisMonthCount) times"
                )
                if let lastPrayedAt {
                    LabeledContent(
                        "Last Prayed",
                        value: lastPrayedAt.formatted(date: .abbreviated, time: .omitted)
                    )
                }
                if let createdAt {
                    LabeledContent(
                        "Added",
                        value: createdAt.formatted(date: .abbreviated, time: .omitted)
                    )
                }
            } label: {
                Label("History", systemImage: "clock.arrow.circlepath")
            }
        }
    }
}

/// Shows newly created reminder drafts before their topic is saved to the shared reminder store.
struct PrayerTopicDraftReminderAssignments: View {
    let reminders: [PrayerReminder]
    let listID: String?
    @Binding var selectedIDs: Set<UUID>
    let onEdit: (PrayerReminder) -> Void

    var body: some View {
        ForEach(reminders) { reminder in
            HStack {
                PrayerTopicReminderToggle(reminder: reminder, listID: listID, selectedIDs: $selectedIDs)

                Button("Edit", systemImage: "pencil") {
                    onEdit(reminder)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Selects the reminder schedules that should include this one prayer topic.
struct PrayerTopicReminderAssignments: View {
    @State private var store = PrayerReminderStore.shared
    let listID: String?
    @Binding var selectedIDs: Set<UUID>

    var body: some View {
        ForEach(store.reminders) { reminder in
            PrayerTopicReminderToggle(reminder: reminder, listID: listID, selectedIDs: $selectedIDs)
        }
    }
}

/// One reminder's switch for this topic. A reminder that already prays for the topic's
/// whole list shows on, and one that starts just a timer shows off; neither can change here,
/// so the switch never says something the reminder won't do.
private struct PrayerTopicReminderToggle: View {
    let reminder: PrayerReminder
    let listID: String?
    @Binding var selectedIDs: Set<UUID>

    private var fixedNote: String? {
        if reminder.kind == .prayer {
            return String(localized: "Starts just a timer")
        }
        guard reminder.includesEveryTopic(inList: listID) else { return nil }
        return reminder.prayerFocus?.mode == .all
            ? String(localized: "Already prays for all topics")
            : String(localized: "Already prays for this list")
    }

    var body: some View {
        Toggle(isOn: Binding(
            get: { fixedNote == nil ? selectedIDs.contains(reminder.id) : reminder.kind == .guided },
            set: { isSelected in
                if isSelected {
                    selectedIDs.insert(reminder.id)
                } else {
                    selectedIDs.remove(reminder.id)
                }
            }
        )) {
            PrayerTopicReminderRowLabel(reminder: reminder, note: fixedNote)
        }
        .disabled(fixedNote != nil)
    }
}

/// A reminder in the topic's list: a bell, its name, and when it goes off. One that's
/// turned off everywhere says so, since assigning a topic to it does nothing until it's on.
struct PrayerTopicReminderRowLabel: View {
    let reminder: PrayerReminder
    /// Why its switch can't change, in place of when it goes off.
    var note: String?

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.displayName)
                    .foregroundStyle(reminder.isEnabled ? .primary : .secondary)
                Text(note ?? (reminder.isEnabled
                     ? reminderTriggerSummary(reminder)
                     : String(localized: "Off · \(reminderTriggerSummary(reminder))")))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        } icon: {
            Image(systemName: reminder.isEnabled ? "bell.fill" : "bell.slash")
                .foregroundStyle(reminder.isEnabled ? Color.accentColor : .secondary)
        }
    }
}

/// Formats a compact, glanceable summary for reminder assignment rows.
private func reminderTriggerSummary(_ reminder: PrayerReminder) -> String {
    let date = Calendar.current.date(
        bySettingHour: reminder.hour,
        minute: reminder.minute,
        second: 0,
        of: .now
    ) ?? .now

    return "\(date.formatted(date: .omitted, time: .shortened)) · \(reminder.scheduleSummary)"
}

/// The week's days as toggles, starting on the locale's first weekday.
struct PrayerWeekdayPicker: View {
    @Binding var weekdays: Set<Int>
    var title: LocalizedStringKey? = "On these days"
    var noDaysHint: LocalizedStringKey? = "No days chosen: it comes up on its own."
    var daysHint: LocalizedStringKey? = "Every time you pray on these days, and on its own the rest of the week."
    private let calendar = Calendar.current

    /// `Calendar` weekday numbers in display order.
    private var orderedDays: [Int] { Self.orderedDays(in: calendar) }

    nonisolated private static func orderedDays(in calendar: Calendar) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    /// "Sundays", "Mon, Wed, Fri", or "Every day"; nil for no days.
    nonisolated static func summary(of weekdays: [Int], calendar: Calendar = .current) -> String? {
        let days = Set(weekdays)
        switch days.count {
        case 0:
            return nil
        case 7:
            return String(localized: "Every day")
        case 1:
            guard let day = days.first, (1...7).contains(day) else { return nil }
            return String(localized: "\(calendar.weekdaySymbols[day - 1])s")
        default:
            return orderedDays(in: calendar)
                .filter(days.contains)
                .map { calendar.shortWeekdaySymbols[$0 - 1] }
                .formatted(.list(type: .and, width: .narrow))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                ForEach(orderedDays, id: \.self) { day in
                    let isOn = weekdays.contains(day)
                    Button {
                        if isOn { weekdays.remove(day) } else { weekdays.insert(day) }
                        Haptics.selection()
                    } label: {
                        Text(calendar.veryShortWeekdaySymbols[day - 1])
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(isOn ? Color.accentColor : Color(.tertiarySystemFill), in: .circle)
                            .foregroundStyle(isOn ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(calendar.weekdaySymbols[day - 1])
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if let hint = weekdays.isEmpty ? noDaysHint : daysHint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
