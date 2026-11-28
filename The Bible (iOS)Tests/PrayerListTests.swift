import Foundation
import SwiftData
import Testing
@testable import Bible

@MainActor
struct PrayerSessionBuilderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar = Calendar(identifier: .gregorian)

    private func makeContext() throws -> ModelContext {
        let schema = Schema([PrayerList.self, PrayerRequest.self])
        let configuration = ModelConfiguration(
            "PrayerListTests-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            // The test host has the iCloud entitlement; keep the account's data out.
            cloudKitDatabase: .none
        )
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    private func request(
        _ title: String,
        createdDaysAgo: Int = 10,
        prayedDaysAgo: Int? = nil,
        in context: ModelContext,
        list: PrayerList? = nil
    ) -> PrayerRequest {
        let request = PrayerRequest(title: title, list: list)
        request.createdAt = now.addingTimeInterval(TimeInterval(-createdDaysAgo * 86_400))
        request.lastPrayedAt = prayedDaysAgo.map { now.addingTimeInterval(TimeInterval(-$0 * 86_400)) }
        context.insert(request)
        return request
    }

    @Test func suggestionsPutNeverPrayedFirstThenLeastRecent() throws {
        let context = try makeContext()
        let recent = request("Recent", prayedDaysAgo: 1, in: context)
        let stale = request("Stale", prayedDaysAgo: 9, in: context)
        let never = request("Never", in: context)

        let titles = PrayerSessionBuilder.suggested(from: [recent, stale, never], now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Never", "Stale", "Recent"])
    }

    @Test func suggestionsAlwaysIncludePinnedAndUpcomingBeyondTheLimit() throws {
        let context = try makeContext()
        var requests = (0..<8).map { request("Request \($0)", prayedDaysAgo: $0 + 1, in: context) }
        let pinned = request("Pinned", prayedDaysAgo: 0, in: context)
        pinned.isPinned = true
        let surgery = request("Surgery", prayedDaysAgo: 0, in: context)
        surgery.eventDate = now.addingTimeInterval(2 * 86_400)
        let farOff = request("Far off", prayedDaysAgo: 0, in: context)
        farOff.eventDate = now.addingTimeInterval(30 * 86_400)
        requests += [pinned, surgery, farOff]

        let suggested = PrayerSessionBuilder.suggested(from: requests, now: now, calendar: calendar)

        #expect(suggested.prefix(2).map(\.title) == ["Pinned", "Surgery"])
        #expect(suggested.count == PrayerSessionBuilder.suggestedCount)
        #expect(!suggested.contains { $0.title == "Far off" })
    }

    @Test func answeredRequestsAreNeverSuggested() throws {
        let context = try makeContext()
        let answered = request("Answered", in: context)
        answered.markAnswered(at: now)
        let open = request("Open", in: context)

        let suggested = PrayerSessionBuilder.suggested(from: [answered, open], now: now, calendar: calendar)

        #expect(suggested.map(\.title) == ["Open"])
    }

    @Test func listSelectionIncludesPinnedFromOtherLists() throws {
        let context = try makeContext()
        let family = PrayerList(name: "Family")
        let church = PrayerList(name: "Church")
        context.insert(family)
        context.insert(church)
        let mom = request("Mom", in: context, list: family)
        let pastor = request("Pastor", in: context, list: church)
        let spouse = request("Spouse", in: context, list: church)
        spouse.isPinned = true

        var selection = PrayThroughSelection(mode: .lists)
        selection.listIDs = [family.identifier]
        let titles = PrayerSessionBuilder.requests(for: selection, from: [mom, pastor, spouse], now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Spouse", "Mom"])
    }

    @Test func selectionThatMatchesNothingFallsBackToSuggestions() throws {
        let context = try makeContext()
        let mom = request("Mom", in: context)

        var selection = PrayThroughSelection(mode: .requests)
        selection.requestIDs = ["deleted-request"]
        let titles = PrayerSessionBuilder.requests(for: selection, from: [mom], now: now, calendar: calendar).map(\.title)

        #expect(titles == ["Mom"])
    }

    @Test func selectionRoundTripsThroughCoding() throws {
        var selection = PrayThroughSelection(mode: .requests)
        selection.requestIDs = ["a", "b"]
        let data = try JSONEncoder().encode(selection)
        #expect(try JSONDecoder().decode(PrayThroughSelection.self, from: data) == selection)
    }
}

struct PrayerScriptureCatalogTests {
    private let catalog = PrayerScriptureCatalog.load(bundle: Bundle(for: BundleToken.self))

    @Test func everyCategoryHasVersesAndAPrompt() {
        for category in PrayerCategory.allCases {
            let entry = catalog.entry(for: category)
            #expect(entry != nil, "Missing \(category.rawValue)")
            #expect(!(entry?.verses.isEmpty ?? true), "No verses for \(category.rawValue)")
            #expect(!(entry?.prompt.isEmpty ?? true), "No prompt for \(category.rawValue)")
        }
        #expect(!catalog.welcome.isEmpty)
        #expect(!catalog.closing.isEmpty)
    }

    @Test func keywordsInferTheCategory() {
        #expect(catalog.inferredCategory(for: "Mom's surgery on Tuesday") == .health)
        #expect(catalog.inferredCategory(for: "Jake's job interview") == .provision)
        #expect(catalog.inferredCategory(for: "Safe travel for the Smiths") == .protection)
        #expect(catalog.inferredCategory(for: "Something unrelated") == nil)
    }

    @Test func generalRequestsUseTheirInferredCategory() {
        #expect(catalog.effectiveCategory(category: .general, title: "Grief over Dad", notes: "") == .comfort)
        #expect(catalog.effectiveCategory(category: .family, title: "Surgery", notes: "") == .family)
    }

    @Test func attachedVersesComeFirstAndRotate() {
        let attached = ["John 3:16", "Romans 8:28"]
        #expect(catalog.verseReference(attached: attached, category: .health, rotation: 0) == "John 3:16")
        #expect(catalog.verseReference(attached: attached, category: .health, rotation: 3) == "Romans 8:28")

        let first = catalog.verseReference(attached: [], category: .health, rotation: 0)
        let second = catalog.verseReference(attached: [], category: .health, rotation: 1)
        #expect(first != nil && first != second)
    }

    @MainActor
    @Test func everyCatalogReferenceResolvesInTheBible() async {
        let books = await BibleRepository.shared.loadAllBooks()
        let references = catalog.categories.flatMap(\.verses) + catalog.closing + catalog.welcome.map(\.reference)
        for reference in references {
            #expect(PrayerPassageText.passage(for: reference, in: books) != nil, "Unresolved: \(reference)")
        }
    }
}

/// Finds the app bundle, where the catalog lives, from the test bundle.
private final class BundleToken {}
