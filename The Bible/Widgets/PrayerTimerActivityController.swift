import Foundation
import ActivityKit
import OSLog
import SwiftUI

private let liveActivityLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "The Bible",
    category: "LiveActivity"
)

@MainActor
final class PrayerTimerActivityController {
    static let shared = PrayerTimerActivityController()
    private init() {}

    private var activity: Activity<PrayerTimerAttributes>?
    @AppStorage(AppStorageKey.liveActivitiesEnabled) private var liveActivitiesEnabled: Bool = true

    // MARK: - Public API

    func start(sessionName: String, totalSeconds: Int, remainingSeconds: Int, isPaused: Bool) {
        guard liveActivitiesEnabled,
              #available(iOS 16.1, *),
              ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        Self.endAllPrayerActivities()

        let attributes = PrayerTimerAttributes(sessionName: sessionName)
        let status = isPaused ? "Paused" : "In progress"
        let shared = UserDefaults(suiteName: AppIdentifiers.appGroup)
        let focus = shared?.string(forKey: AppStorageKey.focusTitle)
        let body = shared?.string(forKey: AppStorageKey.focusBody)
        let state = PrayerTimerAttributes.ContentState(status: status, remaining: remainingSeconds, total: totalSeconds, focusTitle: focus, focusBody: body)
        do {
            if #available(iOS 17.0, *) {
                let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(1))
                activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            } else {
                activity = try Activity.request(attributes: attributes, contentState: state, pushType: nil)
            }
        } catch {
            liveActivityLogger.error("Failed to start PrayerTimer Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    func update(remainingSeconds: Int, totalSeconds: Int, isPaused: Bool) {
        guard #available(iOS 16.1, *), let activity else { return }
        let status = isPaused ? "Paused" : "In progress"
        let shared = UserDefaults(suiteName: AppIdentifiers.appGroup)
        let focus = shared?.string(forKey: AppStorageKey.focusTitle)
        let body = shared?.string(forKey: AppStorageKey.focusBody)
        let state = PrayerTimerAttributes.ContentState(status: status, remaining: remainingSeconds, total: totalSeconds, focusTitle: focus, focusBody: body)
        Task {
            if #available(iOS 17.0, *) {
                let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(1))
                await activity.update(content)
            } else {
                await activity.update(using: state)
            }
        }
    }
    
    /// Shows a newly saved focus. A running prayer timer shares this Live Activity, so it
    /// keeps going and just picks up the new text instead of being replaced.
    func showFocus(title: String?, body: String?) {
        guard liveActivitiesEnabled else { return }
        if let timerActivity = Self.runningTimerActivity() {
            Self.setFocus(on: timerActivity, title: title, body: body)
        } else {
            ensureActivityForFocus(title: title, body: body)
        }
    }

    /// Removes the focus without ending a running prayer timer.
    func clearFocus() {
        if let timerActivity = Self.runningTimerActivity() {
            Self.setFocus(on: timerActivity, title: nil, body: nil)
        } else {
            cancel()
        }
    }

    func ensureActivityForFocus(title: String?, body: String?) {
        guard liveActivitiesEnabled, #available(iOS 16.1, *) else { return }
        Self.endAllPrayerActivities()

        let attributes = PrayerTimerAttributes(sessionName: "Prayer Timer")
        let state = PrayerTimerAttributes.ContentState(status: "Focus", remaining: 0, total: 0, focusTitle: title, focusBody: body)
        do {
            if #available(iOS 17.0, *) {
                let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(1))
                activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            } else {
                activity = try Activity.request(attributes: attributes, contentState: state, pushType: nil)
            }
        } catch {
            liveActivityLogger.error("Failed to start Focus Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    func finish(finalStatus: String = "Finished") {
        guard #available(iOS 16.1, *) else { return }
        // End all PrayerTimer activities to avoid any lingering instances
        Self.endAllPrayerActivities(finalStatus: finalStatus)
        self.activity = nil
    }

    func cancel() {
        guard #available(iOS 16.1, *) else { return }
        // End all PrayerTimer activities immediately
        Self.endAllPrayerActivities()
        self.activity = nil
    }
    
    func ensureFocusIfNone(title: String?, body: String?) {
        guard liveActivitiesEnabled, #available(iOS 16.1, *) else { return }
        // If a prayer activity exists, do nothing.
        if !Activity<PrayerTimerAttributes>.activities.isEmpty { return }
        // Otherwise, start a Focus activity with provided title/body
        let attributes = PrayerTimerAttributes(sessionName: "Prayer Timer")
        let state = PrayerTimerAttributes.ContentState(status: "Focus", remaining: 0, total: 0, focusTitle: title, focusBody: body)
        do {
            if #available(iOS 17.0, *) {
                let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(1))
                self.activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            } else {
                self.activity = try Activity.request(attributes: attributes, contentState: state, pushType: nil)
            }
        } catch {
            liveActivityLogger.error("Failed to start Focus Live Activity (ensureIfNone): \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Focus helpers

    /// Focus-only activities use the "Focus" status; anything else is a prayer timer.
    private static func runningTimerActivity() -> Activity<PrayerTimerAttributes>? {
        Activity<PrayerTimerAttributes>.activities.first { act in
            if #available(iOS 17.0, *) {
                return act.content.state.status != "Focus"
            } else {
                return act.contentState.status != "Focus"
            }
        }
    }

    private static func setFocus(on act: Activity<PrayerTimerAttributes>, title: String?, body: String?) {
        Task {
            if #available(iOS 17.0, *) {
                var state = act.content.state
                state.focusTitle = title
                state.focusBody = body
                await act.update(ActivityContent(state: state, staleDate: .now.addingTimeInterval(1)))
            } else {
                var state = act.contentState
                state.focusTitle = title
                state.focusBody = body
                await act.update(using: state)
            }
        }
    }

    // MARK: - End-all helpers

    static func endAllPrayerActivities(finalStatus: String? = nil) {
        guard #available(iOS 16.1, *) else { return }
        let activities = Activity<PrayerTimerAttributes>.activities
        guard !activities.isEmpty else { return }

        Task {
            for act in activities {
                if #available(iOS 17.0, *) {
                    let state = act.content.state
                    let finalState = PrayerTimerAttributes.ContentState(
                        status: finalStatus ?? state.status,
                        remaining: finalStatus == nil ? state.remaining : 0,
                        total: finalStatus == nil ? state.total : 0,
                        focusTitle: finalStatus == nil ? state.focusTitle : nil,
                        focusBody: finalStatus == nil ? state.focusBody : nil
                    )
                    let content = ActivityContent(state: finalState, staleDate: nil)
                    await act.end(content, dismissalPolicy: .immediate)
                } else {
                    // iOS 16.x fallback
                    let state = act.contentState
                    let finalState = PrayerTimerAttributes.ContentState(
                        status: finalStatus ?? state.status,
                        remaining: finalStatus == nil ? state.remaining : 0,
                        total: finalStatus == nil ? state.total : 0,
                        focusTitle: finalStatus == nil ? state.focusTitle : nil,
                        focusBody: finalStatus == nil ? state.focusBody : nil
                    )
                    await act.end(using: finalState)
                }
            }
        }
    }
}
