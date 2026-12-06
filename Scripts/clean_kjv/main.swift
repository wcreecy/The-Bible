// Pre-cleans the Bible text the app bundles, so it doesn't clean every verse at launch.
//
// Reads the raw source (`The Bible (iOS)Tests/TranslationSources/kjv.json`, which the other scripts edit) and writes
// `The Bible/KJVText.json`. Run from the repo root after changing kjv.json:
//
//   swiftc -O "The Bible/Bible/KJVTextCleaner.swift" Scripts/clean_kjv/main.swift -o /tmp/clean_kjv && /tmp/clean_kjv
//
// Output: the same books as the source, with each verse as `[text]`, or as
// `[text, [redLetterStart, end, …], [suppliedStart, end, …]]` when it has marked words.
// A letter's KJV subscription («…» after its last verse) moves to the book's `subscription`.
// Offsets are UTF-16, as `KJVTextCleaner` produces them. `KJVTextBundleTests` fails if
// the bundled file doesn't match a fresh run of this script.

import Foundation

struct SourceBook: Decodable {
    let abbrev: String
    let name: String?
    let chapters: [[String]]
}

let arguments = CommandLine.arguments.dropFirst()
let inputURL = URL(fileURLWithPath: arguments.first ?? "The Bible (iOS)Tests/TranslationSources/kjv.json")
let outputURL = URL(fileURLWithPath: arguments.dropFirst().first ?? "The Bible/KJVText.json")

func flattened(_ ranges: [Range<Int>]) -> [Int] {
    ranges.flatMap { [$0.lowerBound, $0.upperBound] }
}

struct MisplacedSubscription: Error, CustomStringConvertible {
    let book: String
    let chapter: Int
    let verse: Int
    var description: String {
        "\(book) \(chapter):\(verse) has a subscription («…») but isn't the book's last verse."
    }
}

do {
    let books = try JSONDecoder().decode([SourceBook].self, from: Data(contentsOf: inputURL))
    var subscriptionCount = 0
    let output: [[String: Any]] = try books.map { book in
        var subscription: String?
        let chapters = try book.chapters.enumerated().map { chapterIndex, verses in
            try verses.enumerated().map { verseIndex, raw -> [Any] in
                let cleaned = KJVTextCleaner.clean(raw)
                if let note = cleaned.subscription {
                    // Shown after the book's end, so it can only come from the last verse.
                    guard chapterIndex == book.chapters.count - 1, verseIndex == verses.count - 1 else {
                        throw MisplacedSubscription(book: book.name ?? book.abbrev, chapter: chapterIndex + 1, verse: verseIndex + 1)
                    }
                    subscription = note
                    subscriptionCount += 1
                }
                if cleaned.redLetterRanges.isEmpty && cleaned.suppliedWordRanges.isEmpty {
                    return [cleaned.text]
                }
                return [cleaned.text, flattened(cleaned.redLetterRanges), flattened(cleaned.suppliedWordRanges)]
            }
        }
        var entry: [String: Any] = ["abbrev": book.abbrev, "chapters": chapters]
        if let name = book.name { entry["name"] = name }
        if let subscription { entry["subscription"] = subscription }
        return entry
    }
    let data = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys, .withoutEscapingSlashes])
    try data.write(to: outputURL, options: .atomic)
    let verseCount = books.reduce(0) { $0 + $1.chapters.reduce(0) { $0 + $1.count } }
    print("Wrote \(verseCount) verses and \(subscriptionCount) subscriptions from \(books.count) books to \(outputURL.path) (\(data.count) bytes).")
} catch {
    FileHandle.standardError.write(Data("clean_kjv failed: \(error)\n".utf8))
    exit(1)
}
