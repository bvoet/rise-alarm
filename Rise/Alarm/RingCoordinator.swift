import Foundation

/// Decides what happens when a button on a ringing alarm is pressed.
@MainActor
enum RingCoordinator {
    private static var store: AlarmStore { .shared }

    static func handleStop(ringID: String, sourceID: String) async {
        guard let prepared = prepare(ringID: ringID, sourceID: sourceID) else { return }
        let (item, session) = prepared
        var s = session
        if item.check != .none {
            // Stopping doesn't count as awake: ring again in a couple of minutes until the check is done.
            s.checkPending = true
            if let id = try? await AlarmScheduler.scheduleFollowUp(item: item, kind: .nag,
                                                                   minutes: AlarmScheduler.nagMinutes,
                                                                   snoozesUsed: s.snoozesUsed) {
                s.followUpIDs.append(id)
            }
            store.update(s)
        } else {
            store.clearSession(item.id)
        }
    }

    static func handleSnooze(ringID: String, sourceID: String) async {
        guard let prepared = prepare(ringID: ringID, sourceID: sourceID) else { return }
        let (item, session) = prepared
        var s = session
        s.snoozesUsed += 1
        if let id = try? await AlarmScheduler.scheduleFollowUp(item: item, kind: .snooze,
                                                               minutes: item.snoozeMinutes,
                                                               snoozesUsed: s.snoozesUsed) {
            s.followUpIDs.append(id)
        }
        store.update(s)
    }

    static func handleWakeCheck(ringID: String, sourceID: String) async {
        guard let prepared = prepare(ringID: ringID, sourceID: sourceID) else { return }
        let (item, session) = prepared
        var s = session
        s.checkPending = true
        // Safety net: if the app is closed before the check is done, ring again.
        if let id = try? await AlarmScheduler.scheduleFollowUp(item: item, kind: .nag,
                                                               minutes: AlarmScheduler.nagMinutes,
                                                               snoozesUsed: s.snoozesUsed) {
            s.followUpIDs.append(id)
        }
        store.update(s)
    }

    /// Called when the math or photo check is done.
    static func completeCheck(for item: AlarmItem) async {
        var s = store.session(for: item.id)
        guard s.checkPending else { return }
        s.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        s.followUpIDs = []
        s.checkPending = false

        guard item.stillAwakeCheck else {
            store.clearSession(item.id)
            return
        }

        // Ask "Still awake?" after a few minutes; ring again if there's no answer in time.
        let askAt = Date().addingTimeInterval(TimeInterval(item.stillAwakeDelay * 60))
        s.stillAwakeAt = askAt
        s.stillAwakeDeadline = askAt.addingTimeInterval(TimeInterval(item.stillAwakeWindow * 60))
        store.update(s)

        await StillAwakeNotifier.schedule(alarmID: item.id, label: item.displayLabel,
                                          at: askAt, windowMinutes: item.stillAwakeWindow)
        if let id = try? await AlarmScheduler.scheduleFollowUp(item: item, kind: .recheck,
                                                               minutes: item.stillAwakeDelay + item.stillAwakeWindow,
                                                               snoozesUsed: s.snoozesUsed) {
            var latest = store.session(for: item.id)
            latest.followUpIDs.append(id)
            store.update(latest)
        }
    }

    /// Called when "I'm awake" is tapped, in the notification or in the app. This ends the wake-up.
    static func confirmAwake(alarmID: UUID) {
        let s = store.session(for: alarmID)
        guard s.stillAwakeDeadline != nil else { return }
        s.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        StillAwakeNotifier.cancel(alarmID: alarmID)
        store.clearSession(alarmID)
    }

    /// Stops the ringing alarm and loads the alarm + session it belongs to.
    private static func prepare(ringID: String, sourceID: String) -> (AlarmItem, RingSession)? {
        guard let ring = UUID(uuidString: ringID) else { return nil }
        AlarmScheduler.stop(id: ring)
        guard let source = UUID(uuidString: sourceID), let item = store.alarm(id: source) else { return nil }
        var session = store.session(for: source)
        session.followUpIDs.removeAll { $0 == ring }
        // Any ring ends a pending "Still awake?" question.
        session.stillAwakeAt = nil
        session.stillAwakeDeadline = nil
        StillAwakeNotifier.cancel(alarmID: source)
        if ring == source && item.weekdays.isEmpty {
            store.markDisabled(id: source)
        }
        return (item, session)
    }
}
