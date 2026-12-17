import Foundation

/// Runs a wake-up from the ring until you're confirmed awake.
///
/// iOS always shows a Stop button and doesn't reliably tell the app when it's pressed,
/// so for alarms with a wake-up check the backup rings are scheduled *in advance*:
/// every few minutes after the alarm time. Pressing Stop changes nothing; only
/// finishing the check in Rise cancels them.
@MainActor
enum RingCoordinator {
    private static var store: AlarmStore { .shared }
    private static var nagInterval: TimeInterval { TimeInterval(AlarmScheduler.nagMinutes * 60) }

    // MARK: Arming

    /// Clears the current wake-up and schedules the backup rings for the alarm's next ring.
    static func armNext(_ item: AlarmItem) async {
        cancelSession(item.id)
        guard item.isEnabled, item.check != .none, let fire = item.nextFireDate() else { return }
        var s = RingSession(alarmID: item.id)
        s.ringStart = fire
        store.update(s)
        s.followUpIDs = await scheduleBackups(item, startingAt: fire.addingTimeInterval(nagInterval), firstKind: .nag)
        store.update(s)
    }

    /// Cancels every pending ring and notification of the alarm's current wake-up.
    static func cancelSession(_ id: UUID) {
        store.sessions[id]?.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        StillAwakeNotifier.cancel(alarmID: id)
        store.clearSession(id)
    }

    private static func scheduleBackups(_ item: AlarmItem, startingAt first: Date, firstKind: RingKind) async -> [UUID] {
        var ids: [UUID] = []
        for k in 0..<AlarmScheduler.backupCount {
            let date = first.addingTimeInterval(TimeInterval(k) * nagInterval)
            if let id = try? await AlarmScheduler.scheduleFixed(item: item, kind: k == 0 ? firstKind : .nag,
                                                                at: date, snoozesUsed: item.maxSnoozes) {
                ids.append(id)
            }
        }
        return ids
    }

    // MARK: Buttons on the ringing alarm

    static func handleStop(ringID: String, sourceID: String) async {
        guard case let (item, _)? = prepare(ringID: ringID, sourceID: sourceID) else { return }
        // With a wake-up check, the backup rings are already scheduled: nothing to do.
        if item.check == .none {
            store.clearSession(item.id)
        }
    }

    static func handleSnooze(ringID: String, sourceID: String) async {
        guard case let (item, session)? = prepare(ringID: ringID, sourceID: sourceID) else { return }
        let now = Date()
        var s = session
        if s.isStale(at: now) && (s.ringStart ?? .distantFuture) < now {
            // Left over from an earlier day.
            s = RingSession(alarmID: item.id)
        }
        s.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        s.followUpIDs = []
        s.snoozesUsed += 1
        let snoozeAt = now.addingTimeInterval(TimeInterval(item.snoozeMinutes * 60))
        s.ringStart = snoozeAt
        store.update(s)

        if let id = try? await AlarmScheduler.scheduleFixed(item: item, kind: .snooze, at: snoozeAt, snoozesUsed: s.snoozesUsed) {
            s.followUpIDs.append(id)
        }
        if item.check != .none {
            s.followUpIDs += await scheduleBackups(item, startingAt: snoozeAt.addingTimeInterval(nagInterval), firstKind: .nag)
        }
        store.update(s)
    }

    static func handleWakeCheck(ringID: String, sourceID: String) async {
        guard case let (item, session)? = prepare(ringID: ringID, sourceID: sourceID) else { return }
        let now = Date()
        // Normally the session is already ringing. If not (e.g. backups weren't armed), start one now.
        if !store.isCheckPending(item.id, at: now) {
            var s = session
            s.followUpIDs.forEach(AlarmScheduler.cancel(id:))
            s.ringStart = now
            s.stillAwakeAt = nil
            s.stillAwakeDeadline = nil
            store.update(s)
            s.followUpIDs = await scheduleBackups(item, startingAt: now.addingTimeInterval(nagInterval), firstKind: .nag)
            store.update(s)
        }
    }

    // MARK: Finishing

    /// Called when the math or photo check is done.
    static func completeCheck(for item: AlarmItem) async {
        let now = Date()
        guard store.isCheckPending(item.id, at: now) else { return }
        var s = store.session(for: item.id)
        s.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        s.followUpIDs = []

        guard item.stillAwakeCheck else {
            await finish(item)
            return
        }

        // Ask "Still awake?" after a few minutes. The re-rings are scheduled now, so they
        // happen unless the question is answered in time.
        let askAt = now.addingTimeInterval(TimeInterval(item.stillAwakeDelay * 60))
        let deadline = askAt.addingTimeInterval(TimeInterval(item.stillAwakeWindow * 60))
        s.stillAwakeAt = askAt
        s.stillAwakeDeadline = deadline
        store.update(s)

        await StillAwakeNotifier.schedule(alarmID: item.id, label: item.displayLabel,
                                          at: askAt, windowMinutes: item.stillAwakeWindow)
        let ids = await scheduleBackups(item, startingAt: deadline, firstKind: .recheck)
        if var latest = store.sessions[item.id], latest.stillAwakeDeadline == deadline {
            latest.followUpIDs = ids
            store.update(latest)
        } else {
            ids.forEach(AlarmScheduler.cancel(id:))
        }
    }

    /// "I'm awake" tapped, in the notification or the app. Ends the wake-up.
    static func confirmAwake(alarmID: UUID) async {
        guard let s = store.sessions[alarmID], let deadline = s.stillAwakeDeadline,
              Date() < deadline.addingTimeInterval(15),
              let item = store.alarm(id: alarmID) else { return }
        await finish(item)
    }

    /// The wake-up is over: clear it and get ready for the next ring.
    private static func finish(_ item: AlarmItem) async {
        cancelSession(item.id)
        if item.isRepeating {
            await armNext(item)
        } else {
            store.markDisabled(id: item.id)
        }
    }

    /// Stops the ringing alarm and loads the alarm + session it belongs to.
    private static func prepare(ringID: String, sourceID: String) -> (AlarmItem, RingSession)? {
        guard let ring = UUID(uuidString: ringID) else { return nil }
        AlarmScheduler.stop(id: ring)
        guard let source = UUID(uuidString: sourceID), let item = store.alarm(id: source) else { return nil }
        var session = store.session(for: source)
        if store.sessions[source] != nil {
            session.followUpIDs.removeAll { $0 == ring }
            store.update(session)
        }
        if ring == source && !item.isRepeating {
            store.markDisabled(id: source)
        }
        return (item, session)
    }
}
