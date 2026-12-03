import GameController
import SwiftUI

struct CrosswordGameView: View {
    @Environment(\.gameColorBlindMode) private var colorBlind
    static let title: LocalizedStringKey = "Crossword"
    static let systemImage = "squareshape.split.3x3"
    static let tint = Color.orange.mix(with: .red, by: 0.35)

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var vm = CrosswordGameViewModel()
    @State private var confirmReveal = false
    @State private var checkMessage: String?
    @State private var selectedPassage: PassageReference?
    /// iPhone: a brief message over the board after Check, or when the board fills with mistakes.
    @State private var bannerMessage: String?
    @FocusState private var isBoardFocused: Bool
    @State private var keyboardFocusRequestID = 0
    @State private var showsTouchKeyboard = true
    /// iPhone: the full clue list, opened from the Clues button.
    @State private var showsClueSheet = false
    /// iPhone: the board zoomed in around the selected square.
    @State private var isZoomed = false
    @State private var boardScroll = ScrollPosition()
    /// The verse shown after an answer is finished, when that setting is on.
    @State private var completedVerse: GameVerse?

    private static let zoomScale: CGFloat = 1.8

    private static let scrollTopID = "crosswordTop"

    init() {}

    #if DEBUG
    /// Lets previews open straight into a round.
    fileprivate init(viewModel: CrosswordGameViewModel) {
        _vm = State(initialValue: viewModel)
    }
    #endif
    private var isPad: Bool { horizontalSizeClass == .regular }

    var body: some View {
        gameContent
        .tabBarContentClearance()
        .pinnedGameStartAction()
        .pinnedGameActionButton(isShown: isPad && vm.phase == .finished) {
            Button("Next Puzzle", systemImage: "arrow.right", action: startPuzzle)
                .buttonStyle(GameProminentButtonStyle(tint: Self.tint))
        }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                if vm.phase != .setup {
                    GameNavigationTitle(.crossword)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                if vm.phase == .playing {
                    GameOptionsMenu(gameTitle: Self.title, onGiveUp: { confirmReveal = true }) {
                        Toggle("Show Mistakes as You Type", systemImage: "exclamationmark.circle", isOn: $vm.showsMistakesAsYouType)
                        Toggle("Verse After Each Answer", systemImage: "book.pages", isOn: $vm.showsVerseAfterAnswer)
                        if !vm.wrongCells.isEmpty {
                            Button("Remove All Wrong Letters", systemImage: "eraser.fill") {
                                vm.removeAllWrongLetters()
                                checkMessage = nil
                                bannerMessage = nil
                                restoreBoardFocus()
                            }
                        }
                    }
                }
            }
        }
        .gameGiveUpConfirmation(
            "Give up this puzzle?",
            isPresented: $confirmReveal,
            message: "Every answer will be filled in and this puzzle counts as a loss.",
            action: vm.revealPuzzle
        )
        // Double-tap checks the puzzle while playing, and starts the next puzzle once it's done.
        .gamePencilActions(
            isEnabled: vm.phase == .playing || vm.phase == .finished,
            onDoubleTap: pencilDoubleTapAction
        ) {
            if vm.phase == .finished {
                Button("Next Puzzle", systemImage: "arrow.right", action: startPuzzle)
            } else {
                Button("Letter Hint", systemImage: "character.cursor.ibeam") {
                    vm.revealLetter()
                    restoreBoardFocus()
                }
                .disabled(!vm.canUseLetterHint)
                Button("Word Hint", systemImage: "text.cursor") {
                    vm.revealWord()
                    restoreBoardFocus()
                }
                .disabled(!vm.canUseWordHint)
                Button("Check", systemImage: "checkmark.circle.fill") {
                    checkPuzzle()
                    restoreBoardFocus()
                }
                if !vm.wrongCells.isEmpty {
                    Button("Remove All Wrong Letters", systemImage: "eraser.fill") {
                        vm.removeAllWrongLetters()
                        checkMessage = nil
                        bannerMessage = nil
                        restoreBoardFocus()
                    }
                }
                GameGiveUpButton { confirmReveal = true }
            }
        }
        .sheet(item: $selectedPassage, onDismiss: restoreBoardFocus) { reference in
            ScripturePassageSheet(reference: reference)
        }
        .onChange(of: confirmReveal) { _, isPresented in
            if !isPresented { restoreBoardFocus() }
        }
        // Time away from the app doesn't count toward the solve time.
        .onAppActiveChange { vm.appActiveChanged($0) }
        // Leaving keeps the board, so it comes back with Resume.
        .onDisappear { vm.saveProgress() }
        .sheet(isPresented: $showsClueSheet, onDismiss: restoreBoardFocus) {
            if let puzzle = vm.puzzle {
                NavigationStack {
                    ScrollView {
                        clueList(puzzle)
                            .padding()
                    }
                    .navigationTitle("Clues")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsClueSheet = false }
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
        }
        // A correct answer shows its verse for a few seconds, when that setting is on.
        .overlay(alignment: .top) {
            if let completedVerse {
                GameVerseCard(verse: completedVerse)
                    .frame(maxWidth: 520)
                    .padding(.horizontal)
                    .padding(.top, 8)
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                    .onTapGesture { self.completedVerse = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .accessibilityHint("Double tap to close")
            }
        }
        .animation(.snappy, value: completedVerse)
        .task(id: vm.lastCompletedEntry) {
            guard vm.showsVerseAfterAnswer, vm.phase == .playing, let entry = vm.lastCompletedEntry,
                  let passage = await GamePassage.load(for: entry.reference) else { return }
            completedVerse = GameVerse(text: passage.text, reference: passage.title, isClue: false)
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            completedVerse = nil
        }
        .onChange(of: vm.phase) { _, phase in
            if phase != .playing {
                completedVerse = nil
                isZoomed = false
            }
        }
        // A connected hardware keyboard closes the iPad touch keyboard, which it makes redundant.
        .task {
            if GCKeyboard.coalesced != nil { showsTouchKeyboard = false }
            for await _ in NotificationCenter.default.notifications(named: .GCKeyboardDidConnect) {
                showsTouchKeyboard = false
            }
        }
        .task {
            for await _ in NotificationCenter.default.notifications(named: .GCKeyboardDidDisconnect) {
                showsTouchKeyboard = true
            }
        }
    }

    @ViewBuilder
    private var gameContent: some View {
        if vm.phase == .playing, let puzzle = vm.puzzle {
            if isPad {
                ipadPlayingViewport(puzzle)
            } else {
                iPhonePlayingLayout(puzzle)
            }
        } else if vm.phase == .finished, isPad, let puzzle = vm.puzzle {
            // The finished board stays pinned at the top; only the results column scrolls.
            ipadPlayingViewport(puzzle)
        } else {
            scrollableGameContent
        }
    }

    private var scrollableGameContent: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    switch vm.phase {
                    case .setup:
                        startScreen
                    case .loading:
                        ProgressView("Building your puzzle…")
                            .frame(maxWidth: .infinity, minHeight: 300)
                    case .unavailable:
                        unavailableView
                    case .playing, .finished:
                        if let puzzle = vm.puzzle {
                            gameArea(puzzle)
                        }
                    }
                }
                // The lobby brings its own margins via `gameStartScreenStyle`, like the other
                // games; padding it here too doubled them.
                .padding(vm.phase == .setup ? 0 : 16)
                .id(Self.scrollTopID)
            }
            .onChange(of: vm.phase) { _, phase in
                if phase != .finished {
                    proxy.scrollTo(Self.scrollTopID, anchor: .top)
                }
                if phase == .playing {
                    restoreBoardFocus()
                }
            }
        }
    }

    // MARK: - Start

    private var startScreen: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 24)

            Text("Solve a crossword of Bible people, places, and words.")
                .gameStartDescriptionStyle(for: .crossword)

            GameSplashLaunchLayout(
                tint: Self.tint,
                experienceLevel: Binding(
                    get: { vm.difficulty.experienceLevel },
                    set: { vm.difficulty = .init(experienceLevel: $0) }
                ),
                experienceDetails: GameExperienceDetails(
                    learn: "A 9×9 board of familiar names and words.",
                    standard: "An 11×11 board with a broader mix of clues.",
                    challenge: "A 13×13 board with the toughest clues."
                ),
                startTitle: vm.hasSavedRound ? "Resume" : "Start Game",
                startSubtitle: vm.hasSavedRound ? "Pick up where you left off." : "Begin your challenge.",
                startAction: startPuzzle
            ) {
                GameLobbyPreview(kind: .crossword)
            } configuration: {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Tap a square to choose it, and tap it again to switch between Across and Down.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    GameSettingsGroup {
                        GameToggleSetting(
                            title: "Show Mistakes as You Type",
                            detail: "Wrong letters turn red right away.",
                            systemImage: "exclamationmark.circle",
                            tint: Self.tint,
                            isOn: $vm.showsMistakesAsYouType
                        )
                        GameToggleSetting(
                            title: "Verse After Each Answer",
                            detail: "Briefly shows the verse behind each answer you finish.",
                            systemImage: "book.pages",
                            tint: Self.tint,
                            isOn: $vm.showsVerseAfterAnswer
                        )
                        if isPad {
                            GameToggleSetting(
                                title: "Large 15×15 Puzzle",
                                detail: "A longer puzzle designed for the iPad workspace.",
                                systemImage: "square.grid.4x3.fill",
                                tint: Self.tint,
                                isOn: $vm.usesLargeBoard
                            )
                        }
                    }
                }
            } facts: {
                GameSplashFacts(
                    first: ("stopwatch", vm.savedBestTime.map { GameTimeFormat.short(seconds: $0) } ?? "—", String(localized: "Best time")),
                    second: ("square.grid.3x3", "\(vm.targetBoardSize)×\(vm.targetBoardSize)", String(localized: "Board")),
                    third: ("lightbulb", String(localized: "Unlimited"), String(localized: "Hints")),
                    fourth: ("flame", vm.currentStreak.formatted(), String(localized: "Current streak"))
                )
            }

            Spacer(minLength: 24)
        }
        .gameStartScreenStyle()
    }

    private var unavailableView: some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                "Puzzle Unavailable",
                systemImage: "exclamationmark.triangle",
                description: Text("A crossword couldn’t be built from the clue list.")
            )
            Button("Try Again", systemImage: "arrow.clockwise", action: startPuzzle)
                .buttonStyle(GameProminentButtonStyle(tint: Self.tint))
            Button("Change Settings") { vm.changeSettings() }
                .buttonStyle(.glass)
        }
    }

    /// Double-tap: check the puzzle while playing, or start the next one once it's done.
    private var pencilDoubleTapAction: () -> Void {
        if vm.phase == .finished {
            return { startPuzzle() }
        }
        return {
            checkPuzzle()
            restoreBoardFocus()
        }
    }

    private func startPuzzle() {
        Task {
            await vm.start()
            isBoardFocused = true
        }
    }

    // MARK: - Playing

    private func ipadPlayingViewport(_ puzzle: CrosswordPuzzle) -> some View {
        GeometryReader { proxy in
            gameArea(puzzle)
                .frame(
                    width: max(0, proxy.size.width - 32),
                    height: max(0, proxy.size.height - 16),
                    alignment: .top
                )
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func gameArea(_ puzzle: CrosswordPuzzle) -> some View {
        if isPad {
            HStack(alignment: .top, spacing: 24) {
                board(puzzle)
                    .frame(maxWidth: 700)

                if vm.phase == .finished {
                    ScrollView {
                        resultCard(puzzle, pinsNewPuzzle: true)
                            .padding(.bottom, 16)
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxWidth: 520, maxHeight: .infinity)
                } else {
                    // Only the time redraws each second; the panel redraws when the board changes.
                    CrosswordInspectorView(
                            puzzle: puzzle,
                            guesses: vm.guesses,
                            wrongCells: vm.displayedWrongCells,
                            currentEntry: vm.currentEntry,
                            elapsedSeconds: { vm.activeSeconds() },
                            letterHintsUsed: vm.letterHintsUsed,
                            wordHintsUsed: vm.wordHintsUsed,
                            checksUsed: vm.checksUsed,
                            canUseLetterHint: vm.canUseLetterHint,
                            canUseWordHint: vm.canUseWordHint,
                            canToggleDirection: vm.canToggleDirection,
                            isFilledWithMistakes: vm.isFilledWithMistakes,
                            checkMessage: checkMessage,
                            tint: Self.tint,
                            showsKeyboard: $showsTouchKeyboard,
                            isPencilMode: $vm.isPencilMode,
                            selectEntry: {
                                vm.select($0)
                                restoreBoardFocus()
                            },
                            moveToEntry: {
                                vm.moveToEntry(offset: $0)
                                restoreBoardFocus()
                            },
                            toggleDirection: {
                                vm.toggleDirection()
                                restoreBoardFocus()
                            },
                            revealLetter: {
                                vm.revealLetter()
                                restoreBoardFocus()
                            },
                            revealWord: {
                                vm.revealWord()
                                restoreBoardFocus()
                            },
                            checkPuzzle: {
                                checkPuzzle()
                                restoreBoardFocus()
                            },
                            removeWrongLetters: {
                                vm.removeAllWrongLetters()
                                checkMessage = nil
                                restoreBoardFocus()
                            },
                            typeLetter: {
                                vm.type($0)
                                restoreBoardFocus()
                            },
                            deleteBackward: {
                                vm.deleteBackward()
                                restoreBoardFocus()
                            },
                            showReference: { entry in
                                selectedPassage = PassageReferenceParser.firstPassage(in: entry.reference)
                            }
                    )
                    .frame(maxWidth: 540, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: 1264)
        } else {
            // iPhone play has its own fixed layout; this is the finished board and results.
            VStack(spacing: 12) {
                board(puzzle)
                resultCard(puzzle, pinsNewPuzzle: false)
            }
        }
    }

    private func board(_ puzzle: CrosswordPuzzle) -> some View {
        ZStack {
            if dynamicTypeSize.isAccessibilitySize, let entry = vm.currentEntry {
                CrosswordAccessibleEntryView(
                    entry: entry,
                    guesses: vm.guesses,
                    revealedCells: vm.revealedCells,
                    selectedCell: vm.selectedCell,
                    tint: Self.tint,
                    onTapCell: { cell in
                        vm.select(cell)
                        restoreBoardFocus()
                    }
                )
            } else if canZoom(puzzle) {
                zoomableBoard(puzzle)
            } else {
                boardGrid(puzzle)
            }

            if isPad {
                CrosswordScribbleCapture(
                    puzzle: puzzle,
                    isActive: vm.phase == .playing,
                    onSelect: { cell in
                        if cell != vm.selectedCell { vm.select(cell) }
                    },
                    onText: { text in
                        for letter in text where letter.isLetter {
                            vm.type(letter)
                        }
                    },
                    onFinish: restoreBoardFocus
                )
                .allowsHitTesting(false)
            }

            CrosswordHardwareKeyboardCapture(
                isActive: vm.phase == .playing,
                focusRequestID: keyboardFocusRequestID,
                onText: { text in
                    for letter in text where letter.isLetter {
                        vm.type(letter)
                    }
                    restoreBoardFocus()
                },
                onDelete: {
                    vm.deleteBackward()
                    restoreBoardFocus()
                },
                onMove: { rowDelta, columnDelta in
                    vm.moveSelection(rowDelta: rowDelta, columnDelta: columnDelta)
                    restoreBoardFocus()
                },
                onNextClue: { offset in
                    vm.moveToEntry(offset: offset)
                    restoreBoardFocus()
                },
                onToggleDirection: {
                    vm.toggleDirection()
                    restoreBoardFocus()
                },
                onCheck: {
                    checkPuzzle()
                    restoreBoardFocus()
                },
                onEscape: dismissPresentedContent
            )
            .frame(width: 1, height: 1)
            .opacity(0.01)
            .allowsHitTesting(false)
        }
        // A hardware keyboard types straight into the board.
        .contentShape(Rectangle())
        .focusable(vm.phase == .playing)
        .focused($isBoardFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKeyPress)
        .onAppear(perform: restoreBoardFocus)
    }

    private func boardGrid(_ puzzle: CrosswordPuzzle) -> some View {
        CrosswordBoardView(
            puzzle: puzzle,
            guesses: vm.guesses,
            revealedCells: vm.revealedCells,
            selectedCell: vm.selectedCell,
            selectedDirection: vm.direction,
            wrongCells: vm.displayedWrongCells,
            pencilCells: vm.pencilCells,
            tint: Self.tint,
            hasKeyboardFocus: isBoardFocused,
            onTapCell: { cell in
                vm.select(cell)
                restoreBoardFocus()
            }
        )
    }

    /// iPhone boards of 11×11 and up have small squares, so they can zoom in.
    private func canZoom(_ puzzle: CrosswordPuzzle) -> Bool {
        !isPad && vm.phase == .playing && puzzle.size >= 11
    }

    /// The board, zoomed in around the selected square when `isZoomed`. Pinch to zoom in or out.
    /// The zoomed board scrolls, following the selection as you type.
    private func zoomableBoard(_ puzzle: CrosswordPuzzle) -> some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            Group {
                if isZoomed {
                    ScrollView([.horizontal, .vertical], showsIndicators: false) {
                        boardGrid(puzzle)
                            .frame(width: side * Self.zoomScale, height: side * Self.zoomScale)
                    }
                    .scrollPosition($boardScroll)
                    .onAppear { scrollToSelection(puzzle: puzzle, side: side, animated: false) }
                    .onChange(of: vm.selectedCell) { _, _ in scrollToSelection(puzzle: puzzle, side: side, animated: true) }
                } else {
                    boardGrid(puzzle)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .simultaneousGesture(
                MagnifyGesture().onEnded { value in
                    if value.magnification > 1.15 { setZoomed(true) }
                    if value.magnification < 0.87 { setZoomed(false) }
                }
            )
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func setZoomed(_ zoomed: Bool) {
        guard zoomed != isZoomed else { return }
        withAnimation(.snappy) { isZoomed = zoomed }
        Haptics.selection()
    }

    /// Scrolls the zoomed board so the selected square sits in the middle where it can.
    private func scrollToSelection(puzzle: CrosswordPuzzle, side: CGFloat, animated: Bool) {
        guard let cell = vm.selectedCell else { return }
        let cellSize = side * Self.zoomScale / CGFloat(puzzle.size)
        let point = CGPoint(
            x: max(0, (CGFloat(cell.col) + 0.5) * cellSize - side / 2),
            y: max(0, (CGFloat(cell.row) + 0.5) * cellSize - side / 2)
        )
        if animated {
            withAnimation(.snappy) { boardScroll.scrollTo(point: point) }
        } else {
            boardScroll.scrollTo(point: point)
        }
    }

    // MARK: - iPhone

    /// iPhone play: time and progress, the board, then the current clue, tools and keyboard
    /// pinned at the bottom, with nothing to scroll. The full clue list opens as a sheet.
    ///
    /// The clue, tools and keyboard always get the height they need (a long clue wraps instead of
    /// spilling over the tools), and the board shrinks to fit what's left.
    private func iPhonePlayingLayout(_ puzzle: CrosswordPuzzle) -> some View {
        GeometryReader { geometry in
            VStack(spacing: 8) {
                iPhoneStatusRow(puzzle)
                board(puzzle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .bottom) { messageBanner }
                VStack(spacing: 8) {
                    clueBar
                    iPhoneToolRow
                    keyboard(keyHeight: Self.iPhoneKeyHeight(for: geometry.size))
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 8)
        }
        // Uses most of the space kept clear for the tab bar, leaving a small gap above it.
        .padding(.bottom, -Self.iPhoneTabBarAllowance)
        .onChange(of: vm.guesses) {
            checkMessage = nil
            if !vm.isFilledWithMistakes { bannerMessage = nil }
        }
        .onChange(of: vm.isFilledWithMistakes) { _, isFull in
            if isFull {
                bannerMessage = String(localized: "The board is full, but some letters are wrong. Tap Check to find them.")
            }
        }
        .task(id: bannerMessage) {
            guard bannerMessage != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { bannerMessage = nil }
        }
        .animation(.snappy, value: bannerMessage)
    }

    /// How far the iPhone game may extend into the 80 points `tabBarContentClearance()` keeps
    /// clear, leaving a 16-point gap above the tab bar (as in WORD).
    private static let iPhoneTabBarAllowance: CGFloat = 64

    /// Keys grow on taller phones, from 40 up to 48 points. This depends only on the screen
    /// size (with room for a three-line clue), so keys don't change size from clue to clue.
    private static func iPhoneKeyHeight(for size: CGSize) -> CGFloat {
        let board = size.width - 24
        // Status row, three-line clue, tool row, keyboard gaps, spacing and padding.
        let reserved: CGFloat = 20 + 96 + 44 + 12 + 4 * 8 + 12
        let leftover = size.height - board - reserved - 3 * 40
        return 40 + min(8, max(0, leftover / 3)).rounded(.down)
    }

    /// The solve time and how many squares are filled, under the title. After Check marks wrong
    /// letters, a button beside it clears them all (iPad has the same button in its side panel).
    private func iPhoneStatusRow(_ puzzle: CrosswordPuzzle) -> some View {
        let letterCells = Set(puzzle.entries.flatMap(\.cells))
        let filled = letterCells.count { vm.guesses[$0] != nil }
        let wrongCount = vm.wrongCells.count
        return HStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack(spacing: 6) {
                    Label(GameTimeFormat.short(seconds: vm.activeSeconds()), systemImage: "timer")
                    Text(verbatim: "·")
                        .accessibilityHidden(true)
                    Text("\(filled)/\(letterCells.count) squares")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(.primary.opacity(0.06), in: Capsule())
                .accessibilityElement(children: .combine)
            }

            if wrongCount > 0 {
                Button {
                    vm.removeAllWrongLetters()
                    checkMessage = nil
                    bannerMessage = nil
                    restoreBoardFocus()
                } label: {
                    Label("Remove \(wrongCount) Wrong", systemImage: "eraser.fill")
                        .foregroundStyle(GameFeedbackColor.wrong(colorBlind: colorBlind))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(GameFeedbackColor.wrong(colorBlind: colorBlind).opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(wrongCount) wrong letters")
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .font(.caption.weight(.semibold).monospacedDigit())
        .animation(.snappy, value: wrongCount > 0)
    }

    /// The Check result or the board-full note, over the bottom of the board for a few seconds,
    /// so it never pushes the board or keyboard around. Tap to close it sooner.
    @ViewBuilder
    private var messageBanner: some View {
        if let bannerMessage {
            Text(bannerMessage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(vm.isFilledWithMistakes ? .orange : .primary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(8)
                .onTapGesture { self.bannerMessage = nil }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityAddTraits(.isStaticText)
        }
    }

    /// Hints, Check, pencil mode, zoom and the clue list, in one slim row.
    private var iPhoneToolRow: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 6) {
                Button("Letter", systemImage: "character.cursor.ibeam") {
                    vm.revealLetter()
                    restoreBoardFocus()
                }
                .disabled(!vm.canUseLetterHint)
                .buttonStyle(.gameHint(tint: Self.tint))
                .accessibilityLabel("Reveal a letter")

                Button("Word", systemImage: "text.cursor") {
                    vm.revealWord()
                    restoreBoardFocus()
                }
                .disabled(!vm.canUseWordHint)
                .buttonStyle(.gameHint(tint: Self.tint))
                .accessibilityLabel("Reveal the current word")

                Button(checkButtonTitle, systemImage: "checkmark.circle.fill") {
                    checkPuzzle()
                    restoreBoardFocus()
                }
                .buttonStyle(.glassProminent)
                .tint(vm.isFilledWithMistakes ? .orange : Self.tint)

                Button("Pencil", systemImage: vm.isPencilMode ? "pencil.circle.fill" : "pencil.circle") {
                    vm.isPencilMode.toggle()
                    restoreBoardFocus()
                }
                .tint(vm.isPencilMode ? Self.tint : nil)
                .accessibilityLabel("Pencil mode")
                .accessibilityValue(vm.isPencilMode ? "On" : "Off")

                if let puzzle = vm.puzzle, canZoom(puzzle) {
                    Button(isZoomed ? "Zoom Out" : "Zoom In", systemImage: isZoomed ? "minus.magnifyingglass" : "plus.magnifyingglass") {
                        setZoomed(!isZoomed)
                    }
                    .labelStyle(.iconOnly)
                }

                Button("Clues", systemImage: "list.bullet") {
                    showsClueSheet = true
                }
                .labelStyle(.iconOnly)
            }
            .font(.subheadline.weight(.semibold))
            .labelStyle(CrosswordHintLabelStyle())
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .buttonStyle(.glass)
            .foregroundStyle(.primary)
        }
    }

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        if handleArrowKey(press.key.character) {
            restoreBoardFocus()
            return .handled
        }

        switch press.key {
        case .delete:
            GameKeyboardEcho.shared.press(.delete)
            vm.deleteBackward()
        case .tab:
            vm.moveToEntry(offset: press.modifiers.contains(.shift) ? -1 : 1)
        case .return:
            if press.modifiers.contains(.command) {
                checkPuzzle()
            } else {
                vm.toggleDirection()
            }
        case .space:
            vm.toggleDirection()
        case .escape:
            if selectedPassage != nil {
                selectedPassage = nil
            } else if confirmReveal {
                confirmReveal = false
            } else {
                return .ignored
            }
        default:
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty,
                  let letter = press.characters.first,
                  letter.isLetter else { return .ignored }
            GameKeyboardEcho.shared.pressLetters(in: String(letter))
            vm.type(letter)
        }
        restoreBoardFocus()
        return .handled
    }

    /// Arrow-key characters use the standard function-key scalar values on iPadOS.
    private func handleArrowKey(_ character: Character) -> Bool {
        switch character {
        case "\u{F700}":
            vm.moveSelection(rowDelta: -1, columnDelta: 0)
        case "\u{F701}":
            vm.moveSelection(rowDelta: 1, columnDelta: 0)
        case "\u{F702}":
            vm.moveSelection(rowDelta: 0, columnDelta: -1)
        case "\u{F703}":
            vm.moveSelection(rowDelta: 0, columnDelta: 1)
        default:
            return false
        }
        return true
    }

    private func checkPuzzle() {
        let wrong = vm.checkPuzzle()
        checkMessage = wrong == 0
            ? String(localized: "No mistakes so far.")
            : String(localized: "\(wrong) letters to fix.")
        bannerMessage = checkMessage
        if let checkMessage {
            AccessibilityNotification.Announcement(checkMessage).post()
        }
    }

    private func restoreBoardFocus() {
        guard vm.phase == .playing else { return }
        keyboardFocusRequestID &+= 1
        Task { @MainActor in
            await Task.yield()
            isBoardFocused = true
        }
    }

    private func dismissPresentedContent() {
        if selectedPassage != nil {
            selectedPassage = nil
        } else if confirmReveal {
            confirmReveal = false
        }
        restoreBoardFocus()
    }

    private var clueBar: some View {
        // One container so the clue panel and arrow buttons blend as a single glass group.
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                clueArrow("Previous clue", systemImage: "chevron.left", offset: -1)
                clueText
                clueArrow("Next clue", systemImage: "chevron.right", offset: 1)
            }
        }
    }

    private var directionButtonAccessibilityLabel: String {
        switch (vm.direction, vm.canToggleDirection) {
        case (.across, true):
            String(localized: "Across. Switch to Down")
        case (.down, true):
            String(localized: "Down. Switch to Across")
        case (.across, false):
            String(localized: "Across. No Down answer at this square")
        case (.down, false):
            String(localized: "Down. No Across answer at this square")
        }
    }

    private func clueArrow(_ title: LocalizedStringKey, systemImage: String, offset: Int) -> some View {
        Button(title, systemImage: systemImage) {
            vm.moveToEntry(offset: offset)
            restoreBoardFocus()
        }
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 32, height: 32)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
    }

    /// The current clue, with the direction and Scripture buttons beside its label so the clue
    /// itself gets the full width. Long clues wrap to three lines and then shrink slightly.
    private var clueText: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let entry = vm.currentEntry {
                HStack(spacing: 6) {
                    Text(entry.label)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button(
                        vm.direction == .across ? "Across" : "Down",
                        systemImage: vm.direction == .across ? "arrow.left.and.right" : "arrow.up.and.down"
                    ) {
                        vm.toggleDirection()
                        restoreBoardFocus()
                    }
                    .disabled(!vm.canToggleDirection)
                    .accessibilityLabel(directionButtonAccessibilityLabel)
                    if let reference = PassageReferenceParser.firstPassage(in: entry.reference) {
                        Button("Scripture Hint", systemImage: "book") { selectedPassage = reference }
                            .accessibilityHint("Shows the verse behind this clue")
                    }
                }
                .labelStyle(.iconOnly)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .tint(.primary)

                Button {
                    vm.toggleDirection()
                    restoreBoardFocus()
                } label: {
                    Text(entry.clue)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Switches between Across and Down")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .rect(cornerRadius: AppDesignMetrics.cardCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: AppDesignMetrics.cardCornerRadius)
                .stroke(.primary.opacity(0.12), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.10), radius: 3, y: 1)
    }

    private var checkButtonTitle: LocalizedStringKey {
        if vm.isFilledWithMistakes, !vm.wrongCells.isEmpty {
            "Check \(vm.wrongCells.count) mistakes"
        } else {
            "Check"
        }
    }

    private func keyboard(keyHeight: CGFloat) -> some View {
        CrosswordKeyboardView(
            keyHeight: keyHeight,
            onLetter: {
                vm.type($0)
                restoreBoardFocus()
            },
            onDelete: {
                vm.deleteBackward()
                restoreBoardFocus()
            }
        )
    }

    private func clueList(_ puzzle: CrosswordPuzzle) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            clueSection("Across", entries: puzzle.acrossEntries)
            clueSection("Down", entries: puzzle.downEntries)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func clueSection(_ title: LocalizedStringKey, entries: [CrosswordPuzzle.Entry]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(entries) { entry in
                let isCurrent = entry == vm.currentEntry
                let isFilled = entry.cells.allSatisfy { vm.guesses[$0] != nil }
                Button {
                    vm.select(entry)
                    showsClueSheet = false
                    restoreBoardFocus()
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(entry.number)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .frame(minWidth: 24, alignment: .trailing)
                        Text(entry.clue)
                            .font(.subheadline)
                            .strikethrough(isFilled, color: .secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if isFilled {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Self.tint)
                                .transition(.scale.combined(with: .opacity))
                                .accessibilityLabel("Entry filled")
                        }
                    }
                    .foregroundStyle(isFilled ? .secondary : .primary)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 6)
                    .background(isCurrent ? Self.tint.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(entry.label): \(entry.clue)"))
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
    }

    // MARK: - Results

    private func resultCard(_ puzzle: CrosswordPuzzle, pinsNewPuzzle: Bool) -> some View {
        CrosswordResultView(
            vm: vm,
            puzzle: puzzle,
            pinsNewPuzzle: pinsNewPuzzle,
            onNextPuzzle: startPuzzle,
            onOpenPassage: { selectedPassage = $0 }
        )
    }
}

#Preview("Start") {
    NavigationStack { CrosswordGameView() }
}

#if DEBUG
#Preview("Playing") {
    let vm = CrosswordGameViewModel(defaults: UserDefaults(suiteName: "CrosswordPreview") ?? .standard, recordsStats: false)
    let clues = GameDataLoaders.loadCrosswordClues().filter { $0.difficulty == "easy" }
    if let puzzle = CrosswordGenerator.generate(from: clues, preferredSize: 9) {
        vm.begin(with: puzzle)
        for letter in "ABC" { vm.type(letter) }
    }
    return NavigationStack { CrosswordGameView(viewModel: vm) }
}
#endif
