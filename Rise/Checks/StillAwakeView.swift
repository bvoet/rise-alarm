import SwiftUI

/// Shown after the wake-up check while waiting for the "Still awake?" answer.
struct StillAwakeView: View {
    let item: AlarmItem
    let askAt: Date
    let deadline: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: now >= askAt ? "bell.badge.fill" : "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Theme.sunrise)
                    .shadow(color: Theme.coral.opacity(0.5), radius: 20)

                if now < askAt {
                    Text("Nice, you're up").font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("At \(askAt.formatted(date: .omitted, time: .shortened)) you'll get a \"Still awake?\" notification. Tap it within \(item.stillAwakeWindow) min, or \(item.displayLabel) rings again.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(countdown(to: askAt, from: now))
                        .font(.system(size: 44, weight: .light, design: .rounded))
                        .monospacedDigit()
                } else {
                    Text("Still awake?").font(.system(size: 34, weight: .bold, design: .rounded))
                    Text("Tap below before the alarm rings again.")
                        .foregroundStyle(.white.opacity(0.7))
                    Text(countdown(to: deadline, from: now))
                        .font(.system(size: 44, weight: .light, design: .rounded))
                        .monospacedDigit()
                    Button("I'm awake") {
                        Task { await RingCoordinator.confirmAwake(alarmID: item.id) }
                    }
                    .buttonStyle(SunriseButtonStyle())
                    .padding(.top, 8)
                }
                Spacer()
            }
            .padding(24)
            .foregroundStyle(.white)
        }
        .background(SkyBackground(dawn: true))
    }

    private func countdown(to date: Date, from now: Date) -> String {
        let seconds = max(0, Int(date.timeIntervalSince(now).rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
