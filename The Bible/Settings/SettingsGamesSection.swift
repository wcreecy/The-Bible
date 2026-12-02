import SwiftUI

/// The Games row on the Settings page. Each option here is also offered inside its game;
/// both places use the same saved setting.
struct SettingsGamesLinksSection: View {
    @AppStorage(AppStorageKey.gameColorBlindMode) private var colorBlindMode = false
    @AppStorage(AppStorageKey.wordleHardModeEnabled) private var wordHardMode = false

    var body: some View {
        Section("Games") {
            NavigationLink {
                SettingsGamesDetailView()
            } label: {
                SettingsNavigationRow(
                    title: "Games",
                    subtitle: summary,
                    systemImage: "gamecontroller"
                )
            }
        }
    }

    private var summary: LocalizedStringResource {
        switch (colorBlindMode, wordHardMode) {
        case (true, true): "Color-blind colors · WORD Hard Mode"
        case (true, false): "Color-blind colors"
        case (false, true): "WORD Hard Mode"
        case (false, false): "Colors, keyboard, and WORD"
        }
    }
}

struct SettingsGamesDetailView: View {
    var body: some View {
        SettingsDetailForm(title: "Games") {
            SettingsGamesSection()
        }
    }
}

struct SettingsGamesSection: View {
    @AppStorage(AppStorageKey.gameColorBlindMode) private var colorBlindMode = false
    @AppStorage(AppStorageKey.gameKeyboardUsesABCLayout) private var usesABCLayout = false
    @AppStorage(AppStorageKey.wordleHardModeEnabled) private var wordHardMode = false

    var body: some View {
        Section {
            Toggle(isOn: $colorBlindMode) {
                SettingsNavigationRow(
                    title: "Color-Blind Colors",
                    subtitle: "Blue for right and orange for wrong, instead of green and red",
                    systemImage: "eye"
                )
            }
            .accessibilityIdentifier("gameColorBlindModeToggle")

            Picker(selection: $usesABCLayout) {
                Text("QWERTY").tag(false)
                Text("A–Z").tag(true)
            } label: {
                SettingsNavigationRow(
                    title: "Keyboard Layout",
                    subtitle: "For WORD, Hangman, and Crossword",
                    systemImage: "keyboard"
                )
            }
            .accessibilityIdentifier("gameKeyboardLayoutPicker")
        } header: {
            Text("All Games")
        } footer: {
            Text("In WORD, color-blind colors are orange for the right spot and blue for a letter in the word.")
        }

        Section {
            Toggle(isOn: $wordHardMode) {
                SettingsNavigationRow(
                    title: "Hard Mode",
                    subtitle: "Reuse confirmed letters in every guess",
                    systemImage: "flame"
                )
            }
            .accessibilityIdentifier("wordHardModeToggle")
        } header: {
            Text("WORD")
        } footer: {
            Text("Applies the next time you open WORD. You can also change it on WORD's start screen.")
        }
    }
}

#Preview {
    NavigationStack { SettingsGamesDetailView() }
}
