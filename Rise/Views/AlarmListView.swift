import SwiftUI

struct AlarmListView: View {
    @EnvironmentObject private var store: AlarmStore
    @State private var editing: AlarmItem?
    @State private var isNew = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.sortedAlarms) { item in
                    Button {
                        isNew = false
                        editing = item
                    } label: {
                        AlarmRow(item: item)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    let list = store.sortedAlarms
                    offsets.map { list[$0] }.forEach(store.delete)
                }
            }
            .overlay {
                if store.alarms.isEmpty {
                    ContentUnavailableView("No alarms", systemImage: "alarm",
                                           description: Text("Tap + to add your first alarm."))
                }
            }
            .navigationTitle("Rise")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isNew = true
                        editing = AlarmItem()
                    } label: {
                        Image(systemName: "plus")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink {
                        SoundPickerView(selection: .constant(nil), manageOnly: true)
                    } label: {
                        Image(systemName: "music.note.list")
                    }
                }
            }
            .sheet(item: $editing) { item in
                AlarmEditView(item: item, isNew: isNew)
            }
        }
    }
}

private struct AlarmRow: View {
    @EnvironmentObject private var store: AlarmStore
    let item: AlarmItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.timeString)
                    .font(.system(size: 44, weight: .light, design: .rounded))
                HStack(spacing: 6) {
                    Text(item.displayLabel)
                    Text("·")
                    Text(item.repeatSummary)
                    if item.check == .math { Image(systemName: "function") }
                    if item.check == .photo { Image(systemName: "camera") }
                    if item.gradualVolume { Image(systemName: "speaker.wave.1") }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .opacity(item.isEnabled ? 1 : 0.45)
            Spacer()
            Toggle("", isOn: Binding(
                get: { item.isEnabled },
                set: { value in Task { await store.setEnabled(item, value) } }
            ))
            .labelsHidden()
        }
        .contentShape(Rectangle())
    }
}
