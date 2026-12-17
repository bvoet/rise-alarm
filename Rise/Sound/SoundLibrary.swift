import Foundation
import AVFoundation
import ActivityKit

struct SoundInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let isBuiltIn: Bool
}

enum SoundError: LocalizedError {
    case unreadable
    var errorDescription: String? { "That file couldn't be read as audio. Try an MP3, M4A or WAV file." }
}

/// Keeps alarm sounds in Library/Sounds, where iOS looks for custom alarm sounds.
/// Every sound is stored twice: a normal version and a "_fade" version that starts quiet
/// and grows louder. iOS plays alarm sounds at one fixed volume, so the gradual volume is
/// built into the file itself.
@MainActor
final class SoundLibrary: ObservableObject {
    static let shared = SoundLibrary()
    nonisolated static let defaultSoundID = "builtin-chime"

    /// Longest sound kept, in seconds.
    nonisolated static let maxSeconds = 30.0
    /// How long the volume takes to reach full.
    nonisolated static let fadeSeconds = 20.0

    @Published private(set) var sounds: [SoundInfo] = []

    private let namesKey = "soundNames.v1"
    private var player: AVAudioPlayer?

    private init() { refresh() }

    nonisolated static var directory: URL {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return lib.appendingPathComponent("Sounds", isDirectory: true)
    }

    nonisolated static func fileName(id: String, fade: Bool) -> String {
        fade ? "\(id)_fade.caf" : "\(id).caf"
    }

    nonisolated static func fileURL(id: String, fade: Bool) -> URL {
        directory.appendingPathComponent(fileName(id: id, fade: fade))
    }

    /// The per-alarm copy of its sound, with that alarm's volume and fade baked in.
    nonisolated static func alarmFileName(for alarmID: UUID) -> String { "alarm-\(alarmID.uuidString).caf" }

    nonisolated static func alarmFileURL(for alarmID: UUID) -> URL {
        directory.appendingPathComponent(alarmFileName(for: alarmID))
    }

    /// Writes the alarm's own sound file. Call before scheduling the alarm.
    nonisolated static func renderAlarmSound(for item: AlarmItem) async throws {
        let url = alarmFileURL(for: item.id)
        guard let id = item.soundID else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        let source = fileURL(id: id, fade: false)
        let volume = Float(min(1, max(0.1, item.volume)))
        let fade = item.gradualVolume
        let signature = "\(id)|\(volume)|\(fade)"
        let signatureKey = "renderedSound.\(item.id.uuidString)"
        if UserDefaults.standard.string(forKey: signatureKey) == signature,
           FileManager.default.fileExists(atPath: url.path) {
            return
        }
        try await Task.detached(priority: .userInitiated) {
            let input = try AVAudioFile(forReading: source)
            let frames = AVAudioFrameCount(input.length)
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: frames) else {
                throw SoundError.unreadable
            }
            try input.read(into: buffer, frameCount: frames)
            Self.applyGain(buffer, volume)
            if fade { Self.applyFadeIn(buffer) }
            try Self.write(buffer, to: url)
        }.value
        UserDefaults.standard.set(signature, forKey: signatureKey)
    }

    nonisolated static func deleteAlarmSound(for alarmID: UUID) {
        UserDefaults.standard.removeObject(forKey: "renderedSound.\(alarmID.uuidString)")
        try? FileManager.default.removeItem(at: alarmFileURL(for: alarmID))
    }

    nonisolated static func alertSound(for item: AlarmItem) -> AlertConfiguration.AlertSound {
        if item.soundID != nil, FileManager.default.fileExists(atPath: alarmFileURL(for: item.id).path) {
            return .named(alarmFileName(for: item.id))
        }
        guard let id = item.soundID,
              FileManager.default.fileExists(atPath: fileURL(id: id, fade: item.gradualVolume).path) else {
            return .default
        }
        return .named(fileName(id: id, fade: item.gradualVolume))
    }

    func name(for id: String?) -> String {
        guard let id else { return "iOS default" }
        return sounds.first { $0.id == id }?.name ?? "iOS default"
    }

    // MARK: Install / import / delete

    func installBuiltInsIfNeeded() async {
        let urls = Bundle.main.urls(forResourcesWithExtension: "wav", subdirectory: nil) ?? []
        var names = storedNames
        for url in urls {
            let name = url.deletingPathExtension().lastPathComponent
            let id = "builtin-" + name.lowercased()
            names[id] = name
            if FileManager.default.fileExists(atPath: Self.fileURL(id: id, fade: true).path) { continue }
            try? await Self.process(source: url, id: id)
        }
        storedNames = names
        refresh()
    }

    func importSound(from url: URL) async throws -> SoundInfo {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: temp)
        defer { try? FileManager.default.removeItem(at: temp) }

        let id = "custom-" + UUID().uuidString.prefix(8).lowercased()
        try await Self.process(source: temp, id: id)

        var names = storedNames
        names[id] = url.deletingPathExtension().lastPathComponent
        storedNames = names
        refresh()
        return SoundInfo(id: id, name: names[id] ?? id, isBuiltIn: false)
    }

    func delete(_ sound: SoundInfo) {
        guard !sound.isBuiltIn else { return }
        try? FileManager.default.removeItem(at: Self.fileURL(id: sound.id, fade: false))
        try? FileManager.default.removeItem(at: Self.fileURL(id: sound.id, fade: true))
        var names = storedNames
        names[sound.id] = nil
        storedNames = names
        refresh()
    }

    // MARK: Preview

    func preview(id: String?, fade: Bool, volume: Double = 1) {
        stopPreview()
        guard let id else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: Self.fileURL(id: id, fade: fade))
        player?.volume = Float(min(1, max(0.1, volume)))
        player?.play()
    }

    func stopPreview() {
        player?.stop()
        player = nil
    }

    // MARK: Internals

    private var storedNames: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: namesKey) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: namesKey) }
    }

    private func refresh() {
        let names = storedNames
        sounds = names
            .filter { FileManager.default.fileExists(atPath: Self.fileURL(id: $0.key, fade: false).path) }
            .map { SoundInfo(id: $0.key, name: $0.value, isBuiltIn: $0.key.hasPrefix("builtin-")) }
            .sorted { ($0.isBuiltIn ? 0 : 1, $0.name) < ($1.isBuiltIn ? 0 : 1, $1.name) }
    }

    /// Converts any audio file into the two .caf versions (plain and fade-in).
    nonisolated static func process(source: URL, id: String) async throws {
        try await Task.detached(priority: .userInitiated) {
            try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
            let input = try AVAudioFile(forReading: source)
            let format = input.processingFormat
            let frames = AVAudioFrameCount(min(Double(input.length), Self.maxSeconds * format.sampleRate))
            guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
                throw SoundError.unreadable
            }
            try input.read(into: buffer, frameCount: frames)
            try Self.write(buffer, to: Self.fileURL(id: id, fade: false))
            Self.applyFadeIn(buffer)
            try Self.write(buffer, to: Self.fileURL(id: id, fade: true))
        }.value
    }

    nonisolated private static func write(_ buffer: AVAudioPCMBuffer, to url: URL) throws {
        try? FileManager.default.removeItem(at: url)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: buffer.format.sampleRate,
            AVNumberOfChannelsKey: buffer.format.channelCount,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
        ]
        let file = try AVAudioFile(forWriting: url, settings: settings,
                                   commonFormat: buffer.format.commonFormat,
                                   interleaved: buffer.format.isInterleaved)
        try file.write(from: buffer)
    }

    nonisolated private static func applyGain(_ buffer: AVAudioPCMBuffer, _ gain: Float) {
        guard gain < 1, let channels = buffer.floatChannelData else { return }
        let count = Int(buffer.frameLength) * (buffer.format.isInterleaved ? Int(buffer.format.channelCount) : 1)
        let channelCount = buffer.format.isInterleaved ? 1 : Int(buffer.format.channelCount)
        for c in 0..<channelCount {
            for i in 0..<count { channels[c][i] *= gain }
        }
    }

    nonisolated private static func applyFadeIn(_ buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData else { return }
        let rate = buffer.format.sampleRate
        let length = Int(buffer.frameLength)
        let fade = min(fadeSeconds, Double(length) / rate * 0.7)
        let fadeFrames = max(1, Int(fade * rate))
        let stride = buffer.format.isInterleaved ? Int(buffer.format.channelCount) : 1
        let channelCount = buffer.format.isInterleaved ? 1 : Int(buffer.format.channelCount)
        for frame in 0..<min(length, fadeFrames) {
            let progress = Float(frame) / Float(fadeFrames)
            let gain = 0.06 + 0.94 * progress * progress
            for c in 0..<channelCount {
                for s in 0..<stride {
                    channels[c][frame * stride + s] *= gain
                }
            }
        }
    }
}
