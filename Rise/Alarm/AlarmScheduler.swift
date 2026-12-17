import Foundation
import SwiftUI
import AlarmKit
import ActivityKit
import AppIntents

struct RingMetadata: AlarmMetadata {
    var sourceID: String
    var kind: String
}

enum RingKind: String {
    /// The alarm the user set up.
    case main
    /// A one-off alarm created by pressing Snooze.
    case snooze
    /// A one-off alarm that re-rings until the wake-up check is done.
    case nag
    /// A one-off alarm that rings when "Still awake?" wasn't answered in time.
    case recheck
}

enum SchedulerError: LocalizedError {
    case notAuthorized
    var errorDescription: String? {
        "Rise isn't allowed to set alarms. Open Settings › Apps › Rise and turn on Alarms."
    }
}

@MainActor
enum AlarmScheduler {
    /// Minutes between backup rings while the wake-up check isn't finished.
    static let nagMinutes = 2
    /// How many backup rings are scheduled in advance (10 × 2 min = 20 min).
    static let backupCount = 10

    private static var manager: AlarmManager { .shared }

    static func requestAuthorization() async -> Bool {
        switch manager.authorizationState {
        case .authorized:
            return true
        case .notDetermined:
            return (try? await manager.requestAuthorization()) == .authorized
        default:
            return false
        }
    }

    /// (Re)schedules the user's alarm, or removes it if it's switched off.
    /// While a day is skipped, that weekday is left out of the weekly repeat and next
    /// week's ring on that weekday is scheduled as a one-off; the app restores the full
    /// repeat once the skipped day has passed.
    static func sync(_ item: AlarmItem) async throws {
        cancelMain(item)
        guard item.isEnabled else { return }
        guard await requestAuthorization() else { throw SchedulerError.notAuthorized }
        try? await SoundLibrary.renderAlarmSound(for: item)

        let time = Alarm.Schedule.Relative.Time(hour: item.hour, minute: item.minute)
        guard item.isRepeating else {
            let once = Alarm.Schedule.relative(.init(time: time, repeats: .never))
            try await schedule(ringID: item.id, item: item, kind: .main, schedule: once, snoozesUsed: 0)
            return
        }

        var days = item.weekdays
        if let skip = item.activeSkipDate, let coverID = item.skipCoverID {
            let weekday = Calendar.current.component(.weekday, from: skip)
            days.removeAll { $0 == weekday }
            if let nextWeek = Calendar.current.date(byAdding: .day, value: 7, to: skip),
               let fire = item.fireDate(onDayOf: nextWeek) {
                try await schedule(ringID: coverID, item: item, kind: .main, schedule: .fixed(fire), snoozesUsed: 0)
            }
        }
        let localeDays = days.compactMap(localeWeekday)
        if !localeDays.isEmpty {
            let weekly = Alarm.Schedule.relative(.init(time: time, repeats: .weekly(localeDays)))
            try await schedule(ringID: item.id, item: item, kind: .main, schedule: weekly, snoozesUsed: 0)
        }
    }

    /// Removes the alarm's own ring (and the skip cover ring) from iOS.
    static func cancelMain(_ item: AlarmItem) {
        cancel(id: item.id)
        if let cover = item.skipCoverID { cancel(id: cover) }
    }

    /// Schedules a one-off ring (snooze or backup) at a set time and returns its id.
    static func scheduleFixed(item: AlarmItem, kind: RingKind, at date: Date, snoozesUsed: Int) async throws -> UUID {
        let id = UUID()
        try await schedule(ringID: id, item: item, kind: kind, schedule: .fixed(date), snoozesUsed: snoozesUsed)
        return id
    }

    /// The ids iOS currently has scheduled.
    static func scheduledIDs() -> Set<UUID> {
        Set(((try? manager.alarms) ?? []).map(\.id))
    }

    static func cancel(id: UUID) {
        try? manager.cancel(id: id)
    }

    static func stop(id: UUID) {
        try? manager.stop(id: id)
    }

    private static func schedule(ringID: UUID, item: AlarmItem, kind: RingKind,
                                 schedule: Alarm.Schedule, snoozesUsed: Int) async throws {
        let snoozesLeft = max(0, item.maxSnoozes - snoozesUsed)
        let title: String
        switch kind {
        case .main, .snooze: title = item.displayLabel
        case .nag: title = "Finish your wake-up check"
        case .recheck: title = "You didn't say you're awake"
        }
        let ring = ringID.uuidString
        let source = item.id.uuidString

        let stopButton = AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
        var secondaryButton: AlarmButton?
        var secondaryIntent: (any LiveActivityIntent)?

        if (kind == .main || kind == .snooze) && snoozesLeft > 0 {
            let text = snoozesLeft == 1 ? "Snooze (last)" : "Snooze (\(snoozesLeft) left)"
            secondaryButton = AlarmButton(text: LocalizedStringResource(stringLiteral: text),
                                          textColor: .white, systemImageName: "zzz")
            secondaryIntent = SnoozeAlarmIntent(ringID: ring, sourceID: source)
        } else if item.check != .none {
            secondaryButton = AlarmButton(text: "Wake-up check", textColor: .white,
                                          systemImageName: "checkmark.circle")
            secondaryIntent = WakeCheckIntent(ringID: ring, sourceID: source)
        }

        let behavior: AlarmPresentation.Alert.SecondaryButtonBehavior? = secondaryButton == nil ? nil : .custom
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: stopButton,
            secondaryButton: secondaryButton,
            secondaryButtonBehavior: behavior
        )
        let attributes = AlarmAttributes<RingMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: RingMetadata(sourceID: source, kind: kind.rawValue),
            tintColor: .orange
        )
        let configuration = AlarmManager.AlarmConfiguration<RingMetadata>(
            countdownDuration: nil,
            schedule: schedule,
            attributes: attributes,
            stopIntent: StopAlarmIntent(ringID: ring, sourceID: source),
            secondaryIntent: secondaryIntent,
            sound: SoundLibrary.alertSound(for: item)
        )
        _ = try await manager.schedule(id: ringID, configuration: configuration)
    }

    private static func localeWeekday(_ day: Int) -> Locale.Weekday? {
        switch day {
        case 1: return .sunday
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return nil
        }
    }
}
