import Foundation
import Testing
@testable import Bible

@MainActor
struct ExploreProgressTests {
    private func makeDefaults() -> UserDefaults {
        let suite = "ExploreProgressTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test
    func triedTopicsAreRecordedOnce() {
        let defaults = makeDefaults()
        ExploreProgress.markTried(.feature(.notes), defaults: defaults)
        ExploreProgress.markTried(.shortcuts, defaults: defaults)
        ExploreProgress.markTried(.feature(.notes), defaults: defaults)

        let raw = defaults.string(forKey: AppStorageKey.exploreTriedTopics) ?? ""
        #expect(raw == "notes,shortcuts")
        #expect(ExploreProgress.triedIDs(from: raw) == ["notes", "shortcuts"])
    }

    @Test
    func homeCardQuestionIsRememberedPerFeature() {
        let defaults = makeDefaults()
        #expect(!ExploreProgress.hasAskedToAddHomeCard(for: .verseOfDay, defaults: defaults))

        ExploreProgress.recordAskedToAddHomeCard(for: .verseOfDay, defaults: defaults)

        #expect(ExploreProgress.hasAskedToAddHomeCard(for: .verseOfDay, defaults: defaults))
        #expect(!ExploreProgress.hasAskedToAddHomeCard(for: .readingPlans, defaults: defaults))
    }

    /// Feature topics are saved under the feature's raw value, which never changes.
    @Test
    func featureTopicsUseTheirRawValues() {
        for feature in AppFeature.allCases {
            #expect(ExploreTopic.feature(feature).storageID == feature.rawValue)
        }
    }
}
