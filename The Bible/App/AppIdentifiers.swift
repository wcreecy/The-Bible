import Foundation

/// Capability identifiers shared by the app and its widget extension. They must match the
/// entitlements files, so change them only together with those.
nonisolated enum AppIdentifiers {
    /// The CloudKit container that backs the SwiftData store.
    static let iCloudContainer = "iCloud.creecy.bible"
    /// The app group whose shared `UserDefaults` the widgets read.
    static let appGroup = "group.bible.app"
}
