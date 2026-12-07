import SwiftUI
import UIKit

/// Continuation stays inside one vertical verse page, so it never adds a swipe target.
struct FocusVerseContinuation: View {
    let verse: FocusVerse
    let fontSize: CGFloat
    let availableSize: CGSize
    let italicizesSuppliedWords: Bool

    @State private var parts: [AttributedString] = []
    @State private var partIndex = 0

    private struct Configuration: Equatable {
        let text: String
        let fontSize: CGFloat
        let size: CGSize
        let italicizesSuppliedWords: Bool
    }

    var body: some View {
        let configuration = Configuration(
            text: verse.text,
            fontSize: fontSize,
            size: availableSize,
            italicizesSuppliedWords: italicizesSuppliedWords
        )
        VStack(spacing: 8) {
            HStack(spacing: parts.count > 1 ? 8 : 0) {
                if parts.count > 1 {
                    Button {
                        partIndex = max(0, partIndex - 1)
                    } label: {
                        Image(systemName: "arrow.left")
                            .frame(width: 44, height: 44)
                    }
                    .opacity(partIndex > 0 ? 1 : 0)
                    .disabled(partIndex == 0)
                    .accessibilityHidden(partIndex == 0)
                    .accessibilityLabel("Previous part of verse")
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: FocusContinuationButtonFrames.self,
                                value: partIndex > 0 ? [geometry.frame(in: .named("focusReading"))] : [])
                        }
                    }
                }

                if parts.indices.contains(partIndex) {
                    Text(parts[partIndex])
                        .font(.system(size: fontSize))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("\(verse.location.reference), \(String(parts[partIndex].characters))")
                }

                if parts.count > 1 {
                    Button {
                        partIndex = min(parts.count - 1, partIndex + 1)
                    } label: {
                        Image(systemName: "arrow.right")
                            .frame(width: 44, height: 44)
                    }
                    .opacity(partIndex < parts.count - 1 ? 1 : 0)
                    .disabled(partIndex == parts.count - 1)
                    .accessibilityHidden(partIndex == parts.count - 1)
                    .accessibilityLabel("Continue verse")
                    .background {
                        GeometryReader { geometry in
                            Color.clear.preference(key: FocusContinuationButtonFrames.self,
                                value: partIndex < parts.count - 1 ? [geometry.frame(in: .named("focusReading"))] : [])
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            if parts.count > 1 {
                Text("Part \(partIndex + 1) of \(parts.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onChange(of: configuration, initial: true) { _, _ in
            let attributedText = verse.attributedText(italicizingSuppliedWords: italicizesSuppliedWords)
            // First allow the entire width for an ordinary verse. Only overflow needs
            // space for the arrows and the continuation indicator.
            let fullSize = CGSize(width: availableSize.width, height: availableSize.height)
            let full = FocusVersePagination.parts(of: attributedText, fontSize: fontSize, size: fullSize)
            if full.count <= 1 {
                parts = full
            } else {
                let captionHeight = UIFont.preferredFont(forTextStyle: .caption1).lineHeight
                parts = FocusVersePagination.parts(
                    of: attributedText,
                    fontSize: fontSize,
                    size: CGSize(width: availableSize.width - 104, height: availableSize.height - captionHeight - 8)
                )
            }
            partIndex = 0
        }
        .onDisappear { partIndex = 0 }
    }
}

/// Lets the reader's simultaneous tap gesture exclude the continuation buttons.
struct FocusContinuationButtonFrames: PreferenceKey {
    static let defaultValue: [CGRect] = []

    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}

/// Measures with SwiftUI's own text layout, using the same font and wrapping as the page.
/// Each part retains its attributed ranges, including red letters and supplied-word italics.
@MainActor
enum FocusVersePagination {
    static func parts(of text: AttributedString, fontSize: CGFloat, size: CGSize) -> [AttributedString] {
        guard size.width > 0, size.height > 0 else { return [] }
        let plain = String(text.characters)
        guard !plain.isEmpty else { return [text] }
        let boundaries = Array(plain.indices) + [plain.endIndex]
        let host = UIHostingController(rootView: measuredText(text, fontSize: fontSize))

        func substring(_ start: Int, _ end: Int) -> AttributedString {
            let range = Range(boundaries[start]..<boundaries[end], in: text)
            return range.map { AttributedString(text[$0]) } ?? AttributedString(plain[boundaries[start]..<boundaries[end]])
        }

        func fits(_ candidate: AttributedString) -> Bool {
            host.rootView = measuredText(candidate, fontSize: fontSize)
            let measured = host.sizeThatFits(in: CGSize(width: size.width, height: .greatestFiniteMagnitude))
            return ceil(measured.height) <= floor(size.height)
        }

        var result: [AttributedString] = []
        var start = 0
        let end = boundaries.count - 1
        while start < end {
            var lower = start + 1
            var upper = end
            var best = start
            while lower <= upper {
                let middle = lower + (upper - lower) / 2
                if fits(substring(start, middle)) {
                    best = middle
                    lower = middle + 1
                } else {
                    upper = middle - 1
                }
            }
            // A tiny viewport must still make progress, without dropping a character.
            best = max(start + 1, best)
            if best < end, !plain[boundaries[best]].isWhitespace {
                let prefix = plain[boundaries[start]..<boundaries[best]]
                if let whitespace = prefix.lastIndex(where: { $0.isWhitespace }),
                   let wordBoundary = boundaries.firstIndex(of: plain.index(after: whitespace)),
                   wordBoundary > start {
                    best = wordBoundary
                }
            }
            result.append(substring(start, best))
            start = best
        }
        return result
    }

    private static func measuredText(_ text: AttributedString, fontSize: CGFloat) -> some View {
        Text(text)
            .font(.system(size: fontSize))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}
