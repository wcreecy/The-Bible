import SwiftUI

/// Next Question, or See Results on the last question, for the question games (Quiz, Trivia,
/// Who?, Countdown, and Book Order's quick rounds). Pencil menus use `title` and `systemImage`
/// so they match the button.
struct GameNextQuestionButton: View {
    let isLastQuestion: Bool
    /// The game's color, used for See Results.
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(Self.title(isLastQuestion: isLastQuestion), systemImage: Self.systemImage(isLastQuestion: isLastQuestion), action: action)
            .buttonStyle(GameProminentButtonStyle(tint: isLastQuestion ? tint : .accentColor))
    }

    static func title(isLastQuestion: Bool) -> LocalizedStringKey {
        isLastQuestion ? "See Results" : "Next Question"
    }

    static func systemImage(isLastQuestion: Bool) -> String {
        isLastQuestion ? "flag.checkered" : "arrow.right"
    }
}

extension View {
    /// Pins an action above the bottom safe area while keeping the underlying content scrollable.
    func pinnedGameActionButton<Content: View>(
        isShown: Bool,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if isShown {
                content()
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(.bar)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: isShown)
    }

    /// Pins the Next button to the bottom of the screen once a question is answered, so long
    /// questions and answers on iPhone never push it out of reach.
    func pinnedNextQuestionButton(
        isShown: Bool,
        isLastQuestion: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        pinnedGameActionButton(isShown: isShown) {
                GameNextQuestionButton(isLastQuestion: isLastQuestion, tint: tint, action: action)
        }
    }
}
