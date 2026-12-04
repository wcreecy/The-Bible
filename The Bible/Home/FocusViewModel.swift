import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
final class FocusViewModel {
    /// The saved focus, as stored in the app group and shown in the Live Activity.
    /// Edits in progress live in the card's draft until they are saved.
    private(set) var title: String = ""
    private(set) var body: String = ""
    private(set) var savedAt: Date? = nil

    var hasSaved: Bool {
        hasNonWhitespaceLetters(in: title) || hasNonWhitespaceLetters(in: body)
    }

    // App Group storage (match existing behavior)
    private var sharedDefaults: UserDefaults? { UserDefaults(suiteName: AppIdentifiers.appGroup) }

    // Initialize from storage on demand
    func loadFromStorage() {
        guard let shared = sharedDefaults else {
            title = ""
            body = ""
            savedAt = nil
            return
        }
        title = (shared.string(forKey: AppStorageKey.focusTitle) ?? "")
        body = (shared.string(forKey: AppStorageKey.focusBody) ?? "")
        let ts = shared.double(forKey: AppStorageKey.focusSavedAt)
        savedAt = ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }

    func save(title newTitle: String, body newBody: String) {
        let cleanTitle = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBody = newBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = Date()
        title = cleanTitle
        body = cleanBody
        savedAt = now

        if let shared = sharedDefaults {
            shared.set(cleanTitle, forKey: AppStorageKey.focusTitle)
            shared.set(cleanBody, forKey: AppStorageKey.focusBody)
            shared.set(now.timeIntervalSince1970, forKey: AppStorageKey.focusSavedAt)
        }

        // Keep the saved focus visible in the prayer Live Activity.
        PrayerTimerActivityController.shared.showFocus(
            title: cleanTitle.isEmpty ? nil : cleanTitle,
            body: cleanBody.isEmpty ? nil : cleanBody
        )
    }

    func clear() {
        title = ""
        body = ""
        savedAt = nil

        if let shared = sharedDefaults {
            shared.set("", forKey: AppStorageKey.focusTitle)
            shared.set("", forKey: AppStorageKey.focusBody)
            shared.removeObject(forKey: AppStorageKey.focusSavedAt)
        }

        PrayerTimerActivityController.shared.clearFocus()
    }

    func hasNonWhitespaceLetters(in s: String) -> Bool {
        let letters = CharacterSet.letters
        return s.unicodeScalars.contains { letters.contains($0) }
    }
}

extension PrayerTimerActivityController {
    /// Shows the saved Today's Intention as a Live Activity when one isn't already running, so it
    /// returns after the system ends it. The widget extension shares this controller but not
    /// the app's storage keys, so this lives in the app.
    func ensureSavedFocusIfNeeded() {
        guard let shared = UserDefaults(suiteName: AppIdentifiers.appGroup) else { return }
        let title = shared.string(forKey: AppStorageKey.focusTitle)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = shared.string(forKey: AppStorageKey.focusBody)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasContent = (!(title?.isEmpty ?? true) || !(body?.isEmpty ?? true))
        if hasContent {
            ensureFocusIfNone(
                title: (title?.isEmpty ?? true) ? nil : title,
                body: (body?.isEmpty ?? true) ? nil : body
            )
        }
    }
}
