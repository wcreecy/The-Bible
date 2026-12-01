import SwiftUI

/// Exclusions belong to this setup only and never change the topic's schedule.
struct PrayerSessionReview: View {
    let topics: [PrayerTopic]
    let selection: PrayThroughSelection
    @Binding var excludedIDs: Set<String>

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("This Time")
                .font(.headline)
            Text("Turn off any topic for this time only. Its schedule stays the same.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            ForEach(topics) { topic in
                Toggle(isOn: Binding(
                    get: { !excludedIDs.contains(topic.identifier) },
                    set: { included in
                        if included {
                            excludedIDs.remove(topic.identifier)
                        } else {
                            excludedIDs.insert(topic.identifier)
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(topic.title)
                        Text(reason(for: topic))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func reason(for topic: PrayerTopic) -> String {
        let isExtra: Bool
        switch selection.mode {
        case .topics:
            isExtra = !selection.topicIDs.contains(topic.identifier)
        case .lists:
            isExtra = !selection.listIDs.contains(topic.list?.identifier ?? "")
        default:
            isExtra = false
        }
        let reason: String
        if topic.isPinned {
            reason = String(localized: "Every time you pray")
        } else if topic.archivesWhenPrayed {
            reason = String(localized: "Next time, then archive after you mark it prayed")
        } else if topic.isForNextSession {
            reason = String(localized: "Next time you pray")
        } else if topic.isPrayerDay(.now) {
            reason = String(localized: "One of its days")
        } else if selection.mode == .suggested, let date = topic.eventDate,
                  let distance = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: date)).day,
                  (-1...PrayerSessionBuilder.upcomingDays).contains(distance) {
            reason = String(localized: "Nearby event date")
        } else if selection.mode == .suggested && topic.list?.suggestion == .everyDay {
            reason = String(localized: "Every topic in this list")
        } else {
            reason = selection.mode == .suggested ? String(localized: "Its turn") : String(localized: "Your selection")
        }
        return isExtra ? String(localized: "Automatically added · \(reason)") : reason
    }
}
