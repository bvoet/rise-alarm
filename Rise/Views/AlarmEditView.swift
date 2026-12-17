import SwiftUI

struct AlarmEditView: View {
    @EnvironmentObject private var store: AlarmStore
    @EnvironmentObject private var sounds: SoundLibrary
    @Environment(\.dismiss) private var dismiss

    @State private var item: AlarmItem
    let isNew: Bool

    @State private var referencePhoto: UIImage?
    @State private var showReferenceCamera = false
    @State private var showTestCamera = false
    @State private var testResult: String?
    @State private var saving = false

    init(item: AlarmItem, isNew: Bool) {
        _item = State(initialValue: item)
        self.isNew = isNew
    }

    private var timeBinding: Binding<Date> {
        Binding(
            get: { Calendar.current.date(bySettingHour: item.hour, minute: item.minute, second: 0, of: Date()) ?? Date() },
            set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                item.hour = parts.hour ?? 7
                item.minute = parts.minute ?? 0
            }
        )
    }

    private var canSave: Bool {
        item.check != .photo || referencePhoto != nil
    }

    var body: some View {
        NavigationStack {
            Form {
              Group {
                Section {
                    DatePicker("Time", selection: timeBinding, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                    TextField("Label", text: $item.label)
                }

                Section("Repeat") {
                    WeekdayPicker(selection: $item.weekdays)
                }

                if item.isRepeating, let next = item.nextFireDate(honoringSkip: false) {
                    let shown = item.activeSkipDate ?? next
                    Section {
                        Toggle(isOn: Binding(
                            get: { item.activeSkipDate != nil },
                            set: { on in item.skipDate = on ? Calendar.current.startOfDay(for: next) : nil }
                        )) {
                            Label("Skip \(shown.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))",
                                  systemImage: "forward.end.fill")
                        }
                    } footer: {
                        Text("Skips just that one day, for a holiday or a day off. The alarm keeps repeating after.")
                    }
                }

                Section {
                    NavigationLink {
                        SoundPickerView(selection: $item.soundID, fade: item.gradualVolume, volume: item.volume)
                    } label: {
                        LabeledContent("Sound", value: sounds.name(for: item.soundID))
                    }
                    Toggle("Gradually louder", isOn: $item.gradualVolume)
                        .disabled(item.soundID == nil)
                    VStack(alignment: .leading) {
                        Text("Max volume: \(Int((item.volume * 100).rounded()))%")
                        HStack {
                            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
                            Slider(value: $item.volume, in: 0.1...1, step: 0.05, onEditingChanged: { editing in
                                if !editing { sounds.preview(id: item.soundID, fade: false, volume: item.volume) }
                            })
                            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
                        }
                    }
                    .disabled(item.soundID == nil)
                } header: {
                    Text("Sound")
                } footer: {
                    Text(item.soundID == nil
                         ? "Gradual and max volume need one of Rise's sounds or your own, not the iOS default."
                         : "Max volume is relative to your phone's ringer volume: it can make the alarm quieter, not louder.\(item.gradualVolume ? " With gradually louder on, it reaches max after about 20 seconds." : "")")
                }

                Section("Snooze") {
                    Stepper(item.maxSnoozes == 0 ? "No snoozing" : "Max snoozes: \(item.maxSnoozes)",
                            value: $item.maxSnoozes, in: 0...10)
                    if item.maxSnoozes > 0 {
                        Stepper("Snooze length: \(item.snoozeMinutes) min", value: $item.snoozeMinutes, in: 1...30)
                    }
                }

                Section {
                    Picker("Wake-up check", selection: $item.check) {
                        ForEach(WakeCheckType.allCases) { Text($0.title).tag($0) }
                    }
                    switch item.check {
                    case .none:
                        EmptyView()
                    case .math:
                        Picker("Difficulty", selection: $item.mathDifficulty) {
                            ForEach(MathDifficulty.allCases) { Text($0.title).tag($0) }
                        }
                        Stepper("Problems: \(item.mathProblemCount)", value: $item.mathProblemCount, in: 1...10)
                        Text("Example: \(MathProblem.make(item.mathDifficulty).text)")
                            .foregroundStyle(.secondary)
                    case .photo:
                        photoSection
                    }
                } header: {
                    Text("Wake-up check")
                } footer: {
                    if item.check != .none {
                        Text("Pressing Stop doesn't end the alarm: it rings again every \(AlarmScheduler.nagMinutes) minutes until you finish the check in Rise.")
                    }
                }

                if item.check != .none {
                    Section {
                        Toggle("Ask \"Still awake?\"", isOn: $item.stillAwakeCheck)
                        if item.stillAwakeCheck {
                            Stepper("Ask after: \(item.stillAwakeDelay) min", value: $item.stillAwakeDelay, in: 1...15)
                            Stepper("Time to answer: \(item.stillAwakeWindow) min", value: $item.stillAwakeWindow, in: 1...5)
                        }
                    } header: {
                        Text("Still awake?")
                    } footer: {
                        if item.stillAwakeCheck {
                            Text("\(item.stillAwakeDelay) min after the check you get a notification. Tap it within \(item.stillAwakeWindow) min, or the alarm rings again and you redo the check.")
                        }
                    }
                }

                if !isNew {
                    Section {
                        Button("Delete alarm", role: .destructive) {
                            store.delete(item)
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
              }
              .listRowBackground(Color.white.opacity(0.08))
            }
            .themedForm()
            .tint(Theme.coral)
            .navigationTitle(isNew ? "New alarm" : "Edit alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave || saving)
                }
            }
            .onAppear { referencePhoto = item.hasPhotoReference ? PhotoStore.load(for: item.id) : nil }
            .onDisappear { sounds.stopPreview() }
            .fullScreenCover(isPresented: $showReferenceCamera) {
                CameraPicker { referencePhoto = $0; testResult = nil }.ignoresSafeArea()
            }
            .fullScreenCover(isPresented: $showTestCamera) {
                CameraPicker { runTest($0) }.ignoresSafeArea()
            }
        }
    }

    @ViewBuilder private var photoSection: some View {
        if let referencePhoto {
            Image(uiImage: referencePhoto)
                .resizable().scaledToFit()
                .frame(maxHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            Text("Take a photo of something away from your bed, like the bathroom sink or the coffee machine. To stop the alarm you'll have to go there and photograph it again.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        Button(referencePhoto == nil ? "Take reference photo" : "Retake reference photo") {
            showReferenceCamera = true
        }
        VStack(alignment: .leading) {
            Text("Strictness")
            Slider(value: $item.photoStrictness, in: 0...1) {
                Text("Strictness")
            } minimumValueLabel: {
                Text("Easy").font(.caption)
            } maximumValueLabel: {
                Text("Strict").font(.caption)
            }
        }
        if referencePhoto != nil {
            Button("Test the match now") { showTestCamera = true }
            if let testResult {
                Text(testResult).font(.footnote)
            }
        }
    }

    private func runTest(_ photo: UIImage) {
        guard let referencePhoto else { return }
        testResult = "Checking…"
        Task {
            if let result = try? await PhotoMatcher.compare(photo, to: referencePhoto, strictness: item.photoStrictness) {
                testResult = result.isMatch
                    ? "✅ Match (\(result.similarity)% similar). This would stop the alarm."
                    : "❌ No match (\(result.similarity)% similar). Lower the strictness or retake the reference."
            } else {
                testResult = "Couldn't read that photo."
            }
        }
    }

    private func save() {
        saving = true
        if item.check == .photo, let referencePhoto {
            try? PhotoStore.save(referencePhoto, for: item.id)
            item.hasPhotoReference = true
        }
        var toSave = item
        toSave.isEnabled = true
        Task {
            await store.save(toSave)
            dismiss()
        }
    }
}

private struct WeekdayPicker: View {
    @Binding var selection: [Int]

    var body: some View {
        HStack {
            ForEach(Weekday.ordered, id: \.self) { day in
                let on = selection.contains(day)
                Button {
                    if on { selection.removeAll { $0 == day } } else { selection.append(day) }
                } label: {
                    Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(on ? AnyShapeStyle(Theme.sunrise) : AnyShapeStyle(Color.white.opacity(0.10))))
                        .foregroundStyle(on ? Color.black.opacity(0.8) : Color.white.opacity(0.8))
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
            }
        }
    }
}
