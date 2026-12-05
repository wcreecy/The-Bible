import Testing
@testable import Bible

@MainActor
struct AppFeatureTests {
    /// A case missing from `caseDisplayRepresentations` compiles, then crashes when the
    /// Shortcuts app or Siri shows it.
    @Test
    func everyFeatureHasADisplayName() {
        let missing = AppFeature.allCases.filter { AppFeature.caseDisplayRepresentations[$0] == nil }
        #expect(missing.isEmpty)
    }

    /// Saved shortcuts store these strings; changing one breaks them.
    @Test
    func rawValuesMatchCaseNames() {
        for feature in AppFeature.allCases {
            #expect(feature.rawValue == String(describing: feature))
        }
    }

    @Test
    func exploreListsEachTopicOnce() {
        let topics = ExploreSection.allCases.flatMap(\.items).map(\.topic)
        #expect(Set(topics).count == topics.count)
    }

    /// Only Explore's Home card question needs a card to show.
    @Test
    func exploreAsksOnlyForFeaturesWithAHomeCard() {
        let asking = ExploreSection.allCases.flatMap(\.items).filter(\.asksToAddHomeCard)
        #expect(asking.allSatisfy { $0.homeCard != nil && $0.feature != nil })
    }
}
