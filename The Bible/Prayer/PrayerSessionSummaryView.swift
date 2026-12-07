import SwiftData
import SwiftUI

/// The page after Amen: the time prayed, the topics prayed for, a place to write something
/// down, and what comes up next.
/// Every topic reached already counts, so there's nothing to confirm. The only choice is for
/// Pray Once topics this prayer archived, which can be kept on the list.
struct PrayerSessionSummaryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<PrayerTopic> { $0.answeredAt == nil && $0.archivedAt == nil })
    private var activeTopics: [PrayerTopic]
    /// Prayer notes, newest first; the ones written since this prayer began are its reflections.
    @Query(
        filter: #Predicate<UserNote> { $0.categoryRawValue == "prayer" },
        sort: \UserNote.createdAt,
        order: .reverse
    )
    private var prayerNotes: [UserNote]
    /// The saved "Pray through" choice, so Up Next matches Home's Next Guided Prayer row.
    @AppStorage(AppStorageKey.prayThroughSelection) private var prayThroughData: Data?

    /// The starter prayer's topics aren't saved, so it has no list to preview.
    let isStarter: Bool
    /// Topics counted as prayed for in this prayer, in the order prayed.
    let prayedTopics: [PrayerTopic]
    /// This prayer's time and today's, on this device. Prayer minutes aren't synced.
    let secondsPrayed: Int
    let secondsToday: Int
    let startedAt: Date
    /// Pray Once topics brought back to the list.
    @Binding var keptIDs: Set<String>
    /// Opens a new prayer note, or one written during this prayer.
    let onWrite: () -> Void
    let onOpenReflection: (UserNote) -> Void
    let onDone: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header

                if !prayedTopics.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(prayedTopics) { topic in
                            prayedRow(topic)
                            if topic.identifier != prayedTopics.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("prayerSessionPrayedList")
                }

                reflection

                upNext
            }
            .padding(28)
            .padding(.top, 40)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        // Pinned, so Done never scrolls away under a long list.
        .safeAreaInset(edge: .bottom) {
            Button {
                onDone()
            } label: {
                Text("Done")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .accessibilityIdentifier("prayerSessionDoneButton")
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .frame(maxWidth: 640)
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "hands.sparkles.fill")
                .font(.system(size: 44))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text("Amen")
                .font(.largeTitle.bold())
            Text(timeAndTopics)
                .font(.title3)
                .foregroundStyle(.white.opacity(0.7))
                .accessibilityIdentifier("prayerSessionSummaryLine")
            // Earlier prayer today too, so the day's total says something this prayer's doesn't.
            if secondsToday - secondsPrayed >= 60 {
                Text("\(Self.durationText(secondsToday)) in prayer today")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    /// "12 minutes in prayer · 5 topics".
    private var timeAndTopics: String {
        let time = secondsPrayed < 60
            ? String(localized: "Less than a minute in prayer")
            : String(localized: "\(Self.durationText(secondsPrayed)) in prayer")
        guard !prayedTopics.isEmpty else { return time }
        let topics = prayedTopics.count == 1
            ? String(localized: "1 topic")
            : String(localized: "\(prayedTopics.count) topics")
        return "\(time) · \(topics)"
    }

    /// "12 minutes", or "1 hour, 5 minutes".
    static func durationText(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }

    // MARK: Topics prayed for

    private func prayedRow(_ topic: PrayerTopic) -> some View {
        // Archived by this prayer because it was set to Pray Once (one archived from the menu
        // left the session, and an answered one isn't archived).
        let isPrayOnce = topic.isArchived || keptIDs.contains(topic.identifier)
        let isKept = keptIDs.contains(topic.identifier)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                if isPrayOnce {
                    Text(isKept ? "Pray once · Staying on your list" : "Pray once · Archived")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            Spacer(minLength: 8)
            if topic.isAnswered {
                Label("Answered", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.green)
            } else if isPrayOnce {
                keepPrayingButton(topic, isKept: isKept)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    /// Brings an archived Pray Once topic back to the list, or archives it again.
    private func keepPrayingButton(_ topic: PrayerTopic, isKept: Bool) -> some View {
        Button(isKept ? "Kept" : "Keep Praying") {
            Haptics.selection()
            if isKept {
                topic.archive()
                keptIDs.remove(topic.identifier)
            } else {
                topic.unarchive()
                keptIDs.insert(topic.identifier)
            }
            modelContext.saveLoggingErrors()
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(.white)
        .accessibilityValue(isKept ? "Back on your list" : "Archived")
    }

    // MARK: Writing it down

    /// "New Prayer Note", or once something is written during this prayer, a way back to it.
    @ViewBuilder
    private var reflection: some View {
        let written = prayerNotes.filter { ($0.createdAt ?? .distantPast) >= startedAt }
        if let latest = written.first {
            HStack(spacing: 12) {
                Label(
                    written.count == 1 ? "Reflection saved" : "\(written.count) reflections saved",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Open") { onOpenReflection(latest) }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(.white)
                Button("Write Another", systemImage: "plus") { onWrite() }
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(.white)
            }
            .accessibilityIdentifier("prayerSessionReflectionSaved")
        } else {
            Button(action: onWrite) {
                Label("New Prayer Note", systemImage: "square.and.pencil")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.bordered)
            .tint(.white)
            .accessibilityHint("Saves a prayer note: anything you sensed, heard, or want to remember")
            .accessibilityIdentifier("prayerSessionWriteButton")
        }
    }

    // MARK: Up next

    /// One quiet line for the next prayer, when it's chosen for you (Suggested), and the next
    /// reminder. Lists or topics you chose come up the same way every time, so they aren't
    /// repeated here.
    @ViewBuilder
    private var upNext: some View {
        let titles = upNextTitles
        let reminder = nextReminder
        if !titles.isEmpty || reminder != nil {
            VStack(alignment: .leading, spacing: 4) {
                if !titles.isEmpty {
                    Text("Up Next When You Pray")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.8))
                    Text(Self.titlesText(titles))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }
                if let reminder {
                    Label(Self.reminderText(reminder), systemImage: "bell")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, titles.isEmpty ? 0 : 6)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("prayerSessionUpNext")
        }
    }

    private var upNextTitles: [String] {
        guard !isStarter else { return [] }
        let saved = prayThroughData.flatMap { try? JSONDecoder().decode(PrayThroughSelection.self, from: $0) }
        let selection = PrayerSessionLauncher.guidedSelection(from: saved ?? PrayThroughSelection())
        guard selection.mode == .suggested else { return [] }
        return PrayerSessionBuilder.topics(for: selection, from: activeTopics).map(\.title)
    }

    private var nextReminder: Date? {
        PrayerTopicSchedule.upcomingDates(for: PrayerReminderStore.shared.reminders).first
    }

    /// "Mom's surgery, Pastor Mike, and 3 more".
    static func titlesText(_ titles: [String]) -> String {
        guard titles.count > 3 else { return titles.formatted(.list(type: .and)) }
        let shown = titles.prefix(3).joined(separator: ", ")
        return String(localized: "\(shown), and \(titles.count - 3) more")
    }

    /// "Next reminder tomorrow at 7:00 AM".
    static func reminderText(_ date: Date, calendar: Calendar = .current) -> String {
        let time = date.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(date) {
            return String(localized: "Next reminder today at \(time)")
        }
        if calendar.isDateInTomorrow(date) {
            return String(localized: "Next reminder tomorrow at \(time)")
        }
        let weekday = date.formatted(.dateTime.weekday(.wide))
        return String(localized: "Next reminder \(weekday) at \(time)")
    }
}
