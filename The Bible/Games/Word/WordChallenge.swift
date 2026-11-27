import Foundation

/// A Practice word sent to a friend to solve, carried in a link such as
/// `thebible://word?c=K7Q2M3X`. The code holds the word, whether it was played in Hard Mode,
/// and how the sender did, scrambled so a message preview doesn't show the answer. It isn't
/// secure, only spoiler-free.
///
/// The code holds the word itself rather than its place in the word list, so links keep
/// working when the list changes in a later version.
nonisolated struct WordChallenge: Hashable, Identifiable, Sendable {
    /// The answer, five uppercase letters.
    let word: String
    let hardMode: Bool
    /// How many guesses the sender took, or nil when it stumped them.
    let senderGuesses: Int?

    var id: String { code }

    init?(word: String, hardMode: Bool, senderGuesses: Int?) {
        let letters = Array(word.uppercased())
        guard letters.count == 5, letters.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
        if let senderGuesses, !(1...6).contains(senderGuesses) { return nil }
        self.word = String(letters)
        self.hardMode = hardMode
        self.senderGuesses = senderGuesses
    }

    // MARK: - Link

    static let host = "word"

    var url: URL {
        var components = URLComponents()
        components.scheme = "thebible"
        components.host = Self.host
        components.queryItems = [URLQueryItem(name: "c", value: code)]
        return components.url ?? URL(string: "thebible://\(Self.host)?c=\(code)")!
    }

    /// The challenge in a `thebible://word?c=…` link, or nil for any other link or a code
    /// that doesn't read back.
    init?(url: URL) {
        guard url.scheme?.lowercased() == "thebible",
              url.host?.lowercased() == Self.host,
              let code = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name.lowercased() == "c" })?.value else { return nil }
        self.init(code: code)
    }

    // MARK: - Code
    //
    // 29 bits: five letters (5 bits each), Hard Mode (1 bit), and the sender's guesses
    // (3 bits, 0 when unsolved). They're mixed so similar words get unrelated codes, a
    // 5-bit check catches mistyped codes, and the 34 bits are written as 7 Crockford
    // base-32 characters, which avoid look-alikes such as O and 0.

    private static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    private static let payloadBits: UInt64 = 29
    private static let mask: UInt64 = (1 << payloadBits) - 1
    private static let mixKey: UInt64 = 0x0B3C_2D1E & mask
    /// Odd, so multiplying by it can be undone modulo 2^29.
    private static let multiplier: UInt64 = 0x0A5A_4E35 & mask

    /// The multiplier's inverse modulo 2^29, by Newton's method.
    private static let inverseMultiplier: UInt64 = {
        var inverse = multiplier
        for _ in 0..<5 {
            inverse = (inverse &* (2 &- multiplier &* inverse)) & mask
        }
        return inverse
    }()

    var code: String {
        var payload: UInt64 = 0
        for (index, letter) in word.unicodeScalars.enumerated() {
            payload |= UInt64(letter.value - 65) << (5 * UInt64(index))
        }
        payload |= (hardMode ? 1 : 0) << 25
        payload |= UInt64(senderGuesses ?? 0) << 26

        let mixed = ((payload ^ Self.mixKey) &* Self.multiplier) & Self.mask
        let value = (mixed << 5) | Self.checksum(of: payload)

        var characters: [Character] = []
        for position in (0..<7).reversed() {
            characters.append(Self.alphabet[Int((value >> (5 * UInt64(position))) & 31)])
        }
        return String(characters)
    }

    init?(code: String) {
        let normalized = code.uppercased()
            .replacingOccurrences(of: "O", with: "0")
            .replacingOccurrences(of: "I", with: "1")
            .replacingOccurrences(of: "L", with: "1")
        guard normalized.count == 7 else { return nil }

        var value: UInt64 = 0
        for character in normalized {
            guard let digit = Self.alphabet.firstIndex(of: character) else { return nil }
            value = (value << 5) | UInt64(digit)
        }

        let mixed = (value >> 5) & Self.mask
        let payload = ((mixed &* Self.inverseMultiplier) & Self.mask) ^ Self.mixKey
        guard value & 31 == Self.checksum(of: payload) else { return nil }

        var letters = ""
        for index in 0..<5 {
            let letter = (payload >> (5 * UInt64(index))) & 31
            guard letter < 26, let scalar = Unicode.Scalar(UInt32(letter) + 65) else { return nil }
            letters.unicodeScalars.append(scalar)
        }
        let guesses = Int((payload >> 26) & 7)
        guard guesses <= 6 else { return nil }

        self.init(word: letters, hardMode: (payload >> 25) & 1 == 1, senderGuesses: guesses == 0 ? nil : guesses)
    }

    private static func checksum(of payload: UInt64) -> UInt64 {
        (payload ^ (payload >> 5) ^ (payload >> 11) ^ (payload >> 17) ^ (payload >> 23) &+ 7) & 31
    }

    // MARK: - Messages

    /// The invitation, before the App Store link. The answer never appears in it.
    var invitationText: String {
        let difficulty = hardMode ? String(localized: " in Hard Mode") : ""
        let challenge = if let senderGuesses {
            senderGuesses == 1
                ? String(localized: "I solved this WORD in 1 guess\(difficulty). Can you beat me?")
                : String(localized: "I solved this WORD in \(senderGuesses)/6\(difficulty). Can you beat me?")
        } else {
            String(localized: "This WORD stumped me\(difficulty). Can you solve it?")
        }
        return challenge
            + "\n\n" + String(localized: "Play it in The Bible app:") + "\n" + url.absoluteString
            + "\n\n" + String(localized: "Don’t have the app? Get it from the App Store, then tap the link above.")
    }
}
