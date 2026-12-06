import SwiftData
import SwiftUI

/// The deck in play: the current card on top of the next two, turned over by a tap and graded
/// by a swipe (right for Got It, left for Again) or the buttons under it.
struct FlashcardPracticeView: View {
    let session: FlashcardSession<PersistentIdentifier>
    let favoritesByID: [PersistentIdentifier: Favorite]
    let wordsHidden: FlashcardWordsHidden
    let typesAnswer: Bool
    let tint: Color

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var dragOffset: CGSize = .zero
    @State private var isFlyingOff = false
    @State private var isPastThreshold = false
    @State private var typedText = ""
    @State private var verseCheck: FlashcardText.VerseCheck?
    @State private var typedReference: String?
    @State private var referenceWasCorrect = false
    @FocusState private var isTypingFocused: Bool

    /// How far a card is dragged before letting go grades it.
    private let swipeThreshold: CGFloat = 110

    private var isTyping: Bool {
        typesAnswer && (session.current?.mode.canTypeAnswer ?? false)
    }

    var body: some View {
        VStack(spacing: 18) {
            progressHeader

            deck
                .frame(maxWidth: 560, maxHeight: 600)
                .padding(.horizontal, 4)

            controls
                .frame(maxWidth: 560)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: session.current?.id) { _, _ in resetTyping() }
        .onAppear { if isTyping { isTypingFocused = true } }
    }

    // MARK: - Header

    private var progressHeader: some View {
        HStack(spacing: 12) {
            ProgressView(value: session.progress)
                .tint(tint)
                .animation(.snappy, value: session.progress)
            Text("\(session.finished.count) of \(session.total)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: session.finished.count)
        }
        .frame(maxWidth: 560)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue("\(session.finished.count) of \(session.total) cards done")
    }

    // MARK: - Deck

    private var deck: some View {
        let stack = Array(session.queue.prefix(3))
        return ZStack {
            ForEach(Array(stack.enumerated()), id: \.element.id) { depth, card in
                stackedCard(card, depth: depth)
                    .zIndex(Double(-depth))
            }
        }
    }

    @ViewBuilder
    private func stackedCard(_ card: FlashcardSession<PersistentIdentifier>.Card, depth: Int) -> some View {
        if let content = content(for: card) {
            let isTop = depth == 0
            FlashcardCardView(
                content: content,
                isShowingAnswer: isTop && session.isShowingAnswer,
                tint: tint,
                onFlip: flip,
                onRevealBlank: useHint
            )
            .overlay { if isTop { swipeFeedback } }
            .shadow(color: .black.opacity(isTop ? 0.16 : 0.06), radius: isTop ? 20 : 8, y: isTop ? 10 : 4)
            .scaleEffect(1 - 0.05 * CGFloat(depth))
            .offset(y: 18 * CGFloat(depth))
            .opacity(depth == 2 ? 0.7 : 1)
            .offset(isTop ? dragOffset : .zero)
            .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 22) : 0), anchor: .bottom)
            .gesture(isTop ? swipe : nil)
            .allowsHitTesting(isTop)
            .accessibilityHidden(!isTop)
            .accessibilityActions {
                if isTop && session.isShowingAnswer {
                    Button("Got It") { grade(gotIt: true) }
                    Button("Again") { grade(gotIt: false) }
                }
            }
            .transition(.asymmetric(insertion: .opacity, removal: .opacity))
        }
    }

    /// A colored edge and label that grow as the card is dragged toward a grade.
    private var swipeFeedback: some View {
        let amount = min(abs(dragOffset.width) / swipeThreshold, 1)
        let isGotIt = dragOffset.width > 0
        let color: Color = isGotIt ? .green : .orange
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: FlashcardMetrics.cornerRadius, style: .continuous)
                .strokeBorder(color, lineWidth: 4)
            Label(isGotIt ? "Got It" : "Again", systemImage: isGotIt ? "checkmark" : "arrow.uturn.left")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(color, in: .capsule)
                .scaleEffect(0.8 + 0.2 * amount)
                .padding(.top, 56)
        }
        .opacity(session.isShowingAnswer ? amount : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isFlyingOff else { return }
                guard session.isShowingAnswer else {
                    // Only a turned card can be graded; before that it just gives a little.
                    dragOffset = CGSize(width: value.translation.width * 0.12, height: value.translation.height * 0.08)
                    return
                }
                dragOffset = value.translation
                let isPast = abs(value.translation.width) > swipeThreshold
                if isPast != isPastThreshold {
                    isPastThreshold = isPast
                    if isPast { Haptics.selection() }
                }
            }
            .onEnded { value in
                guard !isFlyingOff else { return }
                isPastThreshold = false
                let width = value.translation.width
                let flung = abs(value.predictedEndTranslation.width) > swipeThreshold * 2.5
                if session.isShowingAnswer, abs(width) > swipeThreshold || flung {
                    grade(gotIt: (flung ? value.predictedEndTranslation.width : width) > 0)
                } else {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    // MARK: - Controls

    /// One fixed place under the card, so nothing jumps when the card turns over.
    private var controls: some View {
        VStack(spacing: 10) {
            Group {
                if session.isShowingAnswer {
                    gradeButtons
                } else if isTyping {
                    typingRow
                } else {
                    promptButtons
                }
            }
            .frame(minHeight: 52)
            .transition(.blurReplace)

            if session.isShowingAnswer && session.outcomes.isEmpty {
                Text("Or swipe the card: right for Got It, left for Again.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: session.isShowingAnswer)
    }

    private var promptButtons: some View {
        HStack(spacing: 12) {
            hintButton
            Button(action: flip) {
                Label("Show Answer", systemImage: "arrow.trianglehead.2.counterclockwise.rotate.90")
            }
            .buttonStyle(GameProminentButtonStyle(tint: tint))
            .keyboardShortcut(.space, modifiers: [])
        }
    }

    private var hintButton: some View {
        Button(action: useHint) {
            Label("Hint", systemImage: "lightbulb")
        }
        .buttonStyle(GameSecondaryButtonStyle(tint: tint))
        .frame(width: 120)
        .disabled(!canUseHint)
        .keyboardShortcut("h", modifiers: isTyping ? .command : [])
        .accessibilityHint(hintAccessibilityHint)
    }

    private var hintAccessibilityHint: LocalizedStringKey {
        switch session.current?.mode {
        case .reference: "Shows part of the reference"
        case .blanks: "Fills in the next blank"
        default: "Shows the next word"
        }
    }

    private var gradeButtons: some View {
        HStack(spacing: 12) {
            Button { grade(gotIt: false) } label: {
                Label("Again", systemImage: "arrow.uturn.left")
            }
            .buttonStyle(GameSecondaryButtonStyle(tint: .orange))
            .keyboardShortcut(.leftArrow, modifiers: [])
            .accessibilityHint("Brings this card back later in the session")

            Button { grade(gotIt: true) } label: {
                Label("Got It", systemImage: "checkmark")
            }
            .buttonStyle(GameProminentButtonStyle(tint: .green))
            .keyboardShortcut(.rightArrow, modifiers: [])
            .accessibilityHint("Sets this card aside")
        }
    }

    private var typingRow: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Button(action: useHint) {
                Image(systemName: "lightbulb")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .disabled(!canUseHint)
            .keyboardShortcut("h", modifiers: .command)
            .accessibilityLabel("Hint")

            TextField(
                session.current?.mode.answerIsVerse == false ? "Type the reference" : "Type the verse",
                text: $typedText,
                axis: .vertical
            )
            .lineLimit(1...4)
            .autocorrectionDisabled()
            .focused($isTypingFocused)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .onChange(of: typedText) { _, text in
                // Return checks the answer instead of starting a new line.
                if text.contains("\n") {
                    typedText = text.replacingOccurrences(of: "\n", with: "")
                    checkTypedAnswer()
                }
            }

            Button(action: checkTypedAnswer) {
                Image(systemName: "arrow.up")
                    .font(.headline.weight(.bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .tint(tint)
            .disabled(typedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Check Answer")
        }
    }

    // MARK: - Card content

    private func content(for card: FlashcardSession<PersistentIdentifier>.Card) -> FlashcardContent? {
        guard let favorite = favoritesByID[card.id] else { return nil }
        let words = FlashcardText.words(favorite.currentVerseText)
        let isCurrent = card.id == session.current?.id
        var content = FlashcardContent(
            mode: card.mode,
            reference: favorite.reference,
            bookName: favorite.bookName,
            chapterNumber: favorite.chapterNumber,
            translation: favorite.translationAbbreviation,
            verseWords: words,
            hiddenWordIndices: card.mode == .blanks ? FlashcardText.hiddenWordIndices(in: words, amount: wordsHidden) : [],
            stage: FlashcardScheduler.stage(of: favorite.memory)
        )
        if isCurrent {
            content.hintsUsed = session.hintsUsed
            content.verseCheck = verseCheck
            content.typedReference = typedReference
            content.referenceWasCorrect = referenceWasCorrect
        }
        return content
    }

    private var canUseHint: Bool {
        guard let card = session.current, let content = content(for: card) else { return false }
        return !session.isShowingAnswer && session.hintsUsed < content.hintLimit
    }

    // MARK: - Actions

    private func flip() {
        guard !isFlyingOff else { return }
        Haptics.selection()
        isTypingFocused = false
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.78)) {
            session.isShowingAnswer.toggle()
        }
    }

    private func useHint() {
        guard canUseHint else { return }
        Haptics.selection()
        withAnimation(.snappy) {
            session.useHint()
        }
    }

    private func checkTypedAnswer() {
        let typed = typedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty, let card = session.current, let favorite = favoritesByID[card.id] else { return }
        if card.mode.answerIsVerse {
            let check = FlashcardText.check(typed: typed, against: favorite.currentVerseText)
            verseCheck = check
            session.typedAnswerWasWrong = !check.isCorrect
        } else {
            let isCorrect = FlashcardText.referenceMatches(
                typed,
                bookName: favorite.bookName,
                chapterNumber: favorite.chapterNumber,
                verseNumber: favorite.verseNumber
            )
            typedReference = typed
            referenceWasCorrect = isCorrect
            session.typedAnswerWasWrong = !isCorrect
        }
        flip()
    }

    /// Sends the card off the side it was graded toward, then brings the next one forward.
    private func grade(gotIt: Bool) {
        guard session.isShowingAnswer, !isFlyingOff, session.current != nil else { return }
        Haptics.selection()
        guard !reduceMotion else {
            withAnimation(.easeInOut(duration: 0.25)) {
                commitGrade(gotIt: gotIt)
                dragOffset = .zero
            }
            return
        }
        isFlyingOff = true
        let direction: CGFloat = gotIt ? 1 : -1
        withAnimation(.easeIn(duration: 0.2)) {
            dragOffset = CGSize(width: direction * 650, height: dragOffset.height + 60)
        } completion: {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                commitGrade(gotIt: gotIt)
                dragOffset = .zero
            }
            isFlyingOff = false
        }
    }

    private func commitGrade(gotIt: Bool) {
        guard let card = session.current else { return }
        guard let favorite = favoritesByID[card.id] else {
            // The verse was removed from favorites while it was showing.
            session.removeCards(notIn: Set(favoritesByID.keys))
            return
        }
        if let memory = session.grade(gotIt: gotIt, memory: favorite.memory) {
            favorite.memory = memory
            modelContext.saveLoggingErrors()
        }
        if session.isFinished {
            Haptics.success()
        }
    }

    private func resetTyping() {
        typedText = ""
        verseCheck = nil
        typedReference = nil
        referenceWasCorrect = false
        if isTyping { isTypingFocused = true }
    }
}
