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

    var body: some View {
        Group {
            if let pending = store.pendingCheck {
                WakeCheckView(item: pending).id(pending.id)
            } else if let waiting = store.pendingStillAwake,
                      let askAt = waiting.session.stillAwakeAt,
                      let deadline = waiting.session.stillAwakeDeadline {
                StillAwakeView(item: waiting.item, askAt: askAt, deadline: deadline)
            } else {
                AlarmListView()
            }
        }
        .task {
            await sounds.installBuiltInsIfNeeded()
            _ = await AlarmScheduler.requestAuthorization()
            await StillAwakeNotifier.requestAuthorization()
            await store.reconcile()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.reconcile() } }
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
