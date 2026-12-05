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
    func exploreListsEachFeatureOnce() {
        let features = ExploreSection.allCases.flatMap(\.items).map(\.feature)
        #expect(Set(features).count == features.count)
    }
}
