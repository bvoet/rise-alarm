import SwiftUI

struct AlarmListView: View {
    @EnvironmentObject private var store: AlarmStore
    @State private var editing: AlarmItem?
    @State private var isNew = false

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                SkyBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Header()
                            .padding(.top, 8)
                            .padding(.bottom, 10)

                        if store.alarms.isEmpty {
                            EmptyState()
                        }

                        ForEach(store.sortedAlarms) { item in
                            AlarmCard(item: item)
                                .onTapGesture {
                                    isNew = false
                                    editing = item
                                }
                                .contextMenu { menu(for: item) }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 130)
                }

                addButton
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        SoundPickerView(selection: .constant(nil), manageOnly: true)
                    } label: {
                        Image(systemName: "music.note")
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .sheet(item: $editing) { item in
                AlarmEditView(item: item, isNew: isNew)
            }
        }
    }

    private var addButton: some View {
        Button {
            isNew = true
            editing = AlarmItem()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.sunrise))
                .shadow(color: Theme.coral.opacity(0.55), radius: 20, y: 8)
        }
        .padding(.bottom, 28)
        .accessibilityLabel("New alarm")
    }

    @ViewBuilder
    private func menu(for item: AlarmItem) -> some View {
        if item.isRepeating {
            if item.activeSkipDate != nil {
                Button {
                    Task { await store.cancelSkip(item) }
                } label: {
                    Label("Don't skip", systemImage: "arrow.uturn.backward")
                }
            } else if let next = item.nextFireDate(honoringSkip: false) {
                Button {
                    Task { await store.skipNext(item) }
                } label: {
                    Label("Skip \(next.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))",
                          systemImage: "forward.end")
                }
            }
        }
        Button(role: .destructive) {
            store.delete(item)
        } label: {
            Label("Delete", systemImage: "trash")
        }
    }
}

private struct Header: View {
    @EnvironmentObject private var store: AlarmStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 6) {
                Text(greeting(for: context.date))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.peach)
                    .textCase(.uppercase)
                    .tracking(1.2)
                Text("Rise")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if let next = store.nextRing {
                    HStack(spacing: 6) {
                        Image(systemName: "alarm.fill")
                        Text("Next alarm \(relative(next.date, from: context.date))")
                        Text("·").foregroundStyle(.white.opacity(0.4))
                        Text(next.date.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                } else {
                    Text("No alarms on")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
    }

    private func greeting(for date: Date) -> String {
        switch Calendar.current.component(.hour, from: date) {
        case 5..<12: return "Good morning"
        case 12..<18: return "Good afternoon"
        case 18..<23: return "Good evening"
        default: return "Good night"
        }
    }

    private func relative(_ date: Date, from now: Date) -> String {
        let minutes = max(1, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "in \(m) min" }
        if h >= 24 { return "in \(h / 24) d \(h % 24) h" }
        return m == 0 ? "in \(h) h" : "in \(h) h \(m) min"
    }
}

private struct EmptyState: View {
    var body: some View {
        Card {
            VStack(spacing: 12) {
                Image(systemName: "sun.horizon.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.sunrise)
                Text("No alarms yet")
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                Text("Tap + to set your first one.")
                    .foregroundStyle(.white.opacity(0.65))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
    }
}

private struct AlarmCard: View {
    @EnvironmentObject private var store: AlarmStore
    let item: AlarmItem

    var body: some View {
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(item.timeString)
                        .font(.system(size: 50, weight: .semibold, design: .rounded))
                        .foregroundStyle(item.isEnabled ? AnyShapeStyle(Theme.sunrise) : AnyShapeStyle(Color.white.opacity(0.35)))
                        .monospacedDigit()

                    Text(item.displayLabel)
                        .font(.headline)
                        .foregroundStyle(.white.opacity(item.isEnabled ? 0.92 : 0.45))

                    DayDots(selected: item.weekdays, enabled: item.isEnabled)

                    chips
                }
                Spacer(minLength: 8)
                Toggle("", isOn: Binding(
                    get: { item.isEnabled },
                    set: { value in Task { await store.setEnabled(item, value) } }
                ))
                .labelsHidden()
                .tint(Theme.coral)
                .padding(.top, 14)
            }
        }
        .opacity(item.isEnabled ? 1 : 0.75)
        .contentShape(Rectangle())
    }

    private var chips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipList }
            VStack(alignment: .leading, spacing: 6) { chipList }
        }
    }

    @ViewBuilder private var chipList: some View {
        if let skip = item.activeSkipDate, item.isEnabled {
            Chip(text: "Skipping \(skip.formatted(.dateTime.weekday(.abbreviated).day()))",
                 systemImage: "forward.end.fill", highlighted: true)
        }
        switch item.check {
        case .math: Chip(text: "Math", systemImage: "function")
        case .photo: Chip(text: "Photo", systemImage: "camera.fill")
        case .none: EmptyView()
        }
        if item.maxSnoozes > 0 {
            Chip(text: "\(item.maxSnoozes)× \(item.snoozeMinutes)m", systemImage: "zzz")
        }
        if item.soundID != nil && (item.gradualVolume || item.volume < 0.99) {
            Chip(text: "\(Int((item.volume * 100).rounded()))%",
                 systemImage: item.gradualVolume ? "speaker.wave.1.fill" : "speaker.fill")
        }
    }
}

/// Seven small circles, filled for the days the alarm repeats.
private struct DayDots: View {
    let selected: [Int]
    let enabled: Bool

    var body: some View {
        HStack(spacing: 5) {
            if selected.isEmpty {
                Text("Once")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.6))
            } else {
                ForEach(Weekday.ordered, id: \.self) { day in
                    let on = selected.contains(day)
                    Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .frame(width: 22, height: 22)
                        .foregroundStyle(on ? Color.black.opacity(0.75) : Color.white.opacity(0.45))
                        .background(Circle().fill(on && enabled ? AnyShapeStyle(Theme.sunrise)
                                                  : AnyShapeStyle(Color.white.opacity(on ? 0.35 : 0.08))))
                }
            }
        }
    }
}
