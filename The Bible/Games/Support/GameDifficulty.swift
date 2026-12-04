import SwiftUI

/// The three levels every game offers. Each game keeps its own difficulty type for the rules
/// that differ (time limits, hints, board sizes); `GameDifficultyOption` gives those types the
/// parts that are the same everywhere: titles, the lobby picker, stats, and saving.
nonisolated enum GameDifficulty: String, CaseIterable, Identifiable, Sendable {
    case easy
    case normal
    case hard

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .easy: "Easy"
        case .normal: "Normal"
        case .hard: "Hard"
        }
    }

    /// Reads a saved level, whatever its case. "medium" was Normal's name in earlier versions.
    init?(storedValue: String) {
        let value = storedValue.lowercased()
        self.init(rawValue: value == "medium" ? "normal" : value)
    }
}

extension GameDifficulty {
    /// The lobby's Easy/Normal/Hard picker.
    var experienceLevel: GameExperienceLevel {
        switch self {
        case .easy: .learn
        case .normal: .standard
        case .hard: .challenge
        }
    }

    init(experienceLevel: GameExperienceLevel) {
        self = switch experienceLevel {
        case .learn: .easy
        case .standard: .normal
        case .challenge: .hard
        }
    }

    var statsDifficulty: GameStats.Difficulty {
        switch self {
        case .easy: .easy
        case .normal: .normal
        case .hard: .hard
        }
    }
}

/// A game's own difficulty type. Adopting this gives it a title, the lobby picker mapping,
/// its stats level, and loading and saving under the game's settings key.
///
/// By default an option's level is read from its raw value ("easy", "Normal", …). A type whose
/// raw values aren't level names, or that has an extra option, implements `level` itself.
protocol GameDifficultyOption: RawRepresentable, CaseIterable where RawValue == String {
    /// The shared level this option plays at.
    var level: GameDifficulty { get }
}

extension GameDifficultyOption {
    var level: GameDifficulty {
        GameDifficulty(storedValue: rawValue) ?? .normal
    }

    /// The first option at a level.
    init(level: GameDifficulty) {
        self = Self.allCases.first { $0.level == level } ?? Self.allCases[Self.allCases.startIndex]
    }

    var title: LocalizedStringResource { level.title }

    var experienceLevel: GameExperienceLevel { level.experienceLevel }

    init(experienceLevel: GameExperienceLevel) {
        self.init(level: GameDifficulty(experienceLevel: experienceLevel))
    }

    var statsDifficulty: GameStats.Difficulty { level.statsDifficulty }

    /// The saved option, or `defaultValue` when nothing is saved. A value saved under an
    /// earlier name ("medium", "Normal") still reads as its level.
    static func stored(
        forKey key: String,
        default defaultValue: Self,
        in defaults: UserDefaults = .standard
    ) -> Self {
        guard let raw = defaults.string(forKey: key) else { return defaultValue }
        if let option = Self(rawValue: raw) { return option }
        return GameDifficulty(storedValue: raw).map(Self.init(level:)) ?? defaultValue
    }

    func save(forKey key: String, in defaults: UserDefaults = .standard) {
        defaults.set(rawValue, forKey: key)
    }
}
