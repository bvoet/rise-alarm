import SwiftUI
import AVFoundation

/// Full-screen check shown while an alarm is waiting for proof that you're awake.
struct WakeCheckView: View {
    let item: AlarmItem
    @State private var mathFallback = false
    @State private var player: AVAudioPlayer?

    private var usePhoto: Bool {
        item.check == .photo && item.hasPhotoReference && !mathFallback
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 56))
                    .foregroundStyle(Theme.sunrise)
                    .shadow(color: Theme.coral.opacity(0.6), radius: 24)
                    .padding(.top, 40)
                Text(item.displayLabel)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                Text("Prove you're awake. The alarm keeps ringing every \(AlarmScheduler.nagMinutes) minutes until you finish.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                if usePhoto {
                    PhotoCheckView(item: item, onSuccess: finish, onFallback: { mathFallback = true })
                } else {
                    MathCheckView(difficulty: mathFallback ? .hard : item.mathDifficulty,
                                  count: mathFallback ? 5 : item.mathProblemCount,
                                  onSuccess: finish)
                        .id(mathFallback)
                }
            }
        }
        .foregroundStyle(.white)
        .scrollDismissesKeyboard(.never)
        .background(SkyBackground(dawn: true))
        .onAppear(perform: startSound)
        .onDisappear(perform: stopSound)
    }

    private func finish() {
        stopSound()
        Task { await RingCoordinator.completeCheck(for: item) }
    }

    /// Keeps the alarm sound going quietly while you do the check.
    private func startSound() {
        let id = item.soundID ?? SoundLibrary.defaultSoundID
        let url = SoundLibrary.fileURL(id: id, fade: false)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.numberOfLoops = -1
        player?.volume = 0.35
        player?.play()
    }

    private func stopSound() {
        player?.stop()
        player = nil
    }
}
