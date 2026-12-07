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
    /// Set by the first swipe that grades a card, after which the swipe lesson stops showing.
    @AppStorage(AppStorageKey.flashcardsHasSwiped) private var hasSwiped = false

    @State private var dragOffset: CGSize = .zero
    /// The card nudges left and right once a session, until a swipe has been used.
    @State private var hasNudged = false
    @State private var nudgeTask: Task<Void, Never>?
    /// The side an undone card slides back in from.
    @State private var undoEdge: Edge?
    /// The verse Read in Context shows, with the verses around it, in a sheet over the card.
    @State private var contextPassage: ContextPassage?

    struct ContextPassage: Identifiable {
        let reference: PassageReference
        let verse: Int
        var id: String { reference.id }
    }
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

    /// The keyboard is up for a typed answer, so space is short.
    private var isCompact: Bool {
        isTyping && isTypingFocused && !session.isShowingAnswer
    }

    var body: some View {
        VStack(spacing: isCompact ? 10 : 18) {
            progressHeader

            deck
                .frame(maxWidth: 560, maxHeight: 600)
                .padding(.horizontal, 4)
                // Room for the edges of the cards waiting behind.
                .padding(.bottom, isCompact ? 0 : 28)
                .environment(\.flashcardIsCompact, isCompact)

            controls
                .frame(maxWidth: 560)
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: session.current?.id) { _, _ in resetTyping() }
        .sheet(item: $contextPassage) { passage in
            ScripturePassageSheet(reference: passage.reference, focusVerse: passage.verse)
        }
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
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Progress")
                .accessibilityValue("\(session.finished.count) of \(session.total) cards done")

            // Always here, so a wrong swipe is one tap from being taken back.
            Button(action: undo) {
                Label("Undo", systemImage: "arrow.uturn.backward")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glass)
            .tint(tint)
            .disabled(!session.canUndo || isFlyingOff)
            .keyboardShortcut("z", modifiers: .command)
            .accessibilityHint(undoHint)
        }
        .frame(maxWidth: 560)
    }

    private var undoHint: LocalizedStringKey {
        switch session.lastGradeWasGotIt {
        case true?: "Takes back Got It on the last card"
        case false?: "Takes back Again on the last card"
        case nil: ""
        }
    }

    // MARK: - Deck

    private var deck: some View {
        // With the keyboard up, the cards behind would only take room from this one.
        let stack = Array(session.queue.prefix(isCompact ? 1 : 3))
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
                onRevealBlank: revealBlank,
                onReadInContext: { readInContext(card) }
            )
            .overlay { if isTop { swipeFeedback } }
            .shadow(color: .black.opacity(isTop ? 0.16 : 0.06), radius: isTop ? 20 : 8, y: isTop ? 10 : 4)
            .scaleEffect(1 - 0.05 * CGFloat(depth))
            // Far enough down to clear the shrink, so each card's edge shows under the one above.
            .offset(y: 30 * CGFloat(depth))
            .opacity(depth == 2 ? 0.7 : 1)
            .offset(isTop ? dragOffset : .zero)
            .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 22) : 0), anchor: .bottom)
            // Alongside the card's own scrolling, not after it: as a plain gesture the scroll
            // view held the drag until the finger lifted, so the card couldn't follow it.
            .simultaneousGesture(swipe)
            .allowsHitTesting(isTop)
            .accessibilityHidden(!isTop)
            .accessibilityActions {
                if isTop && canGrade {
                    Button("Got It") { grade(gotIt: true) }
                    Button("Again") { grade(gotIt: false) }
                }
            }
            .transition(.asymmetric(
                insertion: undoEdge.map { AnyTransition.move(edge: $0).combined(with: .opacity) } ?? .opacity,
                removal: .opacity
            ))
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
            Label(isGotIt ? "Got It" : "Again", systemImage: isGotIt ? "checkmark" : "arrow.counterclockwise")
                .font(.headline.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(color, in: .capsule)
                .scaleEffect(0.8 + 0.2 * amount)
                .padding(.top, 56)
        }
        .opacity(canGrade ? amount : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isFlyingOff else { return }
                cancelNudge()
                guard canGrade else {
                    // Only a card ready to grade can be swiped away; before that it just gives a little.
                    dragOffset = CGSize(width: value.translation.width * 0.12, height: value.translation.height * 0.08)
                    return
                }
                // Follows the finger side to side; up and down only a little, so scrolling a
                // long verse doesn't carry the card with it.
                dragOffset = CGSize(width: value.translation.width, height: value.translation.height * 0.25)
                let isPast = abs(value.translation.width) > swipeThreshold
                if isPast != isPastThreshold {
                    isPastThreshold = isPast
                    // A tick when letting go would grade the card.
                    if isPast { Haptics.tick() }
                }
            }
            .onEnded { value in
                guard !isFlyingOff else { return }
                isPastThreshold = false
                let width = value.translation.width
                let flung = abs(value.predictedEndTranslation.width) > swipeThreshold * 2.5
                if canGrade, abs(width) > swipeThreshold || flung {
                    hasSwiped = true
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
                if canGrade {
                    gradeButtons
                } else if isTyping {
                    typingRow
                } else {
                    promptButtons
                }
            }
            .frame(minHeight: 52)
            .transition(.blurReplace)

            if canGrade && !hasSwiped {
                swipeLesson
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.snappy, value: canGrade)
    }

    /// Until the first swipe, says the card itself can be swiped. The buttons above point
    /// the same ways, so it only needs the arrows.
    private var swipeLesson: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.left")
                .foregroundStyle(.orange)
            Label("Or swipe the card", systemImage: "hand.draw")
                .foregroundStyle(.secondary)
            Image(systemName: "arrow.right")
                .foregroundStyle(.green)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: .capsule)
        .overlay { Capsule().strokeBorder(.quaternary, lineWidth: 0.5) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Or swipe the card right for Got It, or left for Again")
    }

    private var promptButtons: some View {
        HStack(spacing: 12) {
            hintButton
            Button(action: flip) {
                Label("Show Answer", systemImage: "arrow.trianglehead.2.counterclockwise.rotate.90")
            }
            .buttonStyle(GameProminentButtonStyle(tint: tint))
            .hoverEffect(.lift)
            .keyboardShortcut(.space, modifiers: [])
        }
    }

    private var hintButton: some View {
        Button(action: useHint) {
            Label("Hint", systemImage: "lightbulb")
        }
        .buttonStyle(GameSecondaryButtonStyle(tint: tint))
        .hoverEffect(.lift)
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
                Label("Again", systemImage: "arrow.left")
            }
            .buttonStyle(GameSecondaryButtonStyle(tint: .orange))
            .hoverEffect(.lift)
            .keyboardShortcut(.leftArrow, modifiers: [])
            .accessibilityHint("Brings this card back later in the session")

            Button { grade(gotIt: true) } label: {
                // The arrow after the words, pointing the way the card goes.
                HStack(spacing: 6) {
                    Text("Got It")
                    Image(systemName: "arrow.right")
                }
            }
            .buttonStyle(GameProminentButtonStyle(tint: .green))
            .hoverEffect(.lift)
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
            hiddenWordIndices: card.mode == .blanks ? FlashcardText.hiddenWordIndices(in: words, amount: wordsHidden, seed: session.blanksSeed) : [],
            stage: FlashcardScheduler.stage(of: favorite.memory)
        )
        if isCurrent {
            content.hintsUsed = session.hintsUsed
            content.revealedBlanks = session.revealedBlanks
            content.verseCheck = verseCheck
            content.typedReference = typedReference
            content.referenceWasCorrect = referenceWasCorrect
        }
        return content
    }

    /// Whether the card can be graded: once it's turned over, or in Blanks once every blank
    /// is filled in, when the front already shows the whole verse.
    private var canGrade: Bool {
        if session.isShowingAnswer { return true }
        guard let card = session.current, card.mode == .blanks, let content = content(for: card) else { return false }
        return !content.hiddenWordIndices.isEmpty && content.nextBlank == nil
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
        cancelNudge()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.78)) {
            session.isShowingAnswer.toggle()
        }
        if session.isShowingAnswer { nudgeIfNeeded() }
    }

    /// Once a session, until the person has swiped, the turned card leans toward Got It and
    /// then Again, showing each label, before settling back.
    private func nudgeIfNeeded() {
        guard !hasSwiped, !hasNudged, !reduceMotion else { return }
        hasNudged = true
        nudgeTask = Task {
            // Let the turn finish first.
            try? await Task.sleep(for: .milliseconds(600))
            for width in [70.0, -70.0, 0.0] {
                guard !Task.isCancelled, canGrade, !isFlyingOff else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.7)) {
                    dragOffset = CGSize(width: width, height: 0)
                }
                try? await Task.sleep(for: .milliseconds(650))
            }
        }
    }

    private func cancelNudge() {
        guard let nudgeTask else { return }
        nudgeTask.cancel()
        self.nudgeTask = nil
        if !isFlyingOff {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dragOffset = .zero }
        }
    }

    /// In Blanks, fills the first empty blank; elsewhere, shows a little more.
    private func useHint() {
        guard canUseHint, let card = session.current else { return }
        if card.mode == .blanks {
            if let next = content(for: card)?.nextBlank { revealBlank(next) }
            return
        }
        Haptics.selection()
        withAnimation(.snappy) {
            session.useHint()
        }
    }

    private func revealBlank(_ index: Int) {
        guard !session.isShowingAnswer else { return }
        Haptics.selection()
        withAnimation(.snappy) {
            session.revealBlank(index)
        }
        // The last blank filled in shows the whole verse, so the card can be graded as it is.
        if canGrade { nudgeIfNeeded() }
    }

    /// Shows the verse with a few on either side, in a sheet, so the session stays put.
    /// Open in Bible, in the sheet, goes on to the whole chapter.
    private func readInContext(_ card: FlashcardSession<PersistentIdentifier>.Card) {
        guard let favorite = favoritesByID[card.id] else { return }
        let verse = favorite.verseNumber
        let lastVerse = BibleData.book(named: favorite.bookName)?
            .chapters.first { $0.number == favorite.chapterNumber }?
            .verses.last?.number ?? verse
        contextPassage = ContextPassage(
            reference: PassageReference(
                bookName: favorite.bookName,
                startChapter: favorite.chapterNumber,
                startVerse: max(1, verse - 4),
                endChapter: favorite.chapterNumber,
                endVerse: min(lastVerse, verse + 4)
            ),
            verse: verse
        )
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
        guard canGrade, !isFlyingOff, session.current != nil else { return }
        if let nudgeTask {
            nudgeTask.cancel()
            self.nudgeTask = nil
        }
        undoEdge = nil
        // A firm tap for Got It, a light one for Again.
        Haptics.impact(gotIt ? .heavy : .light)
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

    /// Takes back the last grade, and its saved schedule, with the card sliding back in from
    /// the side it left.
    private func undo() {
        guard let wasGotIt = session.lastGradeWasGotIt, !isFlyingOff else { return }
        cancelNudge()
        Haptics.impact(.soft)
        undoEdge = reduceMotion ? nil : (wasGotIt ? .trailing : .leading)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.45, dampingFraction: 0.82)) {
            dragOffset = .zero
            guard let undone = session.undo() else { return }
            if let memory = undone.memory, let favorite = favoritesByID[undone.id] {
                favorite.memory = memory
                modelContext.saveLoggingErrors()
            }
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

#Preview("Front") {
    FlashcardPracticePreview(mode: .blanks, showsAnswer: false)
}

#Preview("Back") {
    FlashcardPracticePreview(mode: .verse, showsAnswer: true)
}

#Preview("First Letters") {
    FlashcardPracticePreview(mode: .firstLetters, showsAnswer: false)
}

private struct FlashcardPracticePreview: View {
    let mode: FlashcardMode
    let showsAnswer: Bool

    var body: some View {
        let container = try! ModelContainer(for: Favorite.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let favorites = [
            Favorite(bookName: "John", chapterNumber: 3, verseNumber: 16, verseText: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life."),
            Favorite(bookName: "Psalms", chapterNumber: 23, verseNumber: 1, verseText: "The LORD is my shepherd; I shall not want."),
            Favorite(bookName: "Philippians", chapterNumber: 4, verseNumber: 13, verseText: "I can do all things through Christ which strengtheneth me.")
        ]
        favorites.forEach(container.mainContext.insert)
        let session = FlashcardSession(cards: FlashcardSession.cards(for: favorites.map(\.persistentModelID), mode: mode))
        session.isShowingAnswer = showsAnswer
        return NavigationStack {
            FlashcardPracticeView(
                session: session,
                favoritesByID: Dictionary(uniqueKeysWithValues: favorites.map { ($0.persistentModelID, $0) }),
                wordsHidden: .some,
                typesAnswer: false,
                tint: FlashcardMetrics.tint
            )
            .background(AppBackgroundView(tab: .more))
            .navigationTitle("Flashcards")
            .navigationBarTitleDisplayMode(.inline)
        }
        .modelContainer(container)
    }
}
