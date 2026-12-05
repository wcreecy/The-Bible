import Foundation
import OSLog
import TipKit

// Every contextual tip in the app, defined in one place so they can be reset and migrated
// together. A tip retires when it's dismissed or when the person uses the feature it
// describes (`invalidate(reason: .actionPerformed)`). Settings › Contextual Tips turns them
// all off through the shared `AppTipsSettings.isEnabled` rule.

/// State every tip's display rule reads.
nonisolated enum AppTipsSettings {
    /// Mirrors `AppStorageKey.contextualTipsEnabled`; set through `AppTips.setEnabled(_:)`.
    @Parameter static var isEnabled: Bool = true
}

/// A tip that follows the Contextual Tips setting.
protocol AppTip: Tip {
    /// The identifier this tip had before TipKit, used once to carry its dismissal over.
    static var legacyID: String { get }
}

extension AppTip {
    var rules: [Rule] {
        [#Rule(AppTipsSettings.$isEnabled) { $0 == true }]
    }
}

enum AppTips {
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "The Bible",
        category: "Tips"
    )

    /// One instance of every tip, for resetting and migrating them together.
    static let all: [any AppTip] = [
        ReaderTranslationsTip(),
        ReaderShortcutsTip(),
        ReaderStatusIconsTip(),
        ReaderVerseActionsTip(),
        SearchReferencesTip(),
        HomeCustomizationTip(),
        HomeLayoutEditorTip(),
        MindfulMinutesTip(),
        NotesQuickActionsTip(),
        ScriptureLinksTip(),
        CustomNoteTagsTip(),
        FavoritesManagementTip(),
        WordleReuseLetterTip(),
        StatsGenreTip()
    ]

    /// Loads TipKit's store. Call once at launch, after the settings defaults are registered.
    static func configure(defaults: UserDefaults = .standard) {
        do {
            try Tips.configure()
        } catch {
            logger.error("TipKit failed to configure: \(error.localizedDescription, privacy: .public)")
            return
        }
        AppTipsSettings.isEnabled = defaults.bool(forKey: AppStorageKey.contextualTipsEnabled)
        migrateLegacyDismissalsIfNeeded(defaults: defaults)
    }

    /// Turns every tip on or off. Turning tips on brings back the ones already dismissed.
    static func setEnabled(_ isEnabled: Bool) {
        AppTipsSettings.isEnabled = isEnabled
        if isEnabled {
            Task { await resetAll() }
        }
    }

    static func resetAll() async {
        for tip in all {
            await tip.resetEligibility()
        }
    }

    // MARK: - Migration from the UserDefaults tips

    private static let migratedKey = "contextualTipsMigratedToTipKitV1"
    /// Turning tips back on raised this number; a tip was dismissed while its stored number matched.
    private static let legacyResetGenerationKey = "contextualTipsResetGeneration"

    static func legacyDismissedGenerationKey(for id: String) -> String {
        "contextualTipDismissedGeneration.\(id)"
    }

    /// The legacy IDs of tips dismissed or learned under the old system and not since reset.
    static func legacyDismissedIDs(defaults: UserDefaults) -> Set<String> {
        let generation = defaults.integer(forKey: legacyResetGenerationKey)
        return Set(all.map { type(of: $0).legacyID }.filter { id in
            let key = legacyDismissedGenerationKey(for: id)
            return defaults.object(forKey: key) != nil && defaults.integer(forKey: key) == generation
        })
    }

    /// Retires, once, the tips someone already dismissed, so updating doesn't show them again.
    /// The old keys stay for one release in case this build is rolled back.
    private static func migrateLegacyDismissalsIfNeeded(defaults: UserDefaults) {
        guard !defaults.bool(forKey: migratedKey) else { return }
        let dismissed = legacyDismissedIDs(defaults: defaults)
        for tip in all where dismissed.contains(type(of: tip).legacyID) {
            tip.invalidate(reason: .tipClosed)
        }
        defaults.set(true, forKey: migratedKey)
    }
}

// MARK: - Reader

struct ReaderTranslationsTip: AppTip {
    static let legacyID = "reader.translations"
    /// Whether the translation control sits in the toolbar rather than the "…" menu.
    var usesFullToolbar = true

    var title: Text { Text("Choose a translation") }
    var message: Text? {
        usesFullToolbar
            ? Text("Tap the translation button at the top left to read another version. Your saved verses keep the translation they were saved in.")
            : Text("Tap the ellipsis button at the top right, then Translation, to read another version. Your saved verses keep the translation they were saved in.")
    }
    var image: Image? { Image(systemName: "character.book.closed") }
    var actions: [Action] {
        [Action(id: "chooseTranslation") { Text("Choose Translation") }]
    }
}

struct ReaderShortcutsTip: AppTip {
    static let legacyID = "reader.shortcuts"

    var title: Text { Text("Reader shortcuts") }
    var message: Text? {
        Text("Tap a verse to mark your place. Tap the ⋯ beside it, or the verse again, for notes, highlights, favorites, and more. Press and hold any verse for its actions without moving your place. Swipe left or right to change chapters.")
    }
    var image: Image? { Image(systemName: "hand.draw") }
}

struct ReaderStatusIconsTip: AppTip {
    static let legacyID = "reader.statusIcons"

    var title: Text { Text("Understand verse icons") }
    var message: Text? {
        Text("Icons beside a verse's reference show your bookmark, favorites, notes, and Scripture connections. Tap a note or Scripture connection icon to open it, or any other icon for the verse's actions. Change this in Settings › Bible Reader.")
    }
    var image: Image? { Image(systemName: "info.circle") }
}

/// Not shown in a `TipView`: while it's eligible, the marked verse's actions button is named
/// in words ("Tap for notes & more"). Retired the first time verse actions open.
struct ReaderVerseActionsTip: AppTip {
    static let legacyID = "reader.verseActions"

    var title: Text { Text("Tap for notes & more") }
}

// MARK: - Search

struct SearchReferencesTip: AppTip {
    static let legacyID = "search.references"

    var title: Text { Text("Search words, topics, or references") }
    var message: Text? {
        Text("Search for words such as love or faith, named topics such as the Lord's Prayer, or a reference such as John 3:16. Use the scope controls to narrow the results.")
    }
    var image: Image? { Image(systemName: "magnifyingglass") }
    var actions: [Action] {
        [Action(id: "tryReference") { Text("Try John 3:16") }]
    }
}

// MARK: - Home

struct HomeCustomizationTip: AppTip {
    static let legacyID = "home.customization"
    var isPad = false

    var title: Text { Text("Make Home your own") }
    var message: Text? {
        isPad
            ? Text("Tap Edit Home to arrange cards in any of the three columns, or choose them from Customize Home.")
            : Text("Choose which cards appear here and reorder them from Customize Home.")
    }
    var image: Image? { Image(systemName: "sparkles") }
    var actions: [Action] {
        [Action(id: "customizeHome") { Text("Customize Home") }]
    }
}

struct HomeLayoutEditorTip: AppTip {
    static let legacyID = "home.layoutEditor"
    var usesDashboard = false

    var title: Text { Text("Make Home yours") }
    var message: Text? {
        usesDashboard
            ? Text("Use the eye buttons to show or hide cards, drag or use the arrows to reorder, and use the move menu to choose a column.")
            : Text("Use the eye buttons to show or hide cards, and the arrows to reorder them.")
    }
    var image: Image? { Image(systemName: "rectangle.grid.1x2") }
}

// MARK: - Prayer

struct MindfulMinutesTip: AppTip {
    static let legacyID = "timer.mindfulMinutes"

    var title: Text { Text("Track mindful minutes") }
    var message: Text? {
        Text("Completed prayer and study timers can contribute Mindful Minutes to Apple Health when access is allowed in Settings.")
    }
    var image: Image? { Image(systemName: "heart.text.square") }
    var actions: [Action] {
        [Action(id: "timerSettings") { Text("Timer Settings") }]
    }
}

// MARK: - Notes

struct NotesQuickActionsTip: AppTip {
    static let legacyID = "notes.quickActions"

    var title: Text { Text("Browse and manage notes") }
    var message: Text? {
        Text("Use #Tags to organize notes. Search for a verse such as John 3:16 to find every note on it. Swipe or press and hold a note for quick actions.")
    }
    var image: Image? { Image(systemName: "hand.point.up.left") }
    var actions: [Action] {
        [Action(id: "searchNotes") { Text("Search Notes") }]
    }
}

struct ScriptureLinksTip: AppTip {
    static let legacyID = "notes.scriptureLinks"

    var title: Text { Text("Link Scripture references") }
    var message: Text? {
        Text("Type a reference such as John 3:16 in your note. It automatically becomes a tappable link with a Scripture preview.")
    }
    var image: Image? { Image(systemName: "link.badge.plus") }
}

struct CustomNoteTagsTip: AppTip {
    static let legacyID = "notes.customTags"

    var title: Text { Text("Organize with custom tags") }
    var message: Text? {
        Text("Type a tag such as #prayer in the note. Your existing tags are suggested as you type, and in Notes you can filter by tag.")
    }
    var image: Image? { Image(systemName: "number") }
}

// MARK: - Saved verses, games, stats

struct FavoritesManagementTip: AppTip {
    static let legacyID = "favorites.management"

    var title: Text { Text("Open and manage favorites") }
    var message: Text? {
        Text("Tap a favorite to open its verse. Touch and hold for Copy and Share, or swipe to share or remove it, with an option to undo.")
    }
    var image: Image? { Image(systemName: "heart.text.clipboard") }
}

struct WordleReuseLetterTip: AppTip {
    static let legacyID = "wordle.reuseLetter"

    var title: Text { Text("Reuse a correct letter") }
    var message: Text? {
        Text("Tap a correctly placed letter from an earlier guess to reuse it in your current guess.")
    }
    var image: Image? { Image(systemName: "hand.tap") }
}

struct StatsGenreTip: AppTip {
    static let legacyID = "stats.genre"

    var title: Text { Text("Explore a genre") }
    var message: Text? { Text("Tap a genre to see its books and reading time.") }
    var image: Image? { Image(systemName: "chart.bar.xaxis") }
}
