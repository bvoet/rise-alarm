import SwiftUI
import UniformTypeIdentifiers

struct SoundPickerView: View {
    @EnvironmentObject private var library: SoundLibrary
    @Binding var selection: String?
    var fade = false
    var volume = 1.0
    var manageOnly = false

    @State private var importing = false
    @State private var working = false
    @State private var error: String?

    var body: some View {
        List {
          Group {
            if !manageOnly {
                row(id: nil, name: "iOS default")
            }
            Section("Built in") {
                ForEach(library.sounds.filter(\.isBuiltIn)) { row(id: $0.id, name: $0.name) }
            }
            Section {
                ForEach(library.sounds.filter { !$0.isBuiltIn }) { row(id: $0.id, name: $0.name) }
                    .onDelete { offsets in
                        let custom = library.sounds.filter { !$0.isBuiltIn }
                        for i in offsets {
                            if selection == custom[i].id { selection = SoundLibrary.defaultSoundID }
                            library.delete(custom[i])
                        }
                    }
                Button {
                    importing = true
                } label: {
                    Label(working ? "Importing…" : "Import from Files…", systemImage: "square.and.arrow.down")
                }
                .disabled(working)
            } header: {
                Text("Your sounds")
            } footer: {
                Text("Pick any MP3, M4A or WAV from the Files app. The first \(Int(SoundLibrary.maxSeconds)) seconds are used, and the sound repeats while the alarm rings.")
            }
            if let error {
                Text(error).foregroundStyle(.red)
            }
          }
          .listRowBackground(Color.white.opacity(0.08))
        }
        .themedForm()
        .navigationTitle("Sounds")
        .onDisappear { library.stopPreview() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            guard case .success(let url) = result else { return }
            working = true
            error = nil
            Task {
                do {
                    let sound = try await library.importSound(from: url)
                    if !manageOnly { selection = sound.id }
                } catch {
                    self.error = error.localizedDescription
                }
                working = false
            }
        }
    }

    private func row(id: String?, name: String) -> some View {
        Button {
            if !manageOnly { selection = id }
            library.preview(id: id, fade: fade, volume: volume)
        } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if !manageOnly && selection == id {
                    Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                } else {
                    Image(systemName: "play.circle").foregroundStyle(.secondary)
                }
            }
        }
    }
}
