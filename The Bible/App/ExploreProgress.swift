import Foundation

/// A row on Explore the App: one of the app's features, or a topic that isn't one, such as
/// Siri & Shortcuts.
enum ExploreTopic: Hashable, Identifiable {
    case feature(AppFeature)
    case shortcuts
    /// Back Up & Restore, in Settings. Not an `AppFeature`, so it has no shortcut.
    case backup
    /// The row of actions under a verse in the reader. Not an `AppFeature`: it needs a verse.
    case verseActions
    /// The Today's Intention card on Home. Not an `AppFeature`: it lives on its card.
    case todaysIntention
    /// Flashcards, inside Saved Verses. Not an `AppFeature`, so it has no shortcut.
    case flashcards

    var id: String { storageID }

    /// The name saved in `AppStorageKey.exploreTriedTopics`. Features use their raw value.
    var storageID: String {
        switch self {
        case .feature(let feature): feature.rawValue
        case .shortcuts: "shortcuts"
        case .backup: "backup"
        case .verseActions: "verseActions"
        case .todaysIntention: "todaysIntention"
        case .flashcards: "flashcards"
        }
    }
}

/// What this device has explored: the checkmarks on Explore the App, and which "Add to Home?"
/// questions have been answered. Kept on this device only, so it isn't registered for sync.
enum ExploreProgress {
    /// Records that a topic was used, wherever it was opened from.
    static func markTried(_ topic: ExploreTopic, defaults: UserDefaults = .standard) {
        insert(topic.storageID, forKey: AppStorageKey.exploreTriedTopics, in: defaults)
    }

    static func markTried(_ feature: AppFeature) {
        markTried(.feature(feature))
    }

    /// The tried topics' storage IDs, from the saved `AppStorageKey.exploreTriedTopics` value.
    static func triedIDs(from raw: String) -> Set<String> {
        Set(ids(from: raw))
    }

    static func hasAskedToAddHomeCard(
        for feature: AppFeature,
        defaults: UserDefaults = .standard
    ) -> Bool {
        ids(from: defaults.string(forKey: AppStorageKey.exploreHomeCardAsked) ?? "")
            .contains(feature.rawValue)
    }

    /// Records an answer either way, so the question is asked only once.
    static func recordAskedToAddHomeCard(
        for feature: AppFeature,
        defaults: UserDefaults = .standard
    ) {
        insert(feature.rawValue, forKey: AppStorageKey.exploreHomeCardAsked, in: defaults)
    }

    private static func ids(from raw: String) -> [String] {
        raw.split(separator: ",").map(String.init)
    }

    private static func insert(_ id: String, forKey key: String, in defaults: UserDefaults) {
        var saved = ids(from: defaults.string(forKey: key) ?? "")
        // Called from views' onAppear, so skip the write when nothing changes.
        guard !saved.contains(id) else { return }
        saved.append(id)
        defaults.set(saved.joined(separator: ","), forKey: key)
    }
}
