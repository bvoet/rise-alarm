import SwiftUI

struct PhotoCheckView: View {
    let item: AlarmItem
    var onSuccess: () -> Void
    var onFallback: () -> Void

    @State private var reference: UIImage?
    @State private var showCamera = false
    @State private var checking = false
    @State private var failures = 0
    @State private var message: String?

    var body: some View {
        VStack(spacing: 20) {
            Text("Take a photo of the same spot")
                .font(.system(size: 24, weight: .bold, design: .rounded))
            if let reference {
                Image(uiImage: reference)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.sunrise, lineWidth: 2))
            }
            if let message {
                Text(message)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.coral)
            }
            Button {
                showCamera = true
            } label: {
                Label(checking ? "Checking…" : "Open camera", systemImage: "camera.fill")
            }
            .buttonStyle(SunriseButtonStyle())
            .disabled(checking)

            if failures >= 3 {
                Button("Can't get a match? Solve 5 hard math problems instead", action: onFallback)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
            }
        }
        .padding()
        .onAppear { reference = PhotoStore.load(for: item.id) }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in evaluate(image) }.ignoresSafeArea()
        }
    }

    private func evaluate(_ photo: UIImage) {
        guard let reference else { onFallback(); return }
        checking = true
        Task {
            defer { checking = false }
            do {
                let result = try await PhotoMatcher.compare(photo, to: reference, strictness: item.photoStrictness)
                if result.isMatch {
                    onSuccess()
                } else {
                    failures += 1
                    message = "No match (\(result.similarity)% similar). Stand where you took the original and try again."
                }
            } catch {
                failures += 1
                message = "Couldn't read that photo. Try again."
            }
        }
    }
}
