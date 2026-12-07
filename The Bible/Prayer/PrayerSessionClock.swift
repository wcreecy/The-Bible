import Foundation

/// Counts prayer time on the prayer screen while no timer is running: a session without a
/// timer, or the time after a timer finishes. The time counts toward the day as a prayer day
/// (and so the prayer streak) and goes to Mindful Minutes, as a timer's does.
///
/// The screen stays awake while praying, so a phone set down and forgotten could count for
/// hours. Time stops counting `idleLimit` after the last page change, until the next one.
@MainActor
final class PrayerSessionClock {
    static let idleLimit: TimeInterval = 20 * 60

    /// Records a stretch of prayer time. Replaceable for tests.
    var recordStretch: (Date, Date) -> Void = { start, end in
        ActivityDayStore.prayer.addTime(from: start, to: end)
        TodayChallengeStore.shared.recordPrayerTimeRecorded()
    }
    var beginMindful: (Date) -> Void = { MindfulMinutesTracker.shared.start(.prayerSession, at: $0) }
    var endMindful: (Date) -> Void = { MindfulMinutesTracker.shared.stop(.prayerSession, at: $0) }

    /// When prayer days were last deleted, here or on another device. Time counted before
    /// it went with the deletion, so it doesn't count toward a day again.
    static var statsClearedAt = Date.distantPast

    private var stretchStart: Date?
    private var lastActivity = Date.distantPast
    private var seenStatsClearedAt = PrayerSessionClock.statsClearedAt
    /// Seconds counted so far in this session.
    private(set) var countedSeconds = 0

    var isCounting: Bool { stretchStart != nil }

    /// Starts counting, as the screen opens or the app returns, when no timer is running.
    func resume(at date: Date = .now) {
        lastActivity = date
        guard stretchStart == nil else { return }
        stretchStart = date
        beginMindful(date)
    }

    /// Stops counting, as the app leaves the foreground or the screen closes.
    func pause(at date: Date = .now) {
        let countsFrom = applyStatsDeletion()
        guard let start = stretchStart else { return }
        stretchStart = nil
        // A forgotten phone stops counting at the idle limit.
        let end = min(date, lastActivity.addingTimeInterval(Self.idleLimit))
        // Prayer stats skip time before a deletion; Apple Health keeps the whole stretch.
        let statsStart = max(start, countsFrom)
        if end > statsStart {
            recordStretch(statsStart, end)
            countedSeconds += Int(end.timeIntervalSince(statsStart).rounded())
        }
        endMindful(max(start, end))
    }

    /// Starts the session total over if prayer time was deleted since it was last checked,
    /// and returns the time before which nothing may be recorded.
    private func applyStatsDeletion() -> Date {
        if Self.statsClearedAt > seenStatsClearedAt {
            seenStatsClearedAt = Self.statsClearedAt
            countedSeconds = 0
        }
        return seenStatsClearedAt
    }

    /// A page change. After an idle stretch, counting picks up again from now.
    func noteActivity(at date: Date = .now) {
        guard stretchStart != nil else {
            lastActivity = date
            return
        }
        if date.timeIntervalSince(lastActivity) > Self.idleLimit {
            pause(at: date)
            resume(at: date)
        } else {
            lastActivity = date
        }
    }

    /// Stops counting, as the prayer ends.
    func finish(at date: Date = .now) {
        pause(at: date)
    }
}
