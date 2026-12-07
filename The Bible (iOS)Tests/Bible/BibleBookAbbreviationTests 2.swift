import Testing
@testable import Bible

@MainActor
struct BibleBookAbbreviationTests {
    @Test
    func everyBookHasAShortForm() {
        for book in BibleData.books {
            #expect(BibleBookAbbreviation.abbreviations[book.name] != nil, "\(book.name) has no short form")
        }
    }

    @Test
    func shortFormsAreDistinct() {
        let shortForms = BibleData.books.map { BibleBookAbbreviation.short(for: $0.name) }
        #expect(Set(shortForms).count == shortForms.count)
    }

    @Test
    func shortFormsNeverGetLonger() {
        for book in BibleData.books {
            #expect(BibleBookAbbreviation.short(for: book.name).count <= book.name.count)
        }
    }
}
