import SwiftUI

@main
struct RiseApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AlarmStore.shared
    @StateObject private var sounds = SoundLibrary.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(sounds)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: AlarmStore
    @EnvironmentObject private var sounds: SoundLibrary
    @Environment(\.scenePhase) private var scenePhase
    /// Only refreshed when something can change: a wake-up starting, a session update,
    /// or the app coming to the front. (Not on a timer, which redraws everything.)
    @State private var now = Date()

    var body: some View {
        Group {
            if let pending = store.pendingCheck(at: now) {
                WakeCheckView(item: pending).id(pending.id)
            } else if let waiting = store.pendingStillAwake(at: now),
                      let askAt = waiting.session.stillAwakeAt,
                      let deadline = waiting.session.stillAwakeDeadline {
                StillAwakeView(item: waiting.item, askAt: askAt, deadline: deadline)
            } else {
                AlarmListView()
            }
        }
        .task(id: store.nextWakeEvent(after: now)) {
            // Sleep until the next moment a wake-up screen should appear.
            guard let next = store.nextWakeEvent(after: now) else { return }
            try? await Task.sleep(for: .seconds(max(0, next.timeIntervalSinceNow) + 0.5))
            if !Task.isCancelled { now = Date() }
        }
        .onReceive(store.$sessions) { _ in now = Date() }
        .preferredColorScheme(.dark)
        .tint(Theme.coral)
        .task {
            await sounds.installBuiltInsIfNeeded()
            _ = await AlarmScheduler.requestAuthorization()
            await StillAwakeNotifier.requestAuthorization()
            await store.reconcile()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = Date()
                Task { await store.reconcile() }
            }
        }
        .alert("Something went wrong", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
