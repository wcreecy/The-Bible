import Foundation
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

    /// Explore shows Siri phrases as hand-written text. The phrases people can actually say
    /// come from `BibleAppShortcuts`, which has no API to read them back, so these read the
    /// copy the compiler writes into the app bundle.
    @Test
    func exploreSiriPageListsAPhraseForEachShortcut() throws {
        let shortcuts = try Self.compiledShortcutPhrases()
        let shown = ExploreSection.siriPhrases.map { String(localized: $0) }
        #expect(shown.count == shortcuts.count, "Siri & Shortcuts' page should list one phrase per shortcut")
        for (phrase, shortcutPhrases) in zip(shown, shortcuts) {
            #expect(shortcutPhrases.contains(phrase), "\(phrase) isn't one of its shortcut's phrases")
        }
    }

    @Test
    func exploreFeaturePhrasesAreRealShortcutPhrases() throws {
        let phrases = Set(try Self.compiledShortcutPhrases().flatMap { $0 })
        for item in ExploreSection.allCases.flatMap(\.items) {
            guard let phrase = item.siriPhrase else { continue }
            #expect(phrases.contains(String(localized: phrase)), "\(item.topic.storageID)'s Siri phrase isn't a shortcut phrase")
        }
    }

    /// Each App Shortcut's phrases, in order, with the app's name filled in as Explore writes it.
    private static func compiledShortcutPhrases() throws -> [[String]] {
        struct Metadata: Decodable {
            struct Shortcut: Decodable {
                struct Phrase: Decodable { let key: String }
                let phraseTemplates: [Phrase]
            }
            let autoShortcuts: [Shortcut]
        }
        let url = try #require(Bundle.main.url(
            forResource: "extract",
            withExtension: "actionsdata",
            subdirectory: "Metadata.appintents"
        ))
        let metadata = try JSONDecoder().decode(Metadata.self, from: Data(contentsOf: url))
        return metadata.autoShortcuts.map { shortcut in
            shortcut.phraseTemplates.map { $0.key.replacingOccurrences(of: "${applicationName}", with: "The Bible") }
        }
    }

    /// Only Explore's Home card question needs a card to show.
    @Test
    func exploreAsksOnlyForFeaturesWithAHomeCard() {
        let asking = ExploreSection.allCases.flatMap(\.items).filter(\.asksToAddHomeCard)
        #expect(asking.allSatisfy { $0.homeCard != nil && $0.feature != nil })
    }
}
