import Foundation
import Testing
@testable import Bible

@MainActor
struct AppTipsTests {
    private func makeDefaults() throws -> (UserDefaults, String) {
        let suite = "AppTipsTests.\(UUID().uuidString)"
        return (try #require(UserDefaults(suiteName: suite)), suite)
    }

    @Test
    func everyTipHasAUniqueLegacyID() {
        let ids = AppTips.all.compactMap { type(of: $0).legacyID }
        #expect(Set(ids).count == ids.count)
    }

    @Test
    func migrationCarriesOverTipsDismissedInTheCurrentGeneration() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(2, forKey: "contextualTipsResetGeneration")
        defaults.set(2, forKey: AppTips.legacyDismissedGenerationKey(for: try #require(ReaderShortcutsTip.legacyID)))
        defaults.set(2, forKey: AppTips.legacyDismissedGenerationKey(for: try #require(WordleReuseLetterTip.legacyID)))

        #expect(AppTips.legacyDismissedIDs(defaults: defaults) == ["reader.shortcuts", "wordle.reuseLetter"])
    }

    @Test
    func migrationSkipsTipsBroughtBackByTurningTipsOnAgain() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // Dismissed in generation 0, then tips were turned off and on again.
        defaults.set(0, forKey: AppTips.legacyDismissedGenerationKey(for: try #require(HomeCustomizationTip.legacyID)))
        defaults.set(1, forKey: "contextualTipsResetGeneration")

        #expect(AppTips.legacyDismissedIDs(defaults: defaults).isEmpty)
    }

    @Test
    func migrationIgnoresTipsNeverDismissed() throws {
        let (defaults, suite) = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        // No stored value reads as 0, which matches the default generation; it must not count.
        #expect(AppTips.legacyDismissedIDs(defaults: defaults).isEmpty)
    }
}
