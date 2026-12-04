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
    private(set) var protectedScreenCount = 0

    var isLockEnabled: Bool {
        UserDefaults.standard.bool(forKey: AppStorageKey.locksPrayerList)
    }

    var canShowTitles: Bool {
        Self.shouldShowTitles(
            lockEnabled: isLockEnabled,
            titlesEnabled: UserDefaults.standard.bool(forKey: AppStorageKey.showsPrayerTitlesOnGlanceableSurfaces)
        )
    }

    static func shouldShowTitles(lockEnabled: Bool, titlesEnabled: Bool) -> Bool {
        !lockEnabled && titlesEnabled
    }

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.relock()
            }
        }
    }

    func relock() {
        isUnlocked = false
    }

    func protectedScreenAppeared() {
        protectedScreenCount += 1
    }

    func protectedScreenDisappeared() {
        protectedScreenCount = max(0, protectedScreenCount - 1)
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

    /// Asks for Face ID before the prayer list is deleted, so the lock can't be bypassed by
    /// deleting the list. Returns true right away when the lock is off.
    func authenticateToDelete() async -> Bool {
        guard isLockEnabled else { return true }
        return await authenticate(reason: "Authenticate to delete your prayer list.")
    }

    /// Asks for Face ID before a backup file is made, since the file holds the prayer list and
    /// isn't protected by the lock. Returns true right away when the lock is off.
    func authenticateToBackUp() async -> Bool {
        guard isLockEnabled else { return true }
        return await authenticate(reason: "Authenticate to back up your prayer list.")
    }

    /// Asks for Face ID before prayer requests are sent to someone. Returns true right away when
    /// the lock is off.
    func authenticateToShare() async -> Bool {
        guard isLockEnabled else { return true }
        return await authenticate(reason: "Authenticate to share prayer requests.")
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
    let isProtected: Bool
    @State private var privacyLock = PrayerPrivacyLock.shared
    @State private var didRequestUnlock = false

    func body(content: Content) -> some View {
        ZStack {
            content
                .opacity(isProtected && privacyLock.isLockEnabled && !privacyLock.isUnlocked ? 0 : 1)
                .allowsHitTesting(!isProtected || !privacyLock.isLockEnabled || privacyLock.isUnlocked)

            if isProtected && privacyLock.isLockEnabled && !privacyLock.isUnlocked {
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
        .onAppear {
            if isProtected { privacyLock.protectedScreenAppeared() }
        }
        .onDisappear {
            if isProtected { privacyLock.protectedScreenDisappeared() }
        }
    }
}

extension View {
    func prayerPrivacyLock(when isProtected: Bool = true) -> some View {
        modifier(PrayerPrivacyLockModifier(isProtected: isProtected))
    }
}
