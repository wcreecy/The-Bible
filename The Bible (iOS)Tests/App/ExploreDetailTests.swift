import Foundation
import Testing
@testable import Bible

/// Explore's Feature in Detail describes features in hand-written text. Its examples to try, and
/// the empty search screen's suggestions, are run here, so a change to search or study content
/// can't leave one quietly finding nothing.
@MainActor
struct ExploreDetailTests {
    private static var exploreExamples: [ExploreExample] {
        ExploreSection.allCases
            .flatMap(\.items)
            .flatMap(\.details)
            .flatMap(\.rows)
            .flatMap(\.examples)
    }

    /// Explore's examples and every search the empty search screen suggests.
    private static var allExamples: [ExploreExample] {
        let suggestions = BibleSearchKind.allCases.flatMap(ExploreExample.searches)
        return Array(Set(exploreExamples + suggestions))
    }

    @Test
    func searchHasExamplesOfEveryKind() {
        let search = ExploreSection.item(for: .feature(.search))
        let kinds = Set(search?.details.flatMap(\.rows).flatMap(\.examples).compactMap { example -> BibleSearchKind? in
            if case .search(let kind) = example.action { kind } else { nil }
        } ?? [])
        #expect(kinds == Set(BibleSearchKind.allCases))
    }

    @Test
    func theDeepestFeaturesHaveDetails() {
        let topics: [ExploreTopic] = [
            .feature(.search), .feature(.study), .feature(.notes), .feature(.savedVerses),
            .feature(.prayerList), .feature(.games), .backup, .verseActions, .flashcards
        ]
        for topic in topics {
            #expect(ExploreSection.item(for: topic)?.details.isEmpty == false, "\(topic.storageID) has no Feature in Detail")
        }
    }

    @Test
    func everyExampleShowsWhatItsRowPromises() async {
        let books = await BibleRepository.shared.loadBooksWithoutCaching(for: .kjv)
        #expect(!Self.exploreExamples.isEmpty)

        for example in Self.allExamples {
            switch example.action {
            case .search(.reference):
                #expect(
                    BibleReferenceParser.reference(for: example.title, in: books) != nil,
                    "\(example.title) isn't read as a reference"
                )
            case .search(.words):
                let results = await BibleSearchIndex.shared.search(
                    tokens: BibleSearchTokenizer.tokens(in: example.title),
                    allowedBookIndices: nil,
                    maxResults: 200,
                    translation: .kjv
                )
                #expect(!results.isEmpty, "\(example.title) finds no verses")
            case .search(.topic):
                let terms = await BibleTermSearch.shared.matches(for: example.title)
                #expect(!terms.isEmpty, "\(example.title) finds no topic")
            case .search(.originalWord):
                let outcome = await StrongsSearch.search(
                    example.title,
                    allowingTransliteration: true,
                    translation: .kjv,
                    books: books,
                    allowedBookIndices: nil,
                    maxResults: 200
                )
                #expect(outcome?.results.isEmpty == false, "\(example.title) finds no verses by its original word")
            case .study(.bookOverview(let bookName)):
                let overview = await BibleBookOverviewRepository.shared.overview(forBookNamed: bookName)
                #expect(overview != nil, "\(bookName) has no book overview")
            case .study(.chapterInsights(let bookName, let chapterNumber)):
                let insights = await ChapterInsightsRepository.shared.insights(forBookNamed: bookName, chapterNumber: chapterNumber)
                #expect(insights != nil, "\(bookName) \(chapterNumber) has no chapter insights")
            }
        }
    }
}
