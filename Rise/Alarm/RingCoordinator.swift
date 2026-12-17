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

    static func completeCheck(for item: AlarmItem) {
        let session = store.session(for: item.id)
        session.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        store.clearSession(item.id)
    }

    /// Stops the ringing alarm and loads the alarm + session it belongs to.
    private static func prepare(ringID: String, sourceID: String) -> (AlarmItem, RingSession)? {
        guard let ring = UUID(uuidString: ringID) else { return nil }
        AlarmScheduler.stop(id: ring)
        guard let source = UUID(uuidString: sourceID), let item = store.alarm(id: source) else { return nil }
        var session = store.session(for: source)
        session.followUpIDs.removeAll { $0 == ring }
        if ring == source && item.weekdays.isEmpty {
            store.markDisabled(id: source)
        }
        return (item, session)
    }
}
