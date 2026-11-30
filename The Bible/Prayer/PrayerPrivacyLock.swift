import LocalAuthentication
import Observation
import SwiftUI
import UIKit

/// Coordinates access to prayer titles throughout the app.
@MainActor
@Observable
final class PrayerPrivacyLock {
    static let shared = PrayerPrivacyLock()

    private(set) var isUnlocked = false
    private(set) var isAuthenticating = false

    var isLockEnabled: Bool {
        UserDefaults.standard.bool(forKey: AppStorageKey.locksPrayerList)
    }

    var canShowTitles: Bool {
        !isLockEnabled && UserDefaults.standard.bool(forKey: AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces)
    }

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.relock()
            }
        }
    }

    func relock() {
        isUnlocked = false
    }

    func enableLock() async -> Bool {
        guard await authenticate(reason: "Authenticate to lock your prayer list.") else { return false }
        UserDefaults.standard.set(true, forKey: AppStorageKey.locksPrayerList)
        UserDefaults.standard.set(false, forKey: AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces)
        isUnlocked = true
        return true
    }

    func disableLock() {
        UserDefaults.standard.set(false, forKey: AppStorageKey.locksPrayerList)
        isUnlocked = true
    }

    func unlock() async {
        _ = await authenticate(reason: "Authenticate to view your prayer list.")
    }

    private func authenticate(reason: String) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }

        let context = LAContext()
        do {
            guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { return false }
            try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            isUnlocked = true
            return true
        } catch {
            return false
        }
    }
}

/// Protects a screen that reveals prayer titles. Authentication is offered once per appearance.
struct PrayerPrivacyLockModifier: ViewModifier {
    @State private var privacyLock = PrayerPrivacyLock.shared
    @State private var didRequestUnlock = false

    func body(content: Content) -> some View {
        ZStack {
            content
                .opacity(privacyLock.isLockEnabled && !privacyLock.isUnlocked ? 0 : 1)
                .allowsHitTesting(!privacyLock.isLockEnabled || privacyLock.isUnlocked)

            if privacyLock.isLockEnabled && !privacyLock.isUnlocked {
                ContentUnavailableView {
                    Label("Prayer List is locked", systemImage: "lock.fill")
                } description: {
                    Text("Unlock to view your prayer requests.")
                } actions: {
                    Button("Unlock") {
                        Task { await privacyLock.unlock() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .task {
                    guard !didRequestUnlock else { return }
                    didRequestUnlock = true
                    await privacyLock.unlock()
                }
            }
        }
    }
}

extension View {
    func prayerPrivacyLock() -> some View {
        modifier(PrayerPrivacyLockModifier())
    }
}
