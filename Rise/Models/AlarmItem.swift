import Foundation

enum WakeCheckType: String, Codable, CaseIterable, Identifiable {
    case none, math, photo
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "None"
        case .math: return "Math problems"
        case .photo: return "Photo match"
        }
    }
}

enum MathDifficulty: String, Codable, CaseIterable, Identifiable {
    case easy, medium, hard
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct AlarmItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var hour = 7
    var minute = 0
    var label = ""
    /// Calendar weekday numbers: 1 = Sunday ... 7 = Saturday. Empty = rings once.
    var weekdays: [Int] = []
    var isEnabled = true
    /// Sound id from SoundLibrary, nil = iOS default alarm sound.
    var soundID: String? = SoundLibrary.defaultSoundID
    var gradualVolume = true
    /// Loudest the alarm gets, 0.1...1 (relative to the phone's ringer volume).
    var volume = 1.0
    var snoozeMinutes = 9
    /// 0 = snooze not allowed.
    var maxSnoozes = 2
    var check: WakeCheckType = .none
    var mathDifficulty: MathDifficulty = .medium
    var mathProblemCount = 3
    var hasPhotoReference = false
    /// 0 = lenient, 1 = strict.
    var photoStrictness = 0.5
    /// After the wake-up check, ask "Still awake?" and ring again if there's no answer.
    var stillAwakeCheck = true
    /// Minutes after the wake-up check until the "Still awake?" notification.
    var stillAwakeDelay = 2
    /// Minutes you have to answer the notification before the alarm rings again.
    var stillAwakeWindow = 1
    /// A day whose ring is skipped (repeating alarms only).
    var skipDate: Date? = nil
    /// AlarmKit id of the one-off alarm that covers next week's ring while a weekday is skipped.
    var skipCoverID: UUID? = nil

    var displayLabel: String { label.isEmpty ? "Alarm" : label }

    var timeString: String {
        let date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    var repeatSummary: String {
        let set = Set(weekdays)
        if set.isEmpty { return "Once" }
        if set.count == 7 { return "Every day" }
        if set == [2, 3, 4, 5, 6] { return "Weekdays" }
        if set == [1, 7] { return "Weekends" }
        let symbols = Calendar.current.shortWeekdaySymbols
        return Weekday.ordered.filter { set.contains($0) }.map { symbols[$0 - 1] }.joined(separator: " ")
    }
}

extension AlarmItem {
    /// Reads saved alarms, filling in defaults for settings added in later versions.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AlarmItem()
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? d.id
        hour = try c.decodeIfPresent(Int.self, forKey: .hour) ?? d.hour
        minute = try c.decodeIfPresent(Int.self, forKey: .minute) ?? d.minute
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? d.label
        weekdays = try c.decodeIfPresent([Int].self, forKey: .weekdays) ?? d.weekdays
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled
        soundID = c.contains(.soundID) ? try c.decodeIfPresent(String.self, forKey: .soundID) : d.soundID
        gradualVolume = try c.decodeIfPresent(Bool.self, forKey: .gradualVolume) ?? d.gradualVolume
        volume = try c.decodeIfPresent(Double.self, forKey: .volume) ?? d.volume
        snoozeMinutes = try c.decodeIfPresent(Int.self, forKey: .snoozeMinutes) ?? d.snoozeMinutes
        maxSnoozes = try c.decodeIfPresent(Int.self, forKey: .maxSnoozes) ?? d.maxSnoozes
        check = try c.decodeIfPresent(WakeCheckType.self, forKey: .check) ?? d.check
        mathDifficulty = try c.decodeIfPresent(MathDifficulty.self, forKey: .mathDifficulty) ?? d.mathDifficulty
        mathProblemCount = try c.decodeIfPresent(Int.self, forKey: .mathProblemCount) ?? d.mathProblemCount
        hasPhotoReference = try c.decodeIfPresent(Bool.self, forKey: .hasPhotoReference) ?? d.hasPhotoReference
        photoStrictness = try c.decodeIfPresent(Double.self, forKey: .photoStrictness) ?? d.photoStrictness
        stillAwakeCheck = try c.decodeIfPresent(Bool.self, forKey: .stillAwakeCheck) ?? d.stillAwakeCheck
        stillAwakeDelay = try c.decodeIfPresent(Int.self, forKey: .stillAwakeDelay) ?? d.stillAwakeDelay
        stillAwakeWindow = try c.decodeIfPresent(Int.self, forKey: .stillAwakeWindow) ?? d.stillAwakeWindow
        skipDate = try c.decodeIfPresent(Date.self, forKey: .skipDate)
        skipCoverID = try c.decodeIfPresent(UUID.self, forKey: .skipCoverID)
    }
}

extension AlarmItem {
    var isRepeating: Bool { !weekdays.isEmpty }

    /// The alarm's time on the given day.
    func fireDate(onDayOf day: Date) -> Date? {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    /// When this alarm rings next (ignores whether it's switched on).
    func nextFireDate(after date: Date = Date(), honoringSkip: Bool = true) -> Date? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: date)
        for offset in 0...15 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today),
                  let fire = fireDate(onDayOf: day), fire > date else { continue }
            if isRepeating && !weekdays.contains(cal.component(.weekday, from: fire)) { continue }
            if honoringSkip, isRepeating, let skipDate, cal.isDate(fire, inSameDayAs: skipDate) { continue }
            return fire
        }
        return nil
    }

    /// The skipped day, if it's still in the future and on one of the alarm's days.
    var activeSkipDate: Date? {
        guard isRepeating, let skipDate,
              weekdays.contains(Calendar.current.component(.weekday, from: skipDate)),
              let fire = fireDate(onDayOf: skipDate), fire > Date() else { return nil }
        return skipDate
    }
}

enum Weekday {
    /// Weekday numbers in the order the user's calendar starts the week.
    static var ordered: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}

/// Tracks one "wake-up" from the first ring until the user is done (snoozes used, pending check, follow-up alarms).
/// Tracks one wake-up: from the ring (or the armed next ring) until the check is done.
struct RingSession: Codable {
    var alarmID: UUID
    var snoozesUsed = 0
    /// AlarmKit ids of the snooze and backup rings scheduled for this wake-up.
    var followUpIDs: [UUID] = []
    /// When this wake-up starts ringing (the alarm time, or the end of a snooze).
    var ringStart: Date? = nil
    /// When the "Still awake?" notification arrives.
    var stillAwakeAt: Date? = nil
    /// When the alarm rings again if "Still awake?" isn't answered.
    var stillAwakeDeadline: Date? = nil

    init(alarmID: UUID) { self.alarmID = alarmID }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        alarmID = try c.decode(UUID.self, forKey: .alarmID)
        snoozesUsed = try c.decodeIfPresent(Int.self, forKey: .snoozesUsed) ?? 0
        followUpIDs = try c.decodeIfPresent([UUID].self, forKey: .followUpIDs) ?? []
        ringStart = try c.decodeIfPresent(Date.self, forKey: .ringStart)
        stillAwakeAt = try c.decodeIfPresent(Date.self, forKey: .stillAwakeAt)
        stillAwakeDeadline = try c.decodeIfPresent(Date.self, forKey: .stillAwakeDeadline)
    }

    /// Sessions older than this are abandoned and cleared.
    static let staleAfter: TimeInterval = 3 * 60 * 60

    func isStale(at now: Date) -> Bool {
        guard let reference = stillAwakeDeadline ?? ringStart else { return true }
        return now.timeIntervalSince(reference) > Self.staleAfter
    }
}
