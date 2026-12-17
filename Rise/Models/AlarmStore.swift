import Foundation
import AlarmKit

@MainActor
final class AlarmStore: ObservableObject {
    static let shared = AlarmStore()

    @Published private(set) var alarms: [AlarmItem] = []
    @Published private(set) var sessions: [UUID: RingSession] = [:]
    @Published var errorMessage: String?

    private let defaults = UserDefaults.standard
    private let alarmsKey = "alarms.v1"
    private let sessionsKey = "sessions.v1"

    private init() { load() }

    // MARK: Alarms

    func alarm(id: UUID) -> AlarmItem? { alarms.first { $0.id == id } }

    var sortedAlarms: [AlarmItem] { alarms.sorted { ($0.hour, $0.minute) < ($1.hour, $1.minute) } }

    func save(_ item: AlarmItem) async {
        var item = item
        if item.activeSkipDate == nil { item.skipDate = nil }
        if item.skipDate != nil && item.skipCoverID == nil { item.skipCoverID = UUID() }
        upsert(item)
        do {
            try await AlarmScheduler.sync(item)
        } catch {
            errorMessage = error.localizedDescription
            if item.isEnabled {
                item.isEnabled = false
                upsert(item)
            }
        }
        await RingCoordinator.armNext(item)
    }

    func setEnabled(_ item: AlarmItem, _ enabled: Bool) async {
        var copy = item
        copy.isEnabled = enabled
        if !enabled { copy.skipDate = nil }
        await save(copy)
    }

    /// Skips the next ring of a repeating alarm without turning it off.
    func skipNext(_ item: AlarmItem) async {
        guard item.isRepeating, let next = item.nextFireDate(honoringSkip: false) else { return }
        var copy = item
        copy.isEnabled = true
        copy.skipDate = Calendar.current.startOfDay(for: next)
        await save(copy)
    }

    func cancelSkip(_ item: AlarmItem) async {
        var copy = item
        copy.skipDate = nil
        await save(copy)
    }

    func delete(_ item: AlarmItem) {
        AlarmScheduler.cancelMain(item)
        RingCoordinator.cancelSession(item.id)
        alarms.removeAll { $0.id == item.id }
        PhotoStore.delete(for: item.id)
        SoundLibrary.deleteAlarmSound(for: item.id)
        persist()
    }

    /// Marks an alarm off without touching AlarmKit (used after a one-time alarm has rung).
    func markDisabled(id: UUID) {
        guard var item = alarm(id: id), item.isEnabled else { return }
        item.isEnabled = false
        upsert(item)
    }

    private func upsert(_ item: AlarmItem) {
        if let i = alarms.firstIndex(where: { $0.id == item.id }) {
            alarms[i] = item
        } else {
            alarms.append(item)
        }
        persist()
    }

    /// Makes what iOS has scheduled match the app: restores the repeat after a skipped
    /// day, turns off one-time alarms that already rang, and arms backup rings.
    /// Leaves a wake-up that's in progress alone.
    func reconcile() async {
        let now = Date()
        let scheduled = AlarmScheduler.scheduledIDs()
        for original in alarms where original.isEnabled {
            var item = original
            var needsSync = false

            if item.skipDate != nil && item.activeSkipDate == nil {
                item.skipDate = nil
                upsert(item)
                needsSync = true
            }
            let coverScheduled = item.activeSkipDate != nil && item.skipCoverID.map(scheduled.contains) == true
            if !needsSync && !scheduled.contains(item.id) && !coverScheduled {
                if !item.isRepeating {
                    markDisabled(id: item.id)
                    continue
                }
                needsSync = true
            }
            if needsSync {
                try? await AlarmScheduler.sync(item)
            }
            if item.check != .none, sessions[item.id]?.isStale(at: now) ?? true {
                await RingCoordinator.armNext(item)
            }
        }
        for session in sessions.values where session.isStale(at: now) && alarm(id: session.alarmID)?.isEnabled != true {
            RingCoordinator.cancelSession(session.alarmID)
        }
    }

    // MARK: Ring sessions

    /// The alarm is ringing (or rang) and its wake-up check isn't done.
    func isCheckPending(_ id: UUID, at now: Date) -> Bool {
        guard let s = sessions[id], let item = alarm(id: id), item.check != .none, !s.isStale(at: now) else { return false }
        if let deadline = s.stillAwakeDeadline { return now >= deadline }
        if let start = s.ringStart { return now >= start }
        return false
    }

    func pendingCheck(at now: Date) -> AlarmItem? {
        alarms.first { isCheckPending($0.id, at: now) }
    }

    /// An alarm waiting for the "Still awake?" answer.
    func pendingStillAwake(at now: Date) -> (item: AlarmItem, session: RingSession)? {
        for session in sessions.values {
            if let deadline = session.stillAwakeDeadline, now < deadline, let item = alarm(id: session.alarmID) {
                return (item, session)
            }
        }
        return nil
    }

    /// The next time a wake-up screen could appear (a ring starting or a "Still awake?" deadline).
    func nextWakeEvent(after now: Date) -> Date? {
        sessions.values
            .flatMap { [$0.ringStart, $0.stillAwakeDeadline].compactMap { $0 } }
            .filter { $0 > now }
            .min()
    }

    /// The next alarm that will ring, and when.
    var nextRing: (item: AlarmItem, date: Date)? {
        alarms.filter(\.isEnabled)
            .compactMap { item in item.nextFireDate().map { (item: item, date: $0) } }
            .min { $0.date < $1.date }
    }

    func session(for id: UUID) -> RingSession { sessions[id] ?? RingSession(alarmID: id) }

    func update(_ session: RingSession) {
        sessions[session.alarmID] = session
        persist()
    }

    func clearSession(_ id: UUID) {
        sessions[id] = nil
        persist()
    }

    // MARK: Persistence

    private func load() {
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: alarmsKey), let list = try? decoder.decode([AlarmItem].self, from: data) {
            alarms = list
        }
        if let data = defaults.data(forKey: sessionsKey), let list = try? decoder.decode([RingSession].self, from: data) {
            sessions = Dictionary(list.map { ($0.alarmID, $0) }, uniquingKeysWith: { a, _ in a })
        }
    }

    private func persist() {
        let encoder = JSONEncoder()
        defaults.set(try? encoder.encode(alarms), forKey: alarmsKey)
        defaults.set(try? encoder.encode(Array(sessions.values)), forKey: sessionsKey)
    }
}
