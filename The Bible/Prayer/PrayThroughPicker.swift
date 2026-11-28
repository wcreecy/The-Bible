import SwiftData
import SwiftUI

/// Chooses what a prayer session prays through: today's suggestions, whole lists, hand-picked
/// topics, or just the timer.
struct PrayThroughPicker: View {
    @Binding var selection: PrayThroughSelection
    /// Offers "Just timer"; off where the prayer screen is the point, such as the Prayer List.
    var allowsTimerOnly = true
    var showsEstimatedTime = true

    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var topics: [PrayerTopic]

    @State private var showsTopicPicker = false
    @State private var showsListPicker = false
    @State private var showsNewTopic = false

    private var activeTopics: [PrayerTopic] { topics.filter(\.isActive) }

    /// The topics the current choice would pray through.
    private var chosenCount: Int {
        selection.mode == .timerOnly ? 0 : PrayerSessionBuilder.topics(for: selection, from: topics).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pray Through")
                .font(.headline)

            if activeTopics.isEmpty {
                emptyContent
            } else {
                option(.suggested, title: "Suggested for Today", systemImage: "sparkles")

                option(.lists, title: "Choose Lists", systemImage: "list.bullet", detail: chosenListsDetail)

                option(.topics, title: "Choose Topics", systemImage: "checklist", detail: chosenTopicsDetail)

                if allowsTimerOnly {
                    option(.timerOnly, title: "Just Timer", systemImage: "timer")
                }

                if selection.mode != .timerOnly {
                    if fallsBack {
                        Label(fallbackMessage, systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                            .padding(.top, 2)
                            .accessibilityIdentifier("prayThrough.fallbackNotice")
                    }
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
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
                ? "No lists chosen, so today's suggestions are used instead."
                : "No topics chosen, so today's suggestions are used instead."
        }
        return "Nothing chosen is left to pray for today, so today's suggestions are used instead."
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

    /// "5 topics · about 8 min". A guide only; the pace is the person's own.
    private var summary: String {
        let count = chosenCount
        let minutes = max(1, Int((Double(count) * 1.5).rounded()))
        let topics = count == 1 ? "1 topic" : "\(count) topics"
        return showsEstimatedTime ? "\(topics) · about \(minutes) min" : topics
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add people and needs to your prayer list to pray through them one at a time, each with a verse.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Add a Topic", systemImage: "plus") {
                showsNewTopic = true
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func option(_ mode: PrayThroughMode, title: String, systemImage: String, detail: String? = nil) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { selection.mode = mode }
            chooseDefaultListIfNeeded()
            if mode == .lists {
                showsListPicker = true
            } else if mode == .topics {
                showsTopicPicker = true
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selection.mode == mode ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selection.mode == mode ? Color.accentColor : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Label(title, systemImage: systemImage)
                        .foregroundStyle(.primary)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                if detail != nil {
                    Text("Change")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.mode == mode ? .isSelected : [])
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
                    HStack {
                        Text(list.name)
                        Spacer()
                        Text("\(list.activeTopics.count)")
                            .foregroundStyle(.secondary)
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
