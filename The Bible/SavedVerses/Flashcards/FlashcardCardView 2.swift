import SwiftUI

/// Everything one card shows, worked out once per card by `FlashcardPracticeView`.
struct FlashcardContent: Equatable {
    let mode: FlashcardMode
    let reference: String
    let bookName: String
    let chapterNumber: Int
    let translation: String
    let verseWords: [String]
    let hiddenWordIndices: [Int]
    let stage: FlashcardScheduler.Stage
    var hintsUsed = 0
    /// Set once a typed verse has been checked.
    var verseCheck: FlashcardText.VerseCheck?
    /// Set once a typed reference has been checked.
    var typedReference: String?
    var referenceWasCorrect = false

    var verse: String { verseWords.joined(separator: " ") }

    /// Blanks the hints have filled in, in reading order.
    /// Blanks filled in so far, by word index.
    var revealedBlanks: Set<Int> = []

    /// The first blank still empty, in reading order: the one a hint fills.
    var nextBlank: Int? { hiddenWordIndices.first { !revealedBlanks.contains($0) } }

    var hintLimit: Int {
        FlashcardText.hintLimit(mode: mode, verseWords: verseWords, hiddenCount: hiddenWordIndices.count)
    }

    /// What VoiceOver reads for the front: blanks are read as "blank", not drawn shapes.
    var spokenPrompt: String {
        switch mode {
        case .verse, .mixed:
            reference
        case .reference:
            verse
        case .blanks:
            verseWords.enumerated()
                .map { hiddenWordIndices.contains($0) && !revealedBlanks.contains($0) ? String(localized: "blank") : $1 }
                .joined(separator: " ") + ", \(reference)"
        case .firstLetters:
            verseWords.enumerated()
                .map { $0 < hintsUsed ? $1 : FlashcardText.firstLetter(of: $1) }
                .joined(separator: " ") + ", \(reference)"
        }
    }

    var spokenAnswer: String {
        mode.answerIsVerse ? "\(verse), \(reference)" : reference
    }
}

/// A card that turns over like a real one: the front shows until the card is edge-on, then the
/// back. A crossfade replaces the turn when Reduce Motion is on.
struct FlashcardCardView: View {
    let content: FlashcardContent
    let isShowingAnswer: Bool
    let tint: Color
    let onFlip: () -> Void
    let onRevealBlank: (Int) -> Void
    let onReadInContext: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        FlipContainer(angle: isShowingAnswer && !reduceMotion ? 180 : 0, showsBack: isShowingAnswer, reduceMotion: reduceMotion) {
            FlashcardFace(tint: tint, isBack: false) {
                FlashcardFront(content: content, tint: tint, onRevealBlank: onRevealBlank)
            }
        } back: {
            FlashcardFace(tint: tint, isBack: true) {
                FlashcardBack(content: content, tint: tint, onReadInContext: onReadInContext)
            }
        }
        .contentShape(.rect(cornerRadius: FlashcardMetrics.cornerRadius))
        .hoverEffect(.highlight)
        .onTapGesture(perform: onFlip)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isShowingAnswer ? content.spokenAnswer : content.spokenPrompt)
        .accessibilityValue(Text(isShowingAnswer ? "Answer" : content.mode.instruction))
        .accessibilityHint(isShowingAnswer ? "Shows the prompt" : "Shows the answer")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onFlip)
        .accessibilityActions {
            if isShowingAnswer {
                Button("Read in Context", action: onReadInContext)
            }
        }
    }
}

/// Turns between two faces. The angle animates, and each face shows only on its own half of
/// the turn, so the two never show through each other.
private struct FlipContainer<Front: View, Back: View>: View, Animatable {
    var angle: Double
    let showsBack: Bool
    let reduceMotion: Bool
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    private var isBackVisible: Bool {
        reduceMotion ? showsBack : angle > 90
    }

    var body: some View {
        ZStack {
            front
                .opacity(isBackVisible ? 0 : 1)
            back
                // Turned ahead of time so it reads the right way round once the card has turned.
                .rotation3DEffect(.degrees(reduceMotion ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                .opacity(isBackVisible ? 1 : 0)
        }
        // A slight lift while the card is edge-on.
        .scaleEffect(1 + 0.04 * sin(angle * .pi / 180))
        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.35)
    }
}

extension EnvironmentValues {
    /// Set while the keyboard is up for a typed answer, so the card gives up its extra
    /// padding and footer to fit the smaller space.
    @Entry var flashcardIsCompact = false
}

enum FlashcardMetrics {
    static let cornerRadius: CGFloat = 28
    /// Flashcards' color everywhere it appears: its screens, the Games card, Saved Verses,
    /// and Explore.
    static let tint = Color.purple
}

/// The card itself: a solid surface, so it keeps its look as it turns.
struct FlashcardFace<Content: View>: View {
    let tint: Color
    let isBack: Bool
    @ViewBuilder let content: Content

    @Environment(\.flashcardIsCompact) private var isCompact

    var body: some View {
        content
            .padding(isCompact ? 14 : 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                FlashcardSurface(tint: tint, isBack: isBack)
            }
            .clipShape(.rect(cornerRadius: FlashcardMetrics.cornerRadius))
    }
}

/// The card's paper: also drawn alone for the cards waiting behind it.
struct FlashcardSurface: View {
    let tint: Color
    var isBack = false

    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: FlashcardMetrics.cornerRadius, style: .continuous)
        shape
            .fill(Color(.secondarySystemGroupedBackground))
            .overlay {
                shape.fill(
                    LinearGradient(
                        colors: [tint.opacity(isBack ? 0.06 : 0.16), .clear],
                        startPoint: .top,
                        endPoint: .center
                    )
                )
            }
            .overlay {
                shape.strokeBorder(.primary.opacity(colorSchemeContrast == .increased ? 0.3 : 0.08), lineWidth: 1)
            }
    }
}

// MARK: - Front

private struct FlashcardFront: View {
    let content: FlashcardContent
    let tint: Color
    let onRevealBlank: (Int) -> Void

    @Environment(\.flashcardIsCompact) private var isCompact

    var body: some View {
        VStack(spacing: 0) {
            FlashcardHeader(title: content.mode.instruction, systemImage: content.mode.systemImage, stage: content.stage, tint: tint)

            FlashcardFittingText {
                prompt
            }

            VStack(spacing: 10) {
                // First letters, or a verse with gaps, could be any of hundreds of saved
                // verses, so the reference says which one to recite.
                if content.mode == .firstLetters || content.mode == .blanks {
                    Text("\(content.reference) · \(content.translation)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if !isCompact {
                    Label("Tap to turn over", systemImage: "hand.tap")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    @ViewBuilder
    private var prompt: some View {
        switch content.mode {
        case .verse, .mixed:
            VStack(spacing: 16) {
                Text(content.reference)
                    .font(isCompact ? .title2.weight(.bold) : .largeTitle.weight(.bold))
                    .fontDesign(.serif)
                    .multilineTextAlignment(.center)
                if content.hintsUsed > 0 {
                    Text(content.verseWords.prefix(content.hintsUsed).joined(separator: " ") + " …")
                        .font(.title3)
                        .fontDesign(.serif)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .transition(.opacity)
                }
            }
        case .reference:
            VStack(spacing: 16) {
                Text(content.verse)
                    .font(.title3)
                    .fontDesign(.serif)
                    .multilineTextAlignment(.center)
                if let partial = FlashcardText.partialReference(
                    bookName: content.bookName,
                    chapterNumber: content.chapterNumber,
                    hints: content.hintsUsed
                ) {
                    Text("\(partial) …")
                        .font(.headline)
                        .foregroundStyle(tint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(tint.opacity(0.12), in: .capsule)
                        .transition(.scale.combined(with: .opacity))
                }
            }
        case .blanks:
            FlashcardWordFlow(spacing: 6, lineSpacing: 10) {
                ForEach(Array(content.verseWords.enumerated()), id: \.offset) { index, word in
                    if content.hiddenWordIndices.contains(index) {
                        FlashcardBlank(
                            word: word,
                            isRevealed: content.revealedBlanks.contains(index),
                            tint: tint,
                            onReveal: { onRevealBlank(index) }
                        )
                    } else {
                        Text(word)
                    }
                }
            }
            .font(.title3)
            .fontDesign(.serif)
            // Taps among the words, including a blank just filled in, are near misses for a
            // blank, so they don't turn the card. The rest of the card still does.
            .contentShape(.rect)
            .onTapGesture {}
        case .firstLetters:
            Text(
                content.verseWords.enumerated()
                    .map { $0 < content.hintsUsed ? $1 : FlashcardText.firstLetter(of: $1) }
                    .joined(separator: " ")
            )
            .font(.title2.weight(.medium))
            .fontDesign(.serif)
            .tracking(1.5)
            .multilineTextAlignment(.center)
        }
    }
}

/// A hidden word: a rounded gap about as wide as the word, which the next hint fills.
private struct FlashcardBlank: View {
    let word: String
    let isRevealed: Bool
    let tint: Color
    let onReveal: () -> Void

    var body: some View {
        let (leading, trailing) = FlashcardText.punctuation(around: word)
        let core = String(word.dropFirst(leading.count).dropLast(trailing.count))
        HStack(spacing: 0) {
            Text(leading)
            Group {
                if isRevealed {
                    Text(core)
                        .foregroundStyle(tint)
                        .fontWeight(.semibold)
                        .transition(.blurReplace)
                } else {
                    // The word, invisible, sets the gap's width.
                    Text(core)
                        .hidden()
                        .padding(.horizontal, 4)
                        .background(tint.opacity(0.14), in: .capsule)
                        .overlay {
                            Capsule().strokeBorder(tint.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        }
                        .contentShape(.hoverEffect, .capsule)
                        .hoverEffect(.highlight)
                        // Any blank can be tapped; Hint fills them in reading order.
                        .onTapGesture(perform: onReveal)
                }
            }
            Text(trailing)
        }
    }
}

// MARK: - Back

private struct FlashcardBack: View {
    let content: FlashcardContent
    let tint: Color
    let onReadInContext: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            FlashcardHeader(title: "Answer", systemImage: "checkmark.circle", stage: content.stage, tint: tint)

            FlashcardFittingText {
                VStack(spacing: 18) {
                    if let check = content.verseCheck {
                        FlashcardResultBadge(
                            isCorrect: check.isCorrect,
                            text: check.isCorrect ? "\(check.percent)% match" : "\(check.percent)% match · missed words underlined"
                        )
                    } else if let typed = content.typedReference {
                        FlashcardResultBadge(
                            isCorrect: content.referenceWasCorrect,
                            text: content.referenceWasCorrect ? "Correct" : "You typed “\(typed)”"
                        )
                    }

                    if content.mode.answerIsVerse {
                        Text(highlightedVerse)
                            .font(.title3)
                            .fontDesign(.serif)
                            .multilineTextAlignment(.center)
                    } else {
                        Text(content.reference)
                            .font(.largeTitle.weight(.bold))
                            .fontDesign(.serif)
                            .foregroundStyle(tint)
                            .multilineTextAlignment(.center)
                    }
                }
            }

            VStack(spacing: 10) {
                Text(content.mode.answerIsVerse ? "\(content.reference) · \(content.translation)" : content.translation)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Button(action: onReadInContext) {
                    Label("Read in Context", systemImage: "book.pages")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.glass)
                .tint(tint)
            }
        }
    }

    /// The verse, with the words that were blanks in color and any the typed answer missed
    /// underlined.
    private var highlightedVerse: AttributedString {
        let highlighted = content.mode == .blanks ? Set(content.hiddenWordIndices) : []
        let missed = content.verseCheck?.missedWordIndices ?? []
        var result = AttributedString()
        for (index, word) in content.verseWords.enumerated() {
            if index > 0 { result.append(AttributedString(" ")) }
            var piece = AttributedString(word)
            if highlighted.contains(index) {
                piece.foregroundColor = tint
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            if missed.contains(index) {
                piece.foregroundColor = .orange
                piece.underlineStyle = .single
            }
            result.append(piece)
        }
        return result
    }
}

private struct FlashcardResultBadge: View {
    let isCorrect: Bool
    let text: String

    var body: some View {
        Label(text, systemImage: isCorrect ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isCorrect ? .green : .orange)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background((isCorrect ? Color.green : .orange).opacity(0.12), in: .capsule)
    }
}

// MARK: - Shared pieces

private struct FlashcardHeader: View {
    let title: LocalizedStringResource
    let systemImage: String
    let stage: FlashcardScheduler.Stage
    let tint: Color

    var body: some View {
        HStack {
            Label { Text(title) } icon: { Image(systemName: systemImage) }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
            Spacer(minLength: 8)
            Text(stage.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(.quaternary, in: .capsule)
        }
    }
}

/// Centers its content in the card. Content too tall for the card scrolls inside it.
private struct FlashcardFittingText<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
        .frame(maxHeight: .infinity)
    }
}

/// Wraps words onto centered lines, like text, so blanks can sit among them.
struct FlashcardWordFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = lines.last.map { $0.y + $0.height } ?? 0
        let width = lines.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for line in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - line.width) / 2
            for index in line.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(
                    at: CGPoint(x: x, y: bounds.minY + line.y + (line.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
        }
    }

    private struct Line {
        var indices: [Int] = []
        var y: CGFloat = 0
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Line] {
        var lines: [Line] = []
        var current = Line()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            if !current.indices.isEmpty, current.width + spacing + size.width > width {
                lines.append(current)
                current = Line(y: current.y + current.height + lineSpacing)
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(index)
        }
        if !current.indices.isEmpty { lines.append(current) }
        return lines
    }
}
