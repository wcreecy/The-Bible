import SwiftData
import SwiftUI

/// Chooses what a prayer session prays through: today's suggestions, whole lists, hand-picked
/// requests, or just the timer.
struct PrayThroughPicker: View {
    @Binding var selection: PrayThroughSelection
    /// Offers "Just timer"; off where the prayer screen is the point, such as the Prayer List.
    var allowsTimerOnly = true

    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var requests: [PrayerRequest]

    @State private var showsRequestPicker = false
    @State private var showsNewRequest = false

    private var activeRequests: [PrayerRequest] { requests.filter { !$0.isAnswered } }

    /// The requests the current choice would pray through.
    private var chosenCount: Int {
        selection.mode == .timerOnly ? 0 : PrayerSessionBuilder.requests(for: selection, from: requests).count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pray Through")
                .font(.headline)

            if activeRequests.isEmpty {
                emptyContent
            } else {
                option(.suggested, title: "Suggested for Today", systemImage: "sparkles")

                option(.lists, title: "Choose Lists", systemImage: "list.bullet")
                if selection.mode == .lists {
                    listChips
                }

                option(.requests, title: "Choose Requests", systemImage: "checklist")
                if selection.mode == .requests {
                    Button(selection.requestIDs.isEmpty ? "Choose…" : "\(selectedRequestCount) chosen · Change…") {
                        showsRequestPicker = true
                    }
                    .font(.subheadline)
                    .padding(.leading, 36)
                }

                if allowsTimerOnly {
                    option(.timerOnly, title: "Just Timer", systemImage: "timer")
                }

                if selection.mode != .timerOnly {
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showsRequestPicker) {
            NavigationStack {
                PrayerRequestPickerView(selectedIDs: $selection.requestIDs)
            }
        }
        .sheet(isPresented: $showsNewRequest) {
            NavigationStack {
                PrayerRequestEditorView()
            }
        }
        .onAppear(perform: chooseDefaultListIfNeeded)
    }

    private var selectedRequestCount: Int {
        let ids = Set(selection.requestIDs)
        return activeRequests.filter { ids.contains($0.identifier) }.count
    }

    /// "5 requests · about 8 min". A guide only; the pace is the person's own.
    private var summary: String {
        let count = chosenCount
        let minutes = max(1, Int((Double(count) * 1.5).rounded()))
        let requests = count == 1 ? "1 request" : "\(count) requests"
        return "\(requests) · about \(minutes) min"
    }

    private var emptyContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add people and needs to your prayer list to pray through them one at a time, each with a verse.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("Add a Request", systemImage: "plus") {
                showsNewRequest = true
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func option(_ mode: PrayThroughMode, title: String, systemImage: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { selection.mode = mode }
            chooseDefaultListIfNeeded()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selection.mode == mode ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selection.mode == mode ? Color.accentColor : .secondary)
                    .frame(width: 24)
                Label(title, systemImage: systemImage)
                    .foregroundStyle(.primary)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selection.mode == mode ? .isSelected : [])
        .accessibilityIdentifier("prayThrough.\(mode.rawValue)")
    }

    private var listChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(lists) { list in
                    let isOn = selection.listIDs.contains(list.identifier)
                    Button {
                        Haptics.selection()
                        if isOn {
                            selection.listIDs.removeAll { $0 == list.identifier }
                        } else {
                            selection.listIDs.append(list.identifier)
                        }
                    } label: {
                        Label("\(list.name) (\(list.activeRequests.count))", systemImage: isOn ? "checkmark" : "plus")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(isOn ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.leading, 36)
        }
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

/// A checklist of every active request, by list.
struct PrayerRequestPickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selectedIDs: [String]

    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]
    @Query private var requests: [PrayerRequest]

    private var unlisted: [PrayerRequest] {
        requests.filter { $0.list == nil && !$0.isAnswered }.sorted(by: PrayerRequest.listOrder)
    }

    var body: some View {
        List {
            ForEach(lists) { list in
                let active = list.activeRequests
                if !active.isEmpty {
                    Section(list.name) {
                        ForEach(active) { row($0) }
                    }
                }
            }
            if !unlisted.isEmpty {
                Section("Other Requests") {
                    ForEach(unlisted) { row($0) }
                }
            }
        }
        .navigationTitle("Choose Requests")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", role: .confirm) { dismiss() }
            }
            ToolbarItem(placement: .cancellationAction) {
                Button(selectedIDs.isEmpty ? "Select All" : "Clear") {
                    if selectedIDs.isEmpty {
                        selectedIDs = requests.filter { !$0.isAnswered }.map(\.identifier)
                    } else {
                        selectedIDs = []
                    }
                }
            }
        }
    }

    private func row(_ request: PrayerRequest) -> some View {
        let isOn = selectedIDs.contains(request.identifier)
        return Button {
            Haptics.selection()
            if isOn {
                selectedIDs.removeAll { $0 == request.identifier }
            } else {
                selectedIDs.append(request.identifier)
            }
        } label: {
            HStack {
                PrayerRequestRow(request: request)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                    .imageScale(.large)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
