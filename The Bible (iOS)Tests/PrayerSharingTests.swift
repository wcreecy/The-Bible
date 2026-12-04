import Foundation
import SwiftData
import Testing
import UIKit
@testable import Bible

@MainActor
struct PrayerSharingTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Held for the test's lifetime: a context doesn't keep its container alive.
    private let container: ModelContainer

    init() throws {
        let schema = Schema([PrayerList.self, PrayerTopic.self])
        let configuration = ModelConfiguration(
            "PrayerSharingTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            // The test host has the iCloud entitlement; keep the account's data out.
            cloudKitDatabase: .none
        )
        container = try ModelContainer(for: schema, configurations: [configuration])
    }

    private var context: ModelContext { container.mainContext }

    private func makeFamilyList() throws -> PrayerList {
        let list = PrayerList(name: "Family")
        context.insert(list)
        let health = PrayerTopic(title: "Mom's surgery", notes: "Thursday morning", category: .health, list: list)
        health.verseReferences = ["Isaiah 41:10"]
        health.eventDate = now
        health.prayedCount = 12
        health.isPinned = true
        health.sortOrder = 0
        context.insert(health)
        let job = PrayerTopic(title: "Dad's new job", list: list)
        job.sortOrder = 1
        context.insert(job)
        let answered = PrayerTopic(title: "Safe travels", list: list)
        answered.markAnswered()
        context.insert(answered)
        try context.save()
        return list
    }

    @Test func aSharedListCarriesWhatToPrayForAndNothingAboutHowTheSenderPrays() throws {
        let list = try makeFamilyList()
        let shared = SharedPrayerRequests(list: list, sharedAt: now)

        #expect(shared.listName == "Family")
        // Answered prayers stay behind; the list's order is kept.
        #expect(shared.requests.map(\.title) == ["Mom's surgery", "Dad's new job"])
        let surgery = shared.requests[0]
        #expect(surgery.notes == "Thursday morning")
        #expect(surgery.verseReferences == ["Isaiah 41:10"])
        #expect(surgery.eventDate == now)
        #expect(surgery.categoryRawValue == PrayerCategory.health.rawValue)

        // The file holds no counts, schedule, or history.
        let json = String(decoding: try shared.encoded(), as: UTF8.self)
        #expect(!json.contains("prayedCount"))
        #expect(!json.contains("isPinned"))
    }

    @Test func receivedRequestsGoIntoANewListWithTheSendersName() throws {
        let shared = SharedPrayerRequests(list: try makeFamilyList(), sharedAt: now)
        let received = try SharedPrayerRequests.decode(shared.encoded())

        let result = try PrayerRequestImporter.add(received.requests, to: .newList(received.listName), in: context)
        #expect(result == .init(added: 2, alreadyHere: 0))

        let lists = try context.fetch(FetchDescriptor<PrayerList>())
        #expect(lists.count == 2)
        let newList = try #require(lists.first { $0.identifier != lists.first { ($0.topics ?? []).count == 3 }?.identifier })
        #expect(newList.name == "Family")
        let surgery = try #require(newList.activeTopics.first)
        #expect(surgery.title == "Mom's surgery")
        #expect(surgery.verseReferences == ["Isaiah 41:10"])
        // The receiver's own defaults, not the sender's habits.
        #expect(surgery.prayedCount == 0)
        #expect(!surgery.isPinned)
    }

    @Test func openingTheSameFileTwiceDoesNotAddTheRequestsTwice() throws {
        let list = try makeFamilyList()
        let shared = SharedPrayerRequests(list: list, sharedAt: now)

        // Into the list that already holds them, in any capitalization.
        var requests = shared.requests
        requests[1].title = "DAD'S NEW JOB"
        let result = try PrayerRequestImporter.add(requests, to: .existingList(list.identifier), in: context)
        #expect(result == .init(added: 0, alreadyHere: 2))
        #expect(list.activeTopics.count == 2)
    }

    @Test func addedRequestsGoAfterTheListsOwnTopics() throws {
        let list = try makeFamilyList()
        let request = SharedPrayerRequests.Request(title: "Church retreat", notes: "", categoryRawValue: "", verseReferences: [], eventDate: nil)

        _ = try PrayerRequestImporter.add([request], to: .existingList(list.identifier), in: context)
        #expect(list.activeTopics.last?.title == "Church retreat")
        #expect(list.activeTopics.last?.category == .general)
    }

    @Test func badEmptyOrNewerFilesAreRefused() throws {
        #expect(throws: SharedPrayerRequests.ReadError.unreadable) { try SharedPrayerRequests.decode(Data("hello".utf8)) }

        let empty = SharedPrayerRequests(listName: "x", sharedAt: now, requests: [
            .init(title: "  ", notes: "", categoryRawValue: "", verseReferences: [], eventDate: nil)
        ])
        #expect(throws: SharedPrayerRequests.ReadError.empty) { try SharedPrayerRequests.decode(empty.encoded()) }

        var newer = SharedPrayerRequests(listName: "x", sharedAt: now, requests: [])
        newer.formatVersion = SharedPrayerRequests.currentFormatVersion + 1
        #expect(throws: SharedPrayerRequests.ReadError.newerVersion) { try SharedPrayerRequests.decode(newer.encoded()) }
    }

    @Test func sharingWritesAFileTheAppOpensAndADocumentAnyoneCanRead() throws {
        let shared = SharedPrayerRequests(list: try makeFamilyList(), sharedAt: now)
        let urls = try shared.writeFilesForSharing()

        #expect(urls.map(\.lastPathComponent) == ["Family Prayer Requests.prayers", "Family Prayer Requests.rtf"])
        #expect(try SharedPrayerRequests.read(from: urls[0]) == shared)

        let document = try NSAttributedString(
            data: Data(contentsOf: urls[1]),
            options: [.documentType: NSAttributedString.DocumentType.rtf],
            documentAttributes: nil
        ).string
        #expect(document.contains("Family Prayer Requests"))
        #expect(document.contains("1. Mom's surgery"))
        #expect(document.contains("Thursday morning"))
        #expect(document.contains("Isaiah 41:10"))
        #expect(document.contains("2. Dad's new job"))
    }

    @Test func aSingleTopicIsSharedAsOneRequest() throws {
        let list = try makeFamilyList()
        let topic = try #require(list.activeTopics.first)
        let shared = SharedPrayerRequests(topic: topic, sharedAt: now)
        #expect(shared.requests.count == 1)
        #expect(shared.documentTitle == "Family Prayer Request")
    }
}
