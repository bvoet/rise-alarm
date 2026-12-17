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
    var snoozeMinutes = 9
    /// 0 = snooze not allowed.
    var maxSnoozes = 2
    var check: WakeCheckType = .none
    var mathDifficulty: MathDifficulty = .medium
    var mathProblemCount = 3
    var hasPhotoReference = false
    /// 0 = lenient, 1 = strict.
    var photoStrictness = 0.5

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

enum Weekday {
    /// Weekday numbers in the order the user's calendar starts the week.
    static var ordered: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }
}

/// Tracks one "wake-up" from the first ring until the user is done (snoozes used, pending check, follow-up alarms).
struct RingSession: Codable {
    var alarmID: UUID
    var snoozesUsed = 0
    var checkPending = false
    var followUpIDs: [UUID] = []
}
