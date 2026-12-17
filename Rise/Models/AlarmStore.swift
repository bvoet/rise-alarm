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
        upsert(item)
        do {
            try await AlarmScheduler.sync(item)
        } catch {
            errorMessage = error.localizedDescription
            if item.isEnabled {
                var off = item
                off.isEnabled = false
                upsert(off)
            }
        }
    }

    func setEnabled(_ item: AlarmItem, _ enabled: Bool) async {
        var copy = item
        copy.isEnabled = enabled
        await save(copy)
    }

    func delete(_ item: AlarmItem) {
        AlarmScheduler.cancel(id: item.id)
        if let session = sessions[item.id] {
            session.followUpIDs.forEach(AlarmScheduler.cancel(id:))
        }
        StillAwakeNotifier.cancel(alarmID: item.id)
        alarms.removeAll { $0.id == item.id }
        sessions[item.id] = nil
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

    /// Makes sure what AlarmKit has scheduled matches the list in the app.
    func reconcile() async {
        let scheduled = Set(((try? AlarmManager.shared.alarms) ?? []).map(\.id))
        for item in alarms where item.isEnabled && !scheduled.contains(item.id) {
            if item.weekdays.isEmpty {
                // One-time alarm that already rang.
                markDisabled(id: item.id)
            } else {
                try? await AlarmScheduler.sync(item)
            }
        }
    }

    // MARK: Ring sessions

    var pendingCheck: AlarmItem? {
        for session in sessions.values where session.checkPending {
            if let item = alarm(id: session.alarmID) { return item }
        }
        return nil
    }

    /// An alarm waiting for the "Still awake?" answer.
    var pendingStillAwake: (item: AlarmItem, session: RingSession)? {
        for session in sessions.values where session.stillAwakeDeadline != nil {
            if let item = alarm(id: session.alarmID) { return (item, session) }
        }
        return nil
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
