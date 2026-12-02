import SwiftData
import SwiftUI

/// The wrap-up after a guided prayer: how many topics were prayed for, and a chance to count
/// a viewed topic as prayed for, mark answered prayers, and keep Pray Once topics on the list.
struct PrayerSessionSummaryView: View {
    @Environment(\.modelContext) private var modelContext

    /// The starter prayer has no saved topics to confirm or mark answered.
    let isStarter: Bool
    let topics: [PrayerTopic]
    let viewedIDs: Set<String>
    let prayedIDs: Set<String>
    let startedAt: Date
    /// Viewed topics checked here, counted as prayed for on Done.
    @Binding var confirmedIDs: Set<String>
    @Binding var answeredIDs: Set<String>
    /// Pray Once topics brought back to the list.
    @Binding var keptIDs: Set<String>
    let onDone: () -> Void

    var body: some View {
        let unmarked = isStarter ? [] : PrayerSessionWrapUp.unmarked(topics, viewed: viewedIDs, prayed: prayedIDs)
        let prayedOrConfirmed = prayedIDs.union(confirmedIDs)
        let prayed = topics.filter { prayedOrConfirmed.contains($0.identifier) }
        // Only topics already marked: a confirmed Pray Once topic is archived on Done.
        let archived = topics.filter { topic in
            prayedIDs.contains(topic.identifier)
                && (topic.isArchived || keptIDs.contains(topic.identifier))
                && !answeredIDs.contains(topic.identifier)
        }
        let minutes = Int(Date().timeIntervalSince(startedAt) / 60)

        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "hands.sparkles.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.white.opacity(0.85))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 8) {
                    Text(prayed.isEmpty
                         ? "Thank you for praying"
                         : (prayed.count == 1 ? "You prayed for 1 topic" : "You prayed for \(prayed.count) topics"))
                        .font(.largeTitle.bold())
                    if minutes > 0 {
                        Text(minutes == 1 ? "1 minute in prayer" : "\(minutes) minutes in prayer")
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                }

                if !unmarked.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Did you pray for these?")
                            .font(.headline)
                        Text(unmarked.contains(where: \.archivesWhenPrayed)
                             ? "Checked topics count as prayed for, so the next ones on your list come up next time. Topics set to archive after praying are archived when you check them."
                             : "Checked topics count as prayed for, so the next ones on your list come up next time.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(unmarked) { topic in
                            confirmPrayedRow(topic)
                            if topic.identifier != unmarked.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityIdentifier("prayerSessionConfirmList")
                }

                if !prayed.isEmpty && !isStarter {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Were any of these answered?")
                            .font(.headline)
                        Text("Answered prayers move to your Answered list.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(prayed) { topic in
                            answeredToggleRow(topic)
                            if topic.identifier != prayed.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                if !archived.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(archived.count == 1 ? "1 topic archived" : "\(archived.count) topics archived")
                            .font(.headline)
                        Text("You chose to pray for these once. Keep any you'd like to pray for again.")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    VStack(spacing: 0) {
                        ForEach(archived) { topic in
                            keepPrayingRow(topic)
                            if topic.identifier != archived.last?.identifier {
                                Divider().overlay(.white.opacity(0.15))
                            }
                        }
                    }
                    .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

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
            }
            .padding(28)
            .padding(.top, 40)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
    }

    /// A viewed topic that wasn't marked, checked to count it as prayed for on Done.
    private func confirmPrayedRow(_ topic: PrayerTopic) -> some View {
        let isOn = confirmedIDs.contains(topic.identifier)
        return Button {
            Haptics.selection()
            if isOn {
                confirmedIDs.remove(topic.identifier)
                // Not prayed for after all, so it can't be answered here either.
                answeredIDs.remove(topic.identifier)
            } else {
                confirmedIDs.insert(topic.identifier)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? .white : .white.opacity(0.5))
                Text(topic.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.title)
        .accessibilityValue(isOn ? "Prayed for" : "Not prayed for")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Brings an archived Pray Once topic back to the list, or archives it again.
    private func keepPrayingRow(_ topic: PrayerTopic) -> some View {
        let isKept = keptIDs.contains(topic.identifier)
        return HStack(spacing: 12) {
            Image(systemName: isKept ? "arrow.trianglehead.2.clockwise" : "archivebox")
                .font(.title3)
                .foregroundStyle(.white.opacity(0.5))
                .accessibilityHidden(true)
            Text(topic.title)
                .font(.body)
                .multilineTextAlignment(.leading)
            Spacer()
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
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func answeredToggleRow(_ topic: PrayerTopic) -> some View {
        let isOn = answeredIDs.contains(topic.identifier) || topic.isAnswered
        return Button {
            Haptics.selection()
            if answeredIDs.contains(topic.identifier) {
                answeredIDs.remove(topic.identifier)
            } else if !topic.isAnswered {
                answeredIDs.insert(topic.identifier)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? .green : .white.opacity(0.5))
                Text(topic.title)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(topic.title)
        .accessibilityValue(isOn ? "Answered" : "Not answered")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
