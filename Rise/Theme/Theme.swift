import SwiftUI

enum Theme {
    static let peach = Color(red: 1.0, green: 0.62, blue: 0.32)
    static let coral = Color(red: 1.0, green: 0.38, blue: 0.45)
    static let lilac = Color(red: 0.72, green: 0.58, blue: 1.0)

    /// The warm sunrise gradient used for times, buttons and highlights.
    static let sunrise = LinearGradient(colors: [peach, coral], startPoint: .topLeading, endPoint: .bottomTrailing)

    static let nightColors = [
        Color(red: 0.05, green: 0.04, blue: 0.14),
        Color(red: 0.13, green: 0.08, blue: 0.27),
        Color(red: 0.30, green: 0.13, blue: 0.36),
    ]

    static let dawnColors = [
        Color(red: 0.12, green: 0.07, blue: 0.25),
        Color(red: 0.47, green: 0.18, blue: 0.40),
        Color(red: 0.93, green: 0.45, blue: 0.35),
    ]

    static let cardFill = Color.white.opacity(0.07)
    static let cardStroke = Color.white.opacity(0.10)
}

/// Night sky with a few stars and a warm glow at the horizon.
struct SkyBackground: View {
    var dawn = false

    var body: some View {
        ZStack {
            LinearGradient(colors: dawn ? Theme.dawnColors : Theme.nightColors, startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.peach.opacity(dawn ? 0.55 : 0.28), .clear],
                           center: .bottom, startRadius: 10, endRadius: 520)
            Canvas { context, size in
                for i in 0..<70 {
                    let x = fraction(Double(i) * 12.9898) * size.width
                    let y = fraction(Double(i) * 78.233) * size.height * 0.65
                    let r = 0.6 + fraction(Double(i) * 3.17) * 1.4
                    let alpha = 0.25 + fraction(Double(i) * 5.71) * 0.6
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                                 with: .color(.white.opacity(dawn ? alpha * 0.4 : alpha)))
                }
            }
        }
        .drawingGroup()
        .ignoresSafeArea()
    }

    private func fraction(_ seed: Double) -> Double {
        let v = sin(seed) * 43758.5453
        return v - floor(v)
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.cardFill))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Theme.cardStroke, lineWidth: 1))
    }
}

struct Chip: View {
    let text: String
    let systemImage: String
    var highlighted = false

    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(highlighted ? Color.black.opacity(0.8) : Color.white.opacity(0.85))
            .background(
                Capsule().fill(highlighted ? AnyShapeStyle(Theme.sunrise) : AnyShapeStyle(Color.white.opacity(0.10)))
            )
    }
}

/// Big rounded button with the sunrise gradient.
struct SunriseButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.bold())
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(Capsule().fill(Theme.sunrise))
            .shadow(color: Theme.coral.opacity(0.45), radius: 16, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

extension View {
    /// Applies the app's look to a Form or List.
    func themedForm(dawn: Bool = false) -> some View {
        scrollContentBackground(.hidden)
            .background(SkyBackground(dawn: dawn))
    }
}
