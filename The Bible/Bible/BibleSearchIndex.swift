import Foundation

struct SearchResult: Identifiable, Hashable, Sendable {
    let bookIndex: Int
    let bookName: String
    let chapterNumber: Int
    let verseNumber: Int
    let verseText: String
    let isReferenceMatch: Bool

    var id: String {
        "\(bookIndex):\(chapterNumber):\(verseNumber)"
    }

    /// The translation leaves this verse out, so there is no text to show or save.
    var isOmitted: Bool { verseText.isEmpty }
}

/// A fixed-size set of verse positions. Combining sets is a bitwise AND and walking one
/// yields positions in ascending order, so no hashing or sorting is needed.
nonisolated struct EntryBitSet: Sendable {
    private var blocks: [UInt64]

    init(capacity: Int) {
        blocks = Array(repeating: 0, count: (capacity + 63) / 64)
    }

    var isEmpty: Bool { !blocks.contains { $0 != 0 } }

    mutating func insert(_ position: Int) {
        blocks[position >> 6] |= 1 << UInt64(position & 63)
    }

    mutating func formIntersection(_ other: EntryBitSet) {
        for index in blocks.indices {
            blocks[index] &= other.blocks[index]
        }
    }

    /// Calls `body` with each position in ascending order until it returns false.
    func forEachEntryID(_ body: (Int) -> Bool) {
        for (blockIndex, block) in blocks.enumerated() {
            var remaining = block
            while remaining != 0 {
                let position = (blockIndex << 6) + remaining.trailingZeroBitCount
                if !body(position) { return }
                remaining &= remaining - 1
            }
        }
    }
}

actor BibleSearchIndex {
    static let shared = BibleSearchIndex()

    private struct Entry: Sendable {
        let bookIndex: Int
        let bookName: String
        let chapterNumber: Int
        let verseNumber: Int
        let verseText: String
    }

    private struct Index: Sendable {
        let entries: [Entry]
        /// Each complete word points to its canonically ordered verse positions.
        let postingsByWord: [String: [Int]]
        /// Sorted once at build time so prefix queries can visit only matching terms.
        let sortedWords: [String]
    }

    private var index: Index?
    /// The translation `index` was built from; each translation words its verses differently.
    private var indexTranslation: BibleTranslation?
    private var indexBuild: (translation: BibleTranslation, task: Task<Index, Never>)?

    func search(
        tokens: [String],
        allowedBookIndices: Range<Int>?,
        maxResults: Int,
        translation: BibleTranslation = BibleRepository.shared.activeTranslation
    ) async -> [SearchResult] {
        let index = await indexedVerses(for: translation)
        let searchTokens = Array(Set(tokens)).sorted { $0.count > $1.count }
        guard let matches = matchingEntries(for: searchTokens, in: index) else { return [] }
        var results: [SearchResult] = []
        results.reserveCapacity(min(maxResults, 32))

        // Bits are visited in ascending entry order, which is canonical Bible order, so the
        // first page comes out already sorted and the scan stops as soon as it is full.
        matches.forEachEntryID { entryID in
            if Task.isCancelled { return false }
            let entry = index.entries[entryID]
            if let allowedBookIndices, !allowedBookIndices.contains(entry.bookIndex) {
                return true
            }
            append(entry, to: &results)
            return results.count < maxResults
        }
        return Task.isCancelled ? [] : results
    }

    private func append(_ entry: Entry, to results: inout [SearchResult]) {
        results.append(SearchResult(
            bookIndex: entry.bookIndex,
            bookName: entry.bookName,
            chapterNumber: entry.chapterNumber,
            verseNumber: entry.verseNumber,
            verseText: entry.verseText,
            isReferenceMatch: false
        ))
    }

    /// The verses containing a word that starts with every token, or nil when there are none.
    private func matchingEntries(for tokens: [String], in index: Index) -> EntryBitSet? {
        var matches: EntryBitSet?

        for token in tokens {
            guard let tokenMatches = entries(forPrefix: token, in: index) else { return nil }

            if var current = matches {
                current.formIntersection(tokenMatches)
                guard !current.isEmpty else { return nil }
                matches = current
            } else {
                matches = tokenMatches
            }
        }

        return matches
    }

    /// The verses containing a word that starts with `prefix`, or nil when there are none.
    private func entries(forPrefix prefix: String, in index: Index) -> EntryBitSet? {
        var matches = EntryBitSet(capacity: index.entries.count)
        var foundWord = false
        var wordIndex = lowerBound(of: prefix, in: index.sortedWords)

        while wordIndex < index.sortedWords.count {
            let word = index.sortedWords[wordIndex]
            guard word.hasPrefix(prefix) else { break }
            foundWord = true
            for entryID in index.postingsByWord[word, default: []] {
                matches.insert(entryID)
            }
            wordIndex += 1
        }
        return foundWord ? matches : nil
    }

    private func lowerBound(of value: String, in sortedWords: [String]) -> Int {
        var lower = 0
        var upper = sortedWords.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if sortedWords[middle] < value {
                lower = middle + 1
            } else {
                upper = middle
            }
        }
        return lower
    }

    /// Keeps only the last translation's index, so switching translations rebuilds it once.
    private func indexedVerses(for translation: BibleTranslation) async -> Index {
        if let index, indexTranslation == translation { return index }

        let task: Task<Index, Never>
        if let indexBuild, indexBuild.translation == translation {
            task = indexBuild.task
        } else {
            // Wait for the corpus rather than reading the synchronous snapshot, which is
            // empty during launch and would otherwise be cached as an empty index.
            let books = await BibleRepository.shared.loadAllBooks(for: translation)
            let newTask = Task.detached(priority: .userInitiated) {
                var entries: [Entry] = []
                var postingsByWord: [String: [Int]] = [:]

                for (bookIndex, book) in books.enumerated() {
                    for chapter in book.chapters {
                        // A verse the translation leaves out has nothing to find.
                        for verse in chapter.verses where !verse.isOmitted {
                            let entryID = entries.count
                            entries.append(Entry(
                                bookIndex: bookIndex,
                                bookName: book.name,
                                chapterNumber: chapter.number,
                                verseNumber: verse.number,
                                verseText: verse.text
                            ))
                            for word in Set(BibleSearchTokenizer.tokens(in: verse.text)) {
                                postingsByWord[word, default: []].append(entryID)
                            }
                        }
                    }
                }

                return Index(
                    entries: entries,
                    postingsByWord: postingsByWord,
                    sortedWords: postingsByWord.keys.sorted()
                )
            }
            indexBuild = (translation, newTask)
            task = newTask
        }

        let built = await AppPerformance.measure("BibleSearchIndexBuild") { await task.value }
        index = built
        indexTranslation = translation
        if indexBuild?.translation == translation { indexBuild = nil }
        return built
    }
}
