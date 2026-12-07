import SwiftUI
import Testing
import UIKit
@testable import Bible

@MainActor
struct FocusVersePaginationTests {
    @Test func aShortVerseStaysOnOnePage() {
        let text = AttributedString("Jesus wept.")
        #expect(FocusVersePagination.parts(of: text, fontSize: 24, size: CGSize(width: 260, height: 400)) == [text])
    }

    @Test func aLongVerseKeepsEveryCharacterAndItsFormatting() {
        let plain = String(repeating: "For God so loved the world, ", count: 24)
        var text = AttributedString(plain)
        text.foregroundColor = .red
        text.inlinePresentationIntent = .emphasized
        let size = CGSize(width: 220, height: 220)
        let parts = FocusVersePagination.parts(of: text, fontSize: 28, size: size)
        #expect(parts.count > 2)
        var joined = AttributedString()
        for part in parts {
            joined.append(part)
            let host = UIHostingController(rootView: Text(part)
                .font(.system(size: 28))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true))
            let measured = host.sizeThatFits(in: CGSize(width: size.width, height: .greatestFiniteMagnitude))
            #expect(ceil(measured.height) <= size.height)
        }
        #expect(joined == text)
        // Normal words are kept whole at the page boundary.
        #expect(parts.dropLast().allSatisfy { String($0.characters).last?.isWhitespace == true })
    }

    @Test func resizingRecalculatesHowManyPartsAreNeeded() {
        let text = AttributedString(String(repeating: "The heavens declare the glory of God. ", count: 12))
        let compact = FocusVersePagination.parts(of: text, fontSize: 28, size: CGSize(width: 200, height: 200))
        let large = FocusVersePagination.parts(of: text, fontSize: 28, size: CGSize(width: 600, height: 700))
        #expect(compact.count > large.count)
        #expect(large.count == 1)
    }

    @Test func anUnbrokenWordNeverLosesUnicodeCharacters() {
        let text = AttributedString(String(repeating: "é👨‍👩‍👧‍👦", count: 50))
        let parts = FocusVersePagination.parts(of: text, fontSize: 24, size: CGSize(width: 100, height: 100))
        #expect(parts.count > 1)
        #expect(parts.map { String($0.characters) }.joined() == String(text.characters))
    }
}
