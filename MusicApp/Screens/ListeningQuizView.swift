import MusicCore
import SwiftUI

/// A round of the listening quiz, for `.sheet(item:)`.
struct QuizRound: Identifiable {
    let id = UUID()
    var questions: [QuizQuestion]
    var period: String
}

/// Your stats → Quiz: one question at a time about your own listening; a pick shows the answer
/// and the fact behind it, and the end shows the score to share or plays again.
struct ListeningQuizView: View {
    let round: QuizRound
    /// A fresh set of questions for Play again.
    let again: () -> [QuizQuestion]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int?
    @State private var score = 0

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if index < questions.count {
                    question(questions[index])
                } else if !questions.isEmpty {
                    result
                }
                Spacer()
            }
            .padding(20)
            .navigationTitle("Listening quiz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { if questions.isEmpty { questions = round.questions } }
        }
    }

    private func question(_ question: QuizQuestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Question \(index + 1) of \(questions.count)").font(.caption).foregroundStyle(.secondary)
            Text(question.prompt).font(.title3.bold())
            ForEach(Array(question.choices.enumerated()), id: \.offset) { choice, text in
                Button {
                    guard picked == nil else { return }
                    picked = choice
                    if choice == question.answer { score += 1 }
                } label: {
                    HStack {
                        Text(text).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        if let picked, choice == question.answer {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.appAccent)
                                .accessibilityLabel(picked == choice ? "Right" : "The answer")
                        } else if picked == choice {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red).accessibilityLabel("Wrong")
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
            if picked != nil {
                Text(question.fact).foregroundStyle(.secondary)
                Button(index + 1 < questions.count ? "Next" : "See score") {
                    picked = nil
                    index += 1
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appAccent)
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("\(score) of \(questions.count)").font(.largeTitle.bold().monospacedDigit())
            Text(score == questions.count ? "You know your listening." : "From the last \(round.period) of plays on this phone.")
                .foregroundStyle(.secondary)
            HStack(spacing: 12) {
                ShareLink("Share score", item: "I got \(score) of \(questions.count) on my listening quiz for the last \(round.period).")
                    .buttonStyle(.bordered)
                Button("Play again") {
                    let fresh = again()
                    guard !fresh.isEmpty else { return }
                    questions = fresh
                    index = 0
                    score = 0
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.appAccent)
            }
        }
    }
}
