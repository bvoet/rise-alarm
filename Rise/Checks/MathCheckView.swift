import SwiftUI

struct MathProblem {
    let text: String
    let answer: Int

    static func example(_ difficulty: MathDifficulty) -> String {
        switch difficulty {
        case .easy: return "37 + 25"
        case .medium: return "8 × 13 + 46"
        case .hard: return "17 × 23 + 214 × 6"
        }
    }

    static func make(_ difficulty: MathDifficulty) -> MathProblem {
        switch difficulty {
        case .easy:
            let a = Int.random(in: 12...59), b = Int.random(in: 11...39)
            return Bool.random() ? MathProblem(text: "\(a) + \(b)", answer: a + b)
                                 : MathProblem(text: "\(a + b) − \(b)", answer: a)
        case .medium:
            let a = Int.random(in: 6...14), b = Int.random(in: 6...14), c = Int.random(in: 11...89)
            return MathProblem(text: "\(a) × \(b) + \(c)", answer: a * b + c)
        case .hard:
            let a = Int.random(in: 12...29), b = Int.random(in: 12...29), c = Int.random(in: 101...299)
            let d = Int.random(in: 3...9)
            return MathProblem(text: "\(a) × \(b) + \(c) × \(d)", answer: a * b + c * d)
        }
    }
}

struct MathCheckView: View {
    let difficulty: MathDifficulty
    let count: Int
    var onSuccess: () -> Void

    @State private var problem: MathProblem
    @State private var solved = 0
    @State private var input = ""
    @State private var wrong = false
    @FocusState private var focused: Bool

    init(difficulty: MathDifficulty, count: Int, onSuccess: @escaping () -> Void) {
        self.difficulty = difficulty
        self.count = max(1, count)
        self.onSuccess = onSuccess
        _problem = State(initialValue: MathProblem.make(difficulty))
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { i in
                    Capsule()
                        .fill(i < solved ? AnyShapeStyle(Theme.sunrise) : AnyShapeStyle(Color.white.opacity(0.18)))
                        .frame(height: 6)
                }
            }
            .padding(.horizontal, 20)
            Text("Problem \(solved + 1) of \(count)")
                .font(.headline)
                .foregroundStyle(.white.opacity(0.7))

            Text(problem.text)
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .lineLimit(1)

            TextField("Answer", text: $input)
                .keyboardType(.numberPad)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .padding()
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.10)))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(wrong ? Color.red : Color.white.opacity(0.15), lineWidth: wrong ? 2 : 1))
                .focused($focused)
                .onSubmit(check)

            if wrong {
                Text("Not quite. Here's a new one.").foregroundStyle(Theme.coral)
            }

            Button("Submit", action: check)
                .buttonStyle(SunriseButtonStyle())
                .opacity(input.isEmpty ? 0.5 : 1)
                .disabled(input.isEmpty)
        }
        .padding()
        .onAppear { focused = true }
    }

    private func check() {
        guard let value = Int(input.trimmingCharacters(in: .whitespaces)) else { return }
        input = ""
        if value == problem.answer {
            wrong = false
            solved += 1
            if solved >= count {
                onSuccess()
            } else {
                problem = MathProblem.make(difficulty)
            }
        } else {
            wrong = true
            problem = MathProblem.make(difficulty)
        }
    }
}
