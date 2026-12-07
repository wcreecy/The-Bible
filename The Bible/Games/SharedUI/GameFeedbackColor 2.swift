import SwiftUI

/// The colors that tell a player whether an answer was right. Every game uses these rather
/// than green and red, so the color-blind setting in Settings > Games changes them everywhere.
///
/// Color-blind colors are blue for right and orange for wrong, a pair that stays distinct for
/// the common forms of color blindness. WORD's tiles keep their own orange and blue (see
/// `WordleKeyState`), because "in the word" isn't the same as "wrong".
enum GameFeedbackColor {
    static func correct(colorBlind: Bool) -> Color {
        colorBlind ? .blue : .green
    }

    static func wrong(colorBlind: Bool) -> Color {
        colorBlind ? .orange : .red
    }

    static func result(isCorrect: Bool, colorBlind: Bool) -> Color {
        isCorrect ? correct(colorBlind: colorBlind) : wrong(colorBlind: colorBlind)
    }
}

extension EnvironmentValues {
    /// The Games color-blind setting. ContentView sets it for the whole app from the saved
    /// setting; WORD also sets it from its own options while they're open.
    @Entry var gameColorBlindMode = false
}
