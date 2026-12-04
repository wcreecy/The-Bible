import GameController
import SwiftUI

struct CrosswordGameView: View {
    @Environment(\.gameColorBlindMode) var colorBlind
    static let title: LocalizedStringKey = "Crossword"
    static let systemImage = "squareshape.split.3x3"
    static let tint = Color.orange.mix(with: .red, by: 0.35)

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @State var vm = CrosswordGameViewModel()
    @State var confirmReveal = false
    @State var checkMessage: String?
    @State var selectedPassage: PassageReference?
    /// iPhone: a brief message over the board after Check, or when the board fills with mistakes.
    @State var bannerMessage: String?
    @FocusState var isBoardFocused: Bool
    @State var keyboardFocusRequestID = 0
    @State var showsTouchKeyboard = true
    /// iPhone: the full clue list, opened from the Clues button.
    @State var showsClueSheet = false
    /// iPhone: the board zoomed in around the selected square.
    @State var isZoomed = false
    @State var boardScroll = ScrollPosition()
    /// The verse shown after an answer is finished, when that setting is on.
    @State private var completedVerse: GameVerse?

    static let zoomScale: CGFloat = 1.8

    private static let scrollTopID = "crosswordTop"

    init() {}

    #if DEBUG
    /// Lets previews open straight into a round.
    fileprivate init(viewModel: CrosswordGameViewModel) {
        _vm = State(initialValue: viewModel)
    }
    #endif
    var isPad: Bool { horizontalSizeClass == .regular }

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

    func checkPuzzle() {
        let wrong = vm.checkPuzzle()
        checkMessage = wrong == 0
            ? String(localized: "No mistakes so far.")
            : String(localized: "\(wrong) letters to fix.")
        bannerMessage = checkMessage
        if let checkMessage {
            AccessibilityNotification.Announcement(checkMessage).post()
        }
    }

    func restoreBoardFocus() {
        guard vm.phase == .playing else { return }
        keyboardFocusRequestID &+= 1
        Task { @MainActor in
            await Task.yield()
            isBoardFocused = true
        }
    }

    func dismissPresentedContent() {
        if selectedPassage != nil {
            selectedPassage = nil
        } else if confirmReveal {
            confirmReveal = false
        }
        restoreBoardFocus()
    }

    // MARK: - Results

    func resultCard(_ puzzle: CrosswordPuzzle, pinsNewPuzzle: Bool) -> some View {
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
