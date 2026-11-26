import SwiftData
import SwiftUI

/// A verse shown with a word game's puzzle (Scramble, Hangman): as a clue with the answer
/// blanked out, or in full once the word is over.
struct GameVerse: Equatable {
    let text: String
    let reference: String
    let isClue: Bool
}

/// The source verse: a clue with the answer blanked out, or the whole verse once the word is over.
struct GameVerseCard: View {
    let verse: GameVerse

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Label(verse.isClue ? "Verse Clue" : "From the Verse", systemImage: verse.isClue ? "text.quote" : "book.pages")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)

                Spacer(minLength: 8)

                // Once the answer is in, the verse can be kept. A clue still hides the answer.
                // In the header line, so the verse keeps the card's full width; the negative
                // padding keeps a full-size tap target without making the line taller.
                if !verse.isClue {
                    GameVerseFavoriteButton(reference: verse.reference, shownText: verse.text)
                        .padding(.vertical, -12)
                        .padding(.trailing, -10)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(verse.text)
                    .font(.callout)
                    .fontDesign(.serif)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(verse.reference)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(verse.isClue ? "Verse clue" : "From the verse")
            // VoiceOver would read each blank as "underscore".
            .accessibilityValue("\(verse.text.replacing(/_+/, with: "blank")), \(verse.reference)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A heart that saves a game's verse to Favorites, or removes it. A short passage is saved
/// verse by verse, the way Favorites keeps it; a reference that names whole chapters, or
/// that can't be read, shows no heart.
struct GameVerseFavoriteButton: View {
    private let passage: PassageReference?
    /// The text the game showed, used when the Bible text can't be found.
    private let shownText: String?

    @Environment(\.modelContext) private var modelContext
    @Query private var favorites: [Favorite]
    @State private var persistenceFailure: PersistenceFailure?

    init(reference: String, shownText: String?) {
        let passage = PassageReferenceParser.firstPassage(in: reference)
        self.passage = passage
        self.shownText = shownText
        let book = passage?.bookName ?? ""
        let chapter = passage?.startChapter ?? 0
        _favorites = Query(filter: #Predicate<Favorite> {
            $0.bookName == book && $0.chapterNumber == chapter
        })
    }

    /// The verses the heart saves: one chapter, at most a short run.
    private var verseNumbers: [Int] {
        guard let passage, passage.isSingleChapter, let start = passage.startVerse else { return [] }
        let end = max(start, passage.endVerse ?? start)
        return Array(start...min(end, start + 9))
    }

    private var isFavorite: Bool {
        guard let passage, !verseNumbers.isEmpty else { return false }
        return verseNumbers.allSatisfy { number in
            !FavoriteVerses.matching(favorites, bookName: passage.bookName, chapterNumber: passage.startChapter, verseNumber: number).isEmpty
        }
    }

    var body: some View {
        if passage != nil, !verseNumbers.isEmpty {
            Button(action: toggle) {
                Image(systemName: isFavorite ? "heart.fill" : "heart")
                    .font(.title3)
                    .foregroundStyle(isFavorite ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
            .persistenceFailureAlert(failure: $persistenceFailure)
        }
    }

    private func toggle() {
        guard let passage else { return }
        let removing = isFavorite
        let current = favorites
        ModelContextPersistence.perform(
            in: modelContext,
            operation: {
                for number in verseNumbers {
                    let saved = !FavoriteVerses.matching(current, bookName: passage.bookName, chapterNumber: passage.startChapter, verseNumber: number).isEmpty
                    // Removing clears every verse; adding fills in only the ones not saved yet.
                    guard saved == removing else { continue }
                    try FavoriteVerses.toggle(
                        bookName: passage.bookName,
                        chapterNumber: passage.startChapter,
                        verseNumber: number,
                        verseText: text(ofVerse: number, in: passage),
                        favorites: current,
                        in: modelContext
                    )
                }
            },
            onSuccess: {
                if removing { Haptics.selection() } else { Haptics.success() }
            },
            onFailure: { persistenceFailure = $0 }
        )
    }

    private func text(ofVerse number: Int, in passage: PassageReference) -> String {
        let bibleText = BibleData.book(named: passage.bookName)?
            .chapters.first { $0.number == passage.startChapter }?
            .verses.first { $0.number == number }?
            .text
        if let bibleText, !bibleText.isEmpty { return bibleText }
        return verseNumbers.count == 1 ? (shownText ?? "") : ""
    }
}
