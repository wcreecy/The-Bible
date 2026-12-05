// AppTab.swift
import Foundation
import SwiftUI

// Raw values are the tab bar positions: TabReselectionObserver reports the tapped tab by index.
enum AppTab: Int, CaseIterable {
    case home = 0
    case bible
    case prayer
    case games
    case more

    var name: String {
        switch self {
        case .home: return "home"
        case .bible: return "bible"
        case .prayer: return "prayer"
        case .games: return "games"
        case .more: return "more"
        }
    }

    static func from(name: String) -> AppTab? {
        switch name.lowercased() {
        case "home": return .home
        case "bible", "search": return .bible
        case "prayer", "prayerlist": return .prayer
        case "games": return .games
        // Notes moved from its own tab into More.
        case "more", "notes", "favorites", "stats", "settings": return .more
        default: return nil
        }
    }

    /// The background this tab shows behind its pages. Prayer keeps More's, where it used to live.
    var backgroundPage: AppBackgroundPage {
        switch self {
        case .home: .home
        case .bible: .bible
        case .prayer: .more
        case .games: .games
        case .more: .more
        }
    }
}

enum LaunchTabPreference: String, CaseIterable, Identifiable {
    case home
    case bible
    case prayer
    case games

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .home: "Home"
        case .bible: "Bible"
        case .prayer: "Prayer"
        case .games: "Games"
        }
    }

    var appTab: AppTab {
        switch self {
        case .home: .home
        case .bible: .bible
        case .prayer: .prayer
        case .games: .games
        }
    }

    static let defaultsKey = "launchTabPreference"
    /// Saved by earlier versions, when Notes was a tab. Those devices now open to Home.
    private static let retiredNotesValue = "notes"

    static func currentDeviceSelection(defaults: UserDefaults = .standard) -> AppTab {
        if defaults.string(forKey: defaultsKey) == retiredNotesValue {
            defaults.set(home.rawValue, forKey: defaultsKey)
        }
        let rawValue = defaults.string(forKey: defaultsKey) ?? home.rawValue
        return LaunchTabPreference(rawValue: rawValue)?.appTab ?? .home
    }
}
