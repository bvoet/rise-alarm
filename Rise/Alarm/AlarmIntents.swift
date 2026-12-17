import AppIntents

struct StopAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop alarm"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Ring ID") var ringID: String
    @Parameter(title: "Alarm ID") var sourceID: String

    init() {
        self.ringID = ""
        self.sourceID = ""
    }

    init(ringID: String, sourceID: String) {
        self.ringID = ringID
        self.sourceID = sourceID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RingCoordinator.handleStop(ringID: ringID, sourceID: sourceID)
        return .result()
    }
}

struct SnoozeAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Snooze alarm"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Ring ID") var ringID: String
    @Parameter(title: "Alarm ID") var sourceID: String

    init() {
        self.ringID = ""
        self.sourceID = ""
    }

    init(ringID: String, sourceID: String) {
        self.ringID = ringID
        self.sourceID = sourceID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RingCoordinator.handleSnooze(ringID: ringID, sourceID: sourceID)
        return .result()
    }
}

struct WakeCheckIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Start wake-up check"
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Ring ID") var ringID: String
    @Parameter(title: "Alarm ID") var sourceID: String

    init() {
        self.ringID = ""
        self.sourceID = ""
    }

    init(ringID: String, sourceID: String) {
        self.ringID = ringID
        self.sourceID = sourceID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RingCoordinator.handleWakeCheck(ringID: ringID, sourceID: sourceID)
        return .result()
    }
}
