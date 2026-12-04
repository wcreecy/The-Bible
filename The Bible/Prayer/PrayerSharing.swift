import Foundation
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension UTType {
    /// Prayer requests sent from one person to another. Declared in Info.plist, so opening a
    /// `.prayers` file on a device with the app brings it here.
    nonisolated static let prayerRequests = UTType(exportedAs: "com.creecy.bible.prayer-requests", conformingTo: .json)
}

/// Prayer requests as sent to someone else: what to pray for, and nothing about how the sender
/// prays (their schedule, counts, or history).
nonisolated struct SharedPrayerRequests: Codable, Equatable, Sendable {
    static let currentFormatVersion = 1
    static let fileExtension = "prayers"

    var formatVersion = Self.currentFormatVersion
    /// The sender's list name, offered as the name of a new list.
    var listName: String
    var sharedAt: Date
    var requests: [Request]

    struct Request: Codable, Equatable, Sendable {
        var title: String
        var notes: String
        var categoryRawValue: String
        var verseReferences: [String]
        /// A day the request is about, such as a surgery.
        var eventDate: Date?
    }

    // MARK: Making

    /// The topics still being prayed for in a list, in the list's order.
    @MainActor
    init(list: PrayerList, sharedAt: Date = Date()) {
        self.listName = list.name
        self.sharedAt = sharedAt
        self.requests = list.activeTopics.map(Request.init(topic:))
    }

    @MainActor
    init(topic: PrayerTopic, sharedAt: Date = Date()) {
        self.listName = topic.list?.name ?? ""
        self.sharedAt = sharedAt
        self.requests = [Request(topic: topic)]
    }

    init(listName: String, sharedAt: Date, requests: [Request]) {
        self.listName = listName
        self.sharedAt = sharedAt
        self.requests = requests
    }

    /// "Family Prayer Requests", or "Prayer Request" for one with no list.
    var documentTitle: String {
        let noun = requests.count == 1 ? "Prayer Request" : "Prayer Requests"
        let name = listName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? noun : "\(name) \(noun)"
    }

    // MARK: Reading

    enum ReadError: LocalizedError, Equatable {
        case unreadable
        case newerVersion
        case empty

        var errorDescription: String? {
            switch self {
            case .unreadable: "This file isn’t a prayer request file from this app, or it’s damaged."
            case .newerVersion: "These prayer requests were sent from a newer version of the app. Update the app to add them."
            case .empty: "This file has no prayer requests in it."
            }
        }
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    static func decode(_ data: Data) throws -> SharedPrayerRequests {
        struct Version: Decodable { var formatVersion: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: data) else { throw ReadError.unreadable }
        guard version.formatVersion <= currentFormatVersion else { throw ReadError.newerVersion }
        guard let shared = try? JSONDecoder().decode(SharedPrayerRequests.self, from: data) else {
            throw ReadError.unreadable
        }
        let requests = shared.requests.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !requests.isEmpty else { throw ReadError.empty }
        return SharedPrayerRequests(listName: shared.listName, sharedAt: shared.sharedAt, requests: requests)
    }

    /// Reads a file opened from Messages, Mail, AirDrop, or Files.
    static func read(from url: URL) throws -> SharedPrayerRequests {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { throw ReadError.unreadable }
        return try decode(data)
    }

    // MARK: Readable document

    /// A rich text document for anyone without the app. Opens in Word, Pages, and Google Docs.
    @MainActor
    func richTextDocument() throws -> Data {
        let document = NSMutableAttributedString()
        let titleFont = UIFont.systemFont(ofSize: 22, weight: .bold)
        let headingFont = UIFont.systemFont(ofSize: 15, weight: .semibold)
        let bodyFont = UIFont.systemFont(ofSize: 13)
        let detailFont = UIFont.italicSystemFont(ofSize: 12)

        let spaced = NSMutableParagraphStyle()
        spaced.paragraphSpacing = 6

        func append(_ text: String, font: UIFont, color: UIColor = .black) {
            document.append(NSAttributedString(string: text + "\n", attributes: [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: spaced
            ]))
        }

        append(documentTitle, font: titleFont)
        append("Shared \(sharedAt.formatted(date: .long, time: .omitted))", font: detailFont, color: .darkGray)
        append("", font: bodyFont)

        for (index, request) in requests.enumerated() {
            append("\(index + 1). \(request.title)", font: headingFont)
            let notes = request.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            if !notes.isEmpty {
                append(notes, font: bodyFont)
            }
            if let eventDate = request.eventDate {
                append("Date: \(eventDate.formatted(date: .long, time: .omitted))", font: detailFont, color: .darkGray)
            }
            if !request.verseReferences.isEmpty {
                append("Scripture: \(request.verseReferences.formatted(.list(type: .and)))", font: detailFont, color: .darkGray)
            }
            append("", font: bodyFont)
        }

        append("Shared from The Bible app.", font: detailFont, color: .darkGray)
        return try document.data(
            from: NSRange(location: 0, length: document.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
    }

    /// Writes the two files to send: one the app opens, and one anyone can read. Each share gets
    /// its own folder, so files of the same name never overwrite one being sent.
    @MainActor
    func writeFilesForSharing() throws -> [URL] {
        let folder = URL.temporaryDirectory
            .appending(path: "SharedPrayers", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let name = Self.safeFilename(documentTitle)
        let appFile = folder.appending(path: "\(name).\(Self.fileExtension)")
        let readableFile = folder.appending(path: "\(name).rtf")
        try encoded().write(to: appFile)
        try richTextDocument().write(to: readableFile)
        return [appFile, readableFile]
    }

    private static func safeFilename(_ name: String) -> String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>")).joined(separator: " ")
        return cleaned.isEmpty ? "Prayer Requests" : cleaned
    }
}

extension SharedPrayerRequests.Request {
    @MainActor
    init(topic: PrayerTopic) {
        self.init(
            title: topic.title,
            notes: topic.notes,
            categoryRawValue: topic.categoryRawValue,
            verseReferences: topic.verseReferences,
            eventDate: topic.eventDate
        )
    }
}

// MARK: - Adding received requests

@MainActor
enum PrayerRequestImporter {
    /// Where received requests go.
    enum Destination: Hashable {
        /// A new list with this name.
        case newList(String)
        /// An existing list, by identifier.
        case existingList(String)
    }

    struct Result: Equatable {
        var added = 0
        /// Requests already in the list being added to, matched by title.
        var alreadyHere = 0
    }

    /// Adds each request as a topic at the end of the list. A request whose title is already
    /// in that list is skipped, so opening the same file twice doesn't add it twice. Received
    /// requests start with the person's own defaults: they come up on their own, with no
    /// schedule or history.
    static func add(
        _ requests: [SharedPrayerRequests.Request],
        to destination: Destination,
        in context: ModelContext
    ) throws -> Result {
        var result = Result()
        do {
            let list = try resolve(destination, in: context)
            var titles = Set((list.topics ?? []).filter(\.isActive).map { normalized($0.title) })
            var sortOrder = ((list.topics ?? []).map(\.sortOrder).max() ?? -1) + 1

            for request in requests {
                let title = request.title.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { continue }
                guard titles.insert(normalized(title)).inserted else {
                    result.alreadyHere += 1
                    continue
                }
                let category = PrayerCategory(rawValue: request.categoryRawValue) ?? .general
                let topic = PrayerTopic(title: title, notes: request.notes, category: category, list: list)
                topic.verseReferences = request.verseReferences
                topic.eventDate = request.eventDate
                topic.sortOrder = sortOrder
                sortOrder += 1
                context.insert(topic)
                result.added += 1
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return result
    }

    private static func resolve(_ destination: Destination, in context: ModelContext) throws -> PrayerList {
        switch destination {
        case .existingList(let identifier):
            let lists = try context.fetch(FetchDescriptor<PrayerList>(predicate: #Predicate { $0.identifier == identifier }))
            if let list = lists.first { return list }
            fallthrough
        case .newList:
            let name: String
            if case .newList(let requested) = destination,
               !requested.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = requested.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                name = "Shared Requests"
            }
            let order = (try context.fetch(FetchDescriptor<PrayerList>()).map(\.sortOrder).max() ?? -1) + 1
            let list = PrayerList(name: name, sortOrder: order)
            context.insert(list)
            return list
        }
    }

    private static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// MARK: - Sending

/// Sends prayer requests: a `.prayers` file the app opens, and an `.rtf` copy anyone can read.
/// Asks for Face ID first when the prayer list is locked.
struct PrayerShareSheetModifier: ViewModifier {
    @Binding var request: SharedPrayerRequests?
    @State private var files: SharedFiles?
    @State private var failed = false

    private struct SharedFiles: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, newValue in
                guard let newValue else { return }
                request = nil
                Task { await prepare(newValue) }
            }
            .sheet(item: $files) { files in
                ActivityShareSheet(items: files.urls)
                    .presentationDetents([.medium, .large])
            }
            .alert("Couldn’t Share", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The prayer requests couldn’t be prepared. Please try again.")
            }
    }

    private func prepare(_ shared: SharedPrayerRequests) async {
        // Sharing mustn't be a way around the lock.
        guard await PrayerPrivacyLock.shared.authenticateToShare() else { return }
        do {
            files = SharedFiles(urls: try shared.writeFilesForSharing())
        } catch {
            failed = true
        }
    }
}

extension View {
    /// Shares the requests set in `request`, then clears it.
    func prayerShareSheet(_ request: Binding<SharedPrayerRequests?>) -> some View {
        modifier(PrayerShareSheetModifier(request: request))
    }
}

// MARK: - Receiving

/// Shown when someone opens a `.prayers` file: what was sent, and where to add it.
struct PrayerImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\PrayerList.sortOrder), SortDescriptor(\PrayerList.createdAt)])
    private var lists: [PrayerList]

    let shared: SharedPrayerRequests

    @State private var included: Set<Int>
    @State private var destinationListID: String?
    @State private var newListName: String
    @State private var failed = false

    init(shared: SharedPrayerRequests) {
        self.shared = shared
        _included = State(initialValue: Set(shared.requests.indices))
        let name = shared.listName.trimmingCharacters(in: .whitespacesAndNewlines)
        _newListName = State(initialValue: name.isEmpty ? "Shared Requests" : name)
    }

    var body: some View {
        Form {
            Section {
                ForEach(shared.requests.indices, id: \.self) { index in
                    let request = shared.requests[index]
                    Toggle(isOn: Binding(
                        get: { included.contains(index) },
                        set: { isOn in
                            if isOn { included.insert(index) } else { included.remove(index) }
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(request.title)
                            if !request.notes.isEmpty {
                                Text(request.notes)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                            }
                            if !request.verseReferences.isEmpty {
                                Text(request.verseReferences.formatted(.list(type: .and)))
                                    .font(.caption)
                                    .foregroundStyle(.tint)
                            }
                        }
                    }
                }
            } header: {
                Text(shared.requests.count == 1 ? "1 Request" : "\(shared.requests.count) Requests")
            } footer: {
                Text("Sent \(shared.sharedAt.formatted(date: .long, time: .omitted)). Turn off any you don’t want to add.")
            }

            Section("Add To") {
                Picker("List", selection: $destinationListID) {
                    Text("New List").tag(String?.none)
                    ForEach(lists) { list in
                        Text(list.name).tag(Optional(list.identifier))
                    }
                }
                if destinationListID == nil {
                    TextField("List Name", text: $newListName)
                }
            }
        }
        .navigationTitle("Add Prayer Requests")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel", role: .cancel) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", role: .confirm, action: add)
                    .disabled(included.isEmpty)
            }
        }
        .alert("Couldn’t Add Requests", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nothing was added. Please try again.")
        }
    }

    private func add() {
        let requests = shared.requests.indices.filter(included.contains).map { shared.requests[$0] }
        let destination: PrayerRequestImporter.Destination = destinationListID.map { .existingList($0) }
            ?? .newList(newListName)
        do {
            _ = try PrayerRequestImporter.add(requests, to: destination, in: modelContext)
            Haptics.success()
            dismiss()
        } catch {
            failed = true
        }
    }
}
