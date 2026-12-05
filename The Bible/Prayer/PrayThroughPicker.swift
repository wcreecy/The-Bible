import SwiftData
import SwiftUI

/// Chooses what a prayer session prays through: session suggestions, whole lists, hand-picked
/// topics, or just the timer.
struct PrayThroughPicker: View {
    @Binding var selection: PrayThroughSelection
    /// Offers "Just timer"; off where the prayer screen is the point, such as the Prayer List.
    var allowsTimerOnly = true

    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    @State private var showsTopicPicker = false
    @State private var showsListPicker = false
    @State private var showsNewTopic = false

    private var activeTopics: [PrayerTopic] { topics.filter(\.isActive) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What to Pray For")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .padding(.leading, 4)

            if activeTopics.isEmpty {
                emptyContent
                // Where a timer is offered, such as a reminder, the choice is still needed.
                if allowsTimerOnly {
                    option(.suggested, title: "Up Next", systemImage: "sparkles",
                           description: "Topics you add take turns here. Until then, you can pray without a list")
                    option(.timerOnly, title: "Just Timer", systemImage: "timer",
                           description: "Pray on your own, without the prayer screen")
                }
            } else {
                option(.suggested, title: "Up Next", systemImage: "sparkles",
                       description: "A few topics, picked so every one gets its turn")

                option(.all, title: "All Topics", systemImage: "square.stack",
                       description: activeTopics.count == 1 ? "Your 1 topic" : "All \(activeTopics.count) topics on your list")

                option(.lists, title: "Choose Lists", systemImage: "list.bullet",
                       description: chosenListsDetail ?? "Pick one or more lists", opensPicker: true)

                option(.topics, title: "Choose Topics", systemImage: "checklist",
                       description: chosenTopicsDetail ?? "Pick topics, then review automatic additions", opensPicker: true)

                if allowsTimerOnly {
                    option(.timerOnly, title: "Just Timer", systemImage: "timer",
                           description: "Pray on your own, without the prayer screen")
                }

                if selection.mode != .timerOnly && fallsBack {
                    Label(fallbackMessage, systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 4)
                        .padding(.top, 2)
                        .accessibilityIdentifier("prayThrough.fallbackNotice")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showsTopicPicker) {
            NavigationStack {
                PrayerTopicPickerView(selectedIDs: $selection.topicIDs)
            }
        }
        .sheet(isPresented: $showsListPicker) {
            NavigationStack {
                PrayerListPickerView(selectedIDs: $selection.listIDs)
            }
        }
        .sheet(isPresented: $showsNewTopic) {
            NavigationStack {
                PrayerTopicEditorView()
            }
        }
        .onAppear(perform: chooseDefaultListIfNeeded)
    }

    /// Whether the list or topic choice has nothing left today, so the suggestions are used.
    private var fallsBack: Bool {
        PrayerSessionBuilder.fallsBackToSuggestions(for: selection, from: topics)
    }

    private var fallbackMessage: String {
        let nothingChosen = selection.mode == .lists ? selection.listIDs.isEmpty : selection.topicIDs.isEmpty
        if nothingChosen {
            return selection.mode == .lists
                ? "No lists chosen, so Up Next is used instead."
                : "No topics chosen, so Up Next is used instead."
        }
        return "Nothing chosen is left to pray for today, so Up Next is used instead."
    }

    /// The chosen lists' names, under "Choose Lists" while it's selected.
    private var chosenListsDetail: String? {
        guard selection.mode == .lists else { return nil }
        let names = lists.filter { selection.listIDs.contains($0.identifier) }.map(\.name)
        return names.isEmpty ? nil : names.formatted(.list(type: .and))
    }

    /// The chosen topics' titles, under "Choose Topics" while it's selected.
    private var chosenTopicsDetail: String? {
        guard selection.mode == .topics else { return nil }
        let titles = activeTopics
            .filter { selection.topicIDs.contains($0.identifier) }
            .sorted(by: PrayerTopic.listOrder)
            .map(\.title)
        return titles.isEmpty ? nil : titles.formatted(.list(type: .and))
    }

    /// "5 topics · about 8 min", for the caller to show by its Start button. A guide only;
    /// the pace is the person's own.
    static func summary(topicCount count: Int, showsEstimatedTime: Bool) -> String {
        let minutes = max(1, Int((Double(count) * 1.5).rounded()))
        let topics = count == 1 ? "1 topic" : "\(count) topics"
        return showsEstimatedTime ? "\(topics) · about \(minutes) min" : topics
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add people and needs to your prayer list, then pray for them one at a time, each with a verse.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Add a Topic", systemImage: "plus") {
                showsNewTopic = true
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func option(
        _ mode: PrayThroughMode,
        title: String,
        systemImage: String,
        description: String,
        opensPicker: Bool = false
    ) -> some View {
        let isSelected = selection.mode == mode
        return Button {
            Haptics.selection()
            withAnimation(.snappy) { selection.mode = mode }
            chooseDefaultListIfNeeded()
            if mode == .lists {
                showsListPicker = true
            } else if mode == .topics {
                showsTopicPicker = true
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                    .frame(width: 40, height: 40)
                    .background(
                        isSelected ? Color.accentColor : Color.accentColor.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                if isSelected && opensPicker {
                    Text("Change")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                } else if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                } else if opensPicker {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                isSelected ? Color.accentColor.opacity(0.08) : Color(.secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityHint(opensPicker ? "Opens a list to choose from" : "")
        .accessibilityIdentifier("prayThrough.\(mode.rawValue)")
    }

    /// Choosing "Lists" with none chosen starts with the first list.
    private func chooseDefaultListIfNeeded() {
        let known = Set(lists.map(\.identifier))
        selection.listIDs.removeAll { !known.contains($0) }
        if selection.mode == .lists, selection.listIDs.isEmpty, let first = lists.first {
            selection.listIDs = [first.identifier]
        }
    }
}

/// A vertical checklist of prayer lists.
private struct PrayerListPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedIDs: [String]
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]

    var body: some View {
        List {
            ForEach(lists) { list in
                let isOn = selectedIDs.contains(list.identifier)
                Button {
                    Haptics.selection()
                    if isOn {
                        selectedIDs.removeAll { $0 == list.identifier }
                    } else {
                        selectedIDs.append(list.identifier)
                    }
                } label: {
                    // The count follows the name, as in the Prayer List's section headers.
                    let count = list.activeTopics.count
                    HStack {
                        Text("\(list.name) (\(count))")
                            .accessibilityLabel("\(list.name), \(count == 1 ? "1 topic" : "\(count) topics")")
                        Spacer()
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isOn ? Color.accentColor : .secondary)
                            .imageScale(.large)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .navigationTitle("Choose Lists")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(selectedIDs.isEmpty ? "Select All" : "Clear") {
                    selectedIDs = selectedIDs.isEmpty ? lists.map(\.identifier) : []
                }
            }
        }
    }
}

/// A checklist of every active topic, by list.
struct PrayerTopicPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedIDs: [String]

    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    private var unlisted: [PrayerTopic] {
        topics.filter { $0.list == nil && $0.isActive }.sorted(by: PrayerTopic.listOrder)
    }

    var body: some View {
        List {
            ForEach(lists) { list in
                let active = list.activeTopics
                if !active.isEmpty {
                    Section(list.name) {
                        ForEach(active) { row($0) }
                    }
                }
            }
            if !unlisted.isEmpty {
                Section("Other Topics") {
                    ForEach(unlisted) { row($0) }
                }
            }
        }
        .navigationTitle("Choose Topics")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(selectedIDs.isEmpty ? "Select All" : "Clear") {
                    if selectedIDs.isEmpty {
                        selectedIDs = topics.filter(\.isActive).map(\.identifier)
                    } else {
                        selectedIDs = []
                    }
                }
            }
        }
    }

    private func row(_ topic: PrayerTopic) -> some View {
        let isOn = selectedIDs.contains(topic.identifier)
        return Button {
            Haptics.selection()
            if isOn {
                selectedIDs.removeAll { $0 == topic.identifier }
            } else {
                selectedIDs.append(topic.identifier)
            }
        } label: {
            HStack {
                PrayerTopicRow(topic: topic)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                    .imageScale(.large)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
