import SwiftUI
import GameController
#if canImport(UIKit)
import UIKit
#endif

struct WordleView: View {
    // MARK: - Mode
    enum Mode: String, CaseIterable, Identifiable {
        case daily = "Daily"
        case practice = "Practice"

        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .daily: "Daily"
            case .practice: "Practice"
            }
        }

        var icon: String {
            switch self {
            case .daily: "calendar"
            case .practice: "arrow.clockwise"
            }
        }
    }

    // MARK: - Key state
    typealias KeyState = WordleKeyState

    // MARK: - State
    @State private var vm: WordleGameViewModel
    /// Set while playing a review round, for Review Again.
    @Environment(\.reviewRoundContext) private var reviewRound

    init(reviewWords: [String] = [], challenge: WordChallenge? = nil) {
        _vm = State(initialValue: WordleGameViewModel(reviewWords: reviewWords, challenge: challenge))
    }

    /// Practice goes on to another word, and a review to its next missed word. A friend's
    /// challenge is a single word.
    private var canPlayNextWord: Bool {
        if vm.isChallengeRound { return false }
        return vm.isReviewRound ? vm.hasNextReviewWord : !vm.isDailyRound
    }

    /// The challenge being sent to a friend, shown in the system share sheet.
    @State private var challengeShare: AppLinkShareRequest?

    // Global Auto‑Win debug toggle
    private var debugAutoWinEnabled: Bool { DebugOptions.autoWinEnabled }
    @AppStorage(AppStorageKey.contextualTipsEnabled) private var contextualTipsEnabled = false
    /// Orange and blue instead of green and yellow, on the board, the keyboard and the share grid.
    /// Shared with every game and also set in Settings > Games, so it's read live.
    @AppStorage(AppStorageKey.gameColorBlindMode) private var colorBlindMode = false
    /// Watched so the Daily lock updates when another device finishes the puzzle through iCloud.
    @AppStorage(AppStorageKey.wordleDailyCompletedDay) private var dailyCompletedDay = ""
    /// Today's local day key, refreshed at midnight and when the app returns, so the Daily
    /// unlocks without leaving the screen.
    @State private var todayKey = GameStats.localDayKey(for: Date())

    private var dailyCompletedToday: Bool { dailyCompletedDay == todayKey }

    @State private var showsOnScreenKeyboard: Bool = true
    @State private var showsBoardCardSecond: Bool = false
    @State private var hardwareKeyboardConnected: Bool = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// Height of the tip banner above the game (0 once dismissed), so the iPad layout
    /// leaves room for it.
    @State private var tipHeight: CGFloat = 0
    /// Height of the scoreboard on phones, measured so the board and keyboard can be sized
    /// to fit above the tab bar.
    @State private var compactScoreboardHeight: CGFloat = 0

    // confirmation for reveal
    @State private var confirmReveal: Bool = false

    // MARK: - Spell-check language for guess validation

    // MARK: - Curated answers (WORDCuratedWordList.json)

    /// The verse opened from the result card.
    @State private var selectedPassage: PassageReference?
    @State private var showsVerseHint = false

  var body: some View {
    GeometryReader { geometry in
      let usesWideLayout = vm.started && geometry.size.width >= 900
      let usesCompactPhoneLayout = vm.started && geometry.size.width < 600
      let compactSizes = compactGameSizes(
        availableHeight: geometry.size.height
          - (contextualTipsEnabled && tipHeight > 0 ? tipHeight + 12 : 0),
        availableWidth: geometry.size.width
      )
      let lettersInWord = WordleGameViewModel.alphabet.filter {
        vm.keyboardStates[$0] == .correct || vm.keyboardStates[$0] == .present
      }
      let showsKeyboardCard = vm.roundOver || showsOnScreenKeyboard || !hardwareKeyboardConnected

      ScrollView(.vertical) {
        VStack(spacing: 12) {
          if contextualTipsEnabled {
            ContextualTipView(
              id: "wordle.reuseLetter",
              title: "Reuse a correct letter",
              message: "Tap a correctly placed letter from an earlier guess to reuse it in your current guess.",
              systemImage: "hand.tap"
            )
            .padding(.horizontal)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tipHeight = $0 }
          }

          if !vm.started {
            if vm.isChallengeRound {
              // A friend's word starts on its own once the word list is ready.
              ProgressView()
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
              startScreen()
            }
          } else {
            Color.clear
              .frame(width: 0, height: 0)
              .gameKeyboardInput(
                isActive: !vm.roundOver && !confirmReveal && selectedPassage == nil && !showsVerseHint
              ) { press in
                switch press.key {
                case .delete: vm.deleteLetter()
                case .return:
                  if vm.isCurrentRowFull() { vm.submitGuess() }
                default:
                  guard let letter = press.characters.first, letter.isLetter else { return .ignored }
                  vm.tapLetter(letter)
                }
                return .handled
              }

            WordGameResponsiveLayout(
              usesWideLayout: usesWideLayout,
              // Height left for the game: minus the scroll padding (24), the gap after the
              // hidden key-capture view (12), and the tip banner with its gap when shown.
              availableHeight: geometry.size.height - 24 - 12
                - (contextualTipsEnabled && tipHeight > 0 ? tipHeight + 12 : 0),
              showsKeyboardCard: showsKeyboardCard,
              allowsKeyboardVisibilityToggle: hardwareKeyboardConnected,
              showsBoardCardSecond: showsBoardCardSecond,
              toggleKeyboardCard: {
                showsOnScreenKeyboard.toggle()
              },
              swapCards: {
                showsBoardCardSecond.toggle()
              }
            ) {
              if let challenge = vm.challenge {
                WordChallengeBanner(challenge: challenge)
                  // Clear of the tinted panel behind the board on phones.
                  .padding(.bottom, 8)
                  .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { compactScoreboardHeight = $0 }
              } else {
              GameScoreboardCard(
                currentCorrect: vm.score,
                currentAnswered: vm.answered,
                currentStreak: vm.isDailyRound ? vm.currentStreak : vm.practiceStreak,
                game: .wordle,
                wordMode: vm.roundHardMode ? .hard : .normal,
                style: usesWideLayout ? .dashboard : .compact
              )
              .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { compactScoreboardHeight = $0 }
              }
            } board: {
              VStack(alignment: .trailing, spacing: 4) {
                boardView(
                  tileSize: usesWideLayout && !(vm.roundOver || showsOnScreenKeyboard)
                    ? 68
                    : (usesCompactPhoneLayout ? compactSizes.tile : 48)
                )
              }
              #if canImport(UIKit)
              // On iPad, writing a word with Apple Pencil anywhere on the board types it.
              .overlay {
                if horizontalSizeClass == .regular {
                  ScribbleTextCapture(isActive: vm.started && !vm.roundOver) { text in
                    for letter in text where !vm.isCurrentRowFull() {
                      vm.tapLetter(Character(letter.uppercased()))
                    }
                  }
                  .allowsHitTesting(false)
                }
              }
              #endif
            } feedback: {
              VStack(spacing: 10) {
                // Once the round ends, the result card below the board covers the outcome.
                if !vm.roundOver, let msg = vm.message {
                  Text(msg)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.red)
                    .multilineTextAlignment(.center)
                    // On phones the message keeps to its one-line slot below.
                    .lineLimit(usesCompactPhoneLayout ? 1 : nil)
                    .minimumScaleFactor(usesCompactPhoneLayout ? 0.75 : 1)
                } else if !vm.roundOver, vm.canShowVerseHint || vm.verseHintUsed {
                  // Practice only, after the third guess. Shares the message slot, which is
                  // tall enough for it in Practice.
                  Button(vm.verseHintUsed ? "Show Verse Hint" : "Verse Hint", systemImage: "text.quote", action: openVerseHint)
                    .buttonStyle(.gameHint(tint: .mint))
                    .accessibilityHint(vm.verseHintUsed ? "Shows the verse again" : "Shows the answer's verse with the word left out. A win with the hint doesn't count toward your streak.")
                }
              }
              // On phones the message always has its own slot, so the keyboard doesn't
              // jump down when "Not in word list" or the hint appears.
              .frame(height: usesCompactPhoneLayout && !vm.roundOver ? messageSlotHeight : nil)
            } letterTray: {
              // With the keyboard card hidden, the colored keyboard moves into the tray so
              // each letter's result is still shown; it types when tapped, too.
              WordTriedLettersCard(
                lettersInWord: lettersInWord,
                keyStates: vm.keyboardStates,
                letterCopies: vm.letterCopies,
                showsKeyboard: !showsKeyboardCard,
                guessDistribution: vm.roundOver ? nil : WordTrayGuessDistribution(
                  winsByGuess: vm.guessDistribution,
                  averageGuesses: vm.averageGuessesOnWins,
                  currentGuess: min(vm.rowIndex + 1, 6),
                  isDaily: vm.isDailyRound
                )
              ) {
                keyboardView(keyHeight: 44)
              }
            } inputControls: { wideKeyHeight in
              VStack(spacing: usesCompactPhoneLayout ? 6 : 10) {
                if vm.roundOver {
                  endOfRoundActionArea(pinsNextWord: horizontalSizeClass != nil)
                } else {
                  keyboardView(
                    keyHeight: wideKeyHeight ?? (usesCompactPhoneLayout ? compactSizes.key : 52)
                  )

                  if debugAutoWinEnabled {
                    Button("WIN") {
                      vm.endRound(win: true)
                    }
                    .buttonStyle(ModernPillButtonStyle(tint: .red))
                    .controlSize(.large)
                    .accessibilityLabel("Win this round")
                  }
                }
              }
            }
          }
        }
        .padding(.top, 8)
        .padding(.bottom, usesCompactPhoneLayout ? 0 : 16)
      }
      .defaultScrollAnchor(.top)
      // The lobby can be scrolled to reach Start. Give the game a fresh scroll view
      // so that offset doesn't hide its scoreboard or lift the keyboard off the tab bar.
      .id(vm.started)
    }
    .tabBarContentClearance()
    .environment(\.gameColorBlindMode, colorBlindMode)
    .pinnedGameActionButton(
      isShown: horizontalSizeClass != nil && vm.roundOver && canPlayNextWord
    ) {
      Button("Next Word", systemImage: "arrow.right") {
        vm.startNewRound(practice: true)
      }
      .buttonStyle(GameProminentButtonStyle(tint: .mint))
    }
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        if vm.started {
          GameNavigationTitle(.wordle)
        }
      }
      ToolbarItem(placement: .topBarTrailing) {
        if vm.started && !vm.roundOver {
          GameOptionsMenu(gameTitle: "WORD") {
            confirmReveal = true
          }
        }
      }
    }
    .task {
      hardwareKeyboardConnected = GCKeyboard.coalesced != nil
      showsOnScreenKeyboard = !hardwareKeyboardConnected
    }
    .task {
      await WordleGameViewModel.prewarmAnswerBank()
      vm.isAnswerBankPrepared = true
      if vm.isChallengeRound && !vm.started {
        vm.startNewRound(practice: true)
      }
    }
    .task {
      for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged) {
        todayKey = GameStats.localDayKey(for: Date())
      }
    }
    .task {
      for await _ in NotificationCenter.default.notifications(named: .GCKeyboardDidConnect) {
        hardwareKeyboardConnected = true
        showsOnScreenKeyboard = false
      }
    }
    .task {
      for await _ in NotificationCenter.default.notifications(named: .GCKeyboardDidDisconnect) {
        hardwareKeyboardConnected = false
        showsOnScreenKeyboard = true
      }
    }
    // Time away from the app doesn't count toward the solve time.
    .onAppActiveChange { isActive in
      if isActive {
        todayKey = GameStats.localDayKey(for: Date())
      }
      guard vm.started, !vm.roundOver else { return }
      if isActive {
        vm.roundClock.resume()
      } else {
        vm.roundClock.pause()
        // Keeps the solve time so far if the app is closed from the background.
        vm.saveProgress()
      }
    }
    // Leaving mid-round keeps the board and the time so far for next time.
    .onDisappear {
      vm.saveProgress()
    }
    .sheet(item: $selectedPassage) { reference in
      ScripturePassageSheet(reference: reference)
    }
    .sheet(isPresented: $showsVerseHint) {
      verseHintSheet
    }
    // Double-tap submits a full row, or goes on to the next Practice word once the round is over.
    .gamePencilActions(isEnabled: vm.started, onDoubleTap: pencilDoubleTapAction) {
      if vm.roundOver {
        if canPlayNextWord {
          Button("Next Word", systemImage: "arrow.right") { vm.startNewRound(practice: true) }
        }
      } else {
        if vm.canShowVerseHint || vm.verseHintUsed {
          Button("Verse Hint", systemImage: "text.quote", action: openVerseHint)
        }
        GameGiveUpButton { confirmReveal = true }
      }
    }
        .gameGiveUpConfirmation(
            "Give up this word?",
            isPresented: $confirmReveal,
            message: "The word will be shown and this round counts as a loss."
        ) {
            guard !vm.roundOver else { return }
            vm.didWin = false
            vm.endRound(win: false)
        }
        // Seed session streaks from persistent values so they survive navigation/relaunch
        .onAppear {
            // Daily streaks count consecutive solved days, derived from the synced solved-days map.
            vm.currentStreak = GameStats.shared.wordleDailyWinStreak()
            vm.currentBestStreak = max(vm.currentBestStreak, vm.persistentStreak.best)
            vm.practiceStreak = vm.practicePersistentStreak.current
            vm.practiceBestStreak = vm.practicePersistentStreak.best
        }
    }

    // MARK: - Start screen
    @ViewBuilder
    private func startScreen() -> some View {
        VStack(spacing: 16) {
            Spacer(minLength: 24)
            Text("Guess the 5‑letter word in 6 tries.\nUse the on‑screen keyboard or a connected keyboard.")
                .gameStartDescriptionStyle(for: .wordle)

            // A review plays its missed words, never a saved round or today's Daily.
            let resumesRound = !vm.isReviewRound
                && vm.isAnswerBankPrepared
                && vm.hasRoundToResume(practice: vm.mode == .practice)
                && (vm.mode == .practice || !dailyCompletedToday)
            GameSplashLaunchLayout(
                tint: .mint,
                isStartEnabled: vm.isAnswerBankPrepared
                    && (vm.isReviewRound || vm.mode != .daily || !dailyCompletedToday),
                startTitle: resumesRound ? "Resume" : "Start Game",
                startSubtitle: resumesRound ? "Pick up where you left off." : "Begin your challenge.",
                startAction: { vm.startNewRound(practice: vm.isReviewRound || vm.mode == .practice) }
            ) {
                GameLobbyPreview(kind: .wordle)
            } configuration: {
                WordSetupControls(
                    mode: $vm.mode,
                    hardModeEnabled: $vm.hardModeEnabled,
                    colorBlindModeEnabled: $colorBlindMode
                )

                if vm.mode == .daily, !vm.isReviewRound {
                    // Re-read when another device syncs today's result.
                    WordDailyCalendarView(
                        results: WordleGameViewModel.dailyResults(),
                        todayKey: todayKey
                    )
                    .id(dailyCompletedDay)
                }

                if vm.mode == .daily && dailyCompletedToday && !vm.isReviewRound {
                    Label(
                        "Daily completed. Come back tomorrow.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                    .padding(12)
                    .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    // Shares the finished Daily, as from the end of the round.
                    if let text = todayDailyShareText {
                        AppLinkShareButton(title: "Share Result", text: text) {
                            Label("Share Today's Result", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(ModernPillButtonStyle(tint: .mint))
                    }
                }
            } facts: {
                // Game type, difficulty, and how many puzzles can be played today.
                let allowsUnlimitedPlays = vm.mode == .practice
                if vm.isReviewRound {
                    GameSplashFacts(
                        first: ("arrow.clockwise.heart.fill", String(localized: "\(vm.reviewWords.count) words"), String(localized: "This review")),
                        second: (
                            vm.hardModeEnabled ? "flame" : "circle",
                            vm.hardModeEnabled ? String(localized: "Hard") : String(localized: "Normal"),
                            String(localized: "Difficulty")
                        ),
                        third: ("square.grid.3x2", "6", String(localized: "Guesses each"))
                    )
                } else {
                    GameSplashFacts(
                        first: (vm.mode.icon, String(localized: vm.mode.title), String(localized: "Game type")),
                        second: (
                            vm.hardModeEnabled ? "flame" : "circle",
                            vm.hardModeEnabled ? String(localized: "Hard") : String(localized: "Normal"),
                            String(localized: "Difficulty")
                        ),
                        third: (
                            allowsUnlimitedPlays ? "infinity" : "1.circle",
                            allowsUnlimitedPlays ? String(localized: "Unlimited") : String(localized: "Once"),
                            String(localized: "Plays today")
                        )
                    )
                }
            }
            Spacer(minLength: 24)
        }
        .gameStartScreenStyle()
    }

    // MARK: - Board helpers (composition with pinned letters)

    // MARK: - Board
    private func boardView(tileSize: CGFloat) -> some View {
        WordleBoardView(
            guesses: vm.guesses,
            evaluations: vm.evaluations,
            activeRow: vm.composedCurrentRow(),
            rowIndex: vm.rowIndex,
            isRoundOver: vm.roundOver,
            pinned: $vm.pinned,
            nextInputColumn: vm.nextAvailableColumn(),
            tileSize: tileSize,
            onReuseCorrectLetter: vm.reuseCorrectLetter
        )
    }

    // MARK: - Phone sizing

    /// Tile and key sizes that fit the scoreboard, board, and whole keyboard (including the
    /// Enter row) above the tab bar on a phone. Taller phones grow tiles and keys together to
    /// use the extra height; shorter ones shrink them, but keys never get too small to tap.
    /// Height of the one-line message slot between the board and the keyboard on phones.
    private static let compactMessageHeight: CGFloat = 20

    /// The message slot on phones: one line in the Daily, and tall enough for the Verse Hint
    /// button in Practice, so the board and keyboard never move during a round.
    private var messageSlotHeight: CGFloat {
        vm.isDailyRound ? Self.compactMessageHeight : 40
    }

    /// How far the keyboard may extend into the 80 points `tabBarContentClearance()` keeps
    /// clear. The system safe area already ends at the top of the tab bar, so that space is
    /// empty here; this uses most of it and leaves a 16-point gap above the tab bar.
    private static let compactTabBarAllowance: CGFloat = 64

    /// Taller phones (such as the Pro Max) grow tiles and keys from the full sizes so the
    /// game fills the screen down to the tab bar, up to these limits.
    private static let compactMaxTile: CGFloat = 60
    private static let compactMaxKey: CGFloat = 50

    private func compactGameSizes(availableHeight: CGFloat, availableWidth: CGFloat) -> (tile: CGFloat, key: CGFloat) {
        let fullTile: CGFloat = 42
        let fullKey: CGFloat = 40
        guard compactScoreboardHeight > 0 else { return (fullTile, fullKey) }

        // Top padding (8), the three gaps between scoreboard, board, message and keyboard
        // (3 × 12), the message slot, and the gap after the hidden key-capture view when a
        // hardware keyboard is connected. The allowance gives back the tab bar clearance.
        let reserved = 8 + compactScoreboardHeight + 36 + messageSlotHeight
            + (hardwareKeyboardConnected ? 12 : 0)
            - Self.compactTabBarAllowance
        // Keyboard: 4 rows of (key + 16 padding), 3 gaps of 8, and 6 of top padding.
        let keyboardFixed: CGFloat = 4 * 16 + 3 * 8 + 6
        let fullSize = 6 * fullTile + 4 * fullKey

        // Scales both by the same proportion so the board and keyboard stay balanced: down on
        // short phones (keys never too small to tap), up on tall ones.
        func sizes(boardGap: CGFloat) -> (tile: CGFloat, key: CGFloat) {
            // Board: 6 tiles and 5 gaps.
            let budget = availableHeight - reserved - keyboardFixed - 5 * boardGap
            let scale = max(0, budget) / fullSize
            // Five tiles and four gaps must also fit between the 16-point side margins.
            let widthLimit = ((availableWidth - 32 - 4 * boardGap) / 5).rounded(.down)
            let tile = min(Self.compactMaxTile, widthLimit, max(32, (fullTile * scale).rounded(.down)))
            let key = min(Self.compactMaxKey, max(33, (fullKey * scale).rounded(.down)))
            return (tile, key)
        }

        // The board's gaps widen once tiles pass a size, so recheck with the wider gaps.
        let narrowGap = WordleBoardView.spacing(forTileSize: fullTile)
        let result = sizes(boardGap: narrowGap)
        let gap = WordleBoardView.spacing(forTileSize: result.tile)
        return gap == narrowGap ? result : sizes(boardGap: gap)
    }

    // MARK: - On-screen keyboard
    private func keyboardView(keyHeight: CGFloat) -> some View {
        WordleKeyboardView(
            keyStates: vm.keyboardStates,
            letterCopies: vm.letterCopies,
            isRoundOver: vm.roundOver,
            isCurrentRowFull: vm.isCurrentRowFull(),
            canDelete: !vm.currentInput.isEmpty,
            keyHeight: keyHeight,
            onLetter: vm.tapLetter,
            onDelete: vm.deleteLetter,
            onEnter: vm.submitGuess
        )
    }

    // MARK: - Input helpers

    // MARK: - Reference preview presentation
    private func presentReferencePreview(_ ref: WordleGameViewModel.VerseRefInfo) {
        selectedPassage = PassageReferenceParser.parse(ref.display)
    }

    /// Double-tap: submit a full row, or start the next Practice word after the round.
    private var pencilDoubleTapAction: (() -> Void)? {
        if vm.roundOver {
            guard canPlayNextWord else { return nil }
            return { vm.startNewRound(practice: true) }
        }
        guard vm.isCurrentRowFull() else { return nil }
        return { vm.submitGuess() }
    }

    // MARK: - Verse hint (Practice only)

    private func openVerseHint() {
        if !vm.verseHintUsed {
            vm.showVerseHint()
        }
        showsVerseHint = vm.verseHint != nil
    }

    private var verseHintSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let verse = vm.verseHint {
                        GameVerseCard(verse: verse)
                    }
                    Text("A win with the verse hint doesn't count toward your Practice streak.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("Verse Hint")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showsVerseHint = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - End-of-round result

    private var resultTitle: String {
        if vm.didWin {
            return vm.rowIndex == 1 ? String(localized: "Solved in 1 guess") : String(localized: "Solved in \(vm.rowIndex) guesses")
        }
        return vm.rowIndex < 6 ? String(localized: "Word revealed") : String(localized: "Out of guesses")
    }

    private var resultFacts: [GameSplashFacts.Fact] {
        [
            ("square.grid.3x2", vm.didWin ? "\(vm.rowIndex)/6" : "X/6", String(localized: "Guesses")),
            ("stopwatch", vm.lastRoundElapsedSeconds.map(formatElapsed) ?? "—", String(localized: "Time")),
            vm.isChallengeRound
                ? ("person.2.fill", String(localized: "Friend"), String(localized: "Puzzle"))
                : vm.isReviewRound
                ? ("arrow.clockwise.heart.fill", String(localized: "\(vm.reviewWordNumber) of \(vm.reviewWords.count)"), String(localized: "Review"))
                : (roundMode.icon, String(localized: roundMode.title), String(localized: "Puzzle")),
            (vm.roundHardMode ? "flame" : "circle", vm.roundHardMode ? String(localized: "Hard") : String(localized: "Normal"), String(localized: "Mode"))
        ]
    }

    /// The type of the round just played, which can differ from the Mode setting (for
    /// example, a resumed Practice round while the setting shows Daily).
    private var roundMode: Mode { vm.isDailyRound ? .daily : .practice }

    private var resultStreak: GamePuzzleStreak {
        vm.isDailyRound
            ? GamePuzzleStreak(current: vm.currentStreak, best: vm.currentBestStreak, isNewBest: vm.isNewBestStreak)
            : GamePuzzleStreak(current: vm.practiceStreak, best: vm.practiceBestStreak, isNewBest: vm.isNewBestStreak)
    }

    private func resultCard() -> some View {
        GamePuzzleResultCard(
            title: resultTitle,
            systemImage: vm.didWin ? "checkmark.seal.fill" : (vm.rowIndex < 6 ? "eye.fill" : "xmark.octagon.fill"),
            tint: vm.didWin ? .green : .red,
            facts: resultFacts,
            // A challenge counts toward no streak, so it shows none.
            streak: vm.isChallengeRound ? nil : resultStreak,
            scripture: vm.roundRef.map { ref in
                GamePuzzleScripture(reference: ref.display, text: ref.text) {
                    presentReferencePreview(ref)
                }
            }
        ) {
            answerTiles

            if let challenge = vm.challenge {
                GamePuzzleResultSection(title: "Your Friend", systemImage: "person.2.fill") {
                    Text(challengeComparison(challenge))
                }
            } else if vm.guessDistribution.contains(where: { $0 > 0 }) {
                GamePuzzleResultSection(title: "Guess Distribution", systemImage: "chart.bar.fill") {
                    WordGuessDistributionView(
                        winsByGuess: vm.guessDistribution,
                        highlightedGuess: vm.didWin ? vm.rowIndex : nil,
                        tint: .green
                    )
                }
            }
        }
    }

    /// The answer spelled out in tiles, green (orange in color-blind mode) when solved and red otherwise.
    private var answerTiles: some View {
        HStack(spacing: 6) {
            ForEach(Array(vm.target.uppercased().enumerated()), id: \.offset) { _, letter in
                Text(String(letter))
                    .font(.title2.weight(.heavy).monospaced())
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        (vm.didWin ? WordleKeyState.correct.fill(colorBlind: colorBlindMode) : GameFeedbackColor.wrong(colorBlind: colorBlindMode)).opacity(0.85),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Answer: \(vm.target)")
    }

    /// Midnight tonight, when the next Daily word is available.
    private var nextDailyDate: Date {
        let calendar = Calendar.autoupdatingCurrent
        let startOfToday = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday.addingTimeInterval(86_400)
    }

    // MARK: - End-of-round action area (replaces keyboard)
    @ViewBuilder
    private func endOfRoundActionArea(pinsNextWord: Bool) -> some View {
        VStack(spacing: 12) {
            resultCard()

            if vm.isChallengeRound {
                // Send the friend how it went; Close at the top returns to the app.
                Button("Send Your Result", systemImage: "arrowshape.turn.up.left.fill") {
                    challengeShare = AppLinkShareRequest(text: challengeReplyText, includesAppLink: false)
                }
                .buttonStyle(GameProminentButtonStyle(tint: .mint))
            } else if vm.isReviewRound && !vm.hasNextReviewWord {
                // The last review word: another review draws a fresh set of missed words.
                if reviewRound?.canReviewAgain == true {
                    Button("Review Again", systemImage: "arrow.clockwise") {
                        reviewRound?.reviewAgain()
                    }
                    .buttonStyle(GameProminentButtonStyle(tint: .mint))
                }
            } else if !vm.isDailyRound {
                // On iPhone and iPad, Next Word is pinned above the tab bar instead.
                if !pinsNextWord {
                    Button("Next Word", systemImage: "arrow.right") {
                        vm.startNewRound(practice: true)
                    }
                    .buttonStyle(GameProminentButtonStyle(tint: .mint))
                }
            } else if dailyCompletedToday {
                // Once midnight passes, `todayKey` changes and this becomes the Play button below.
                Label {
                    Text("Next daily WORD \(Text(nextDailyDate, style: .relative))")
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "calendar.badge.clock")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
            } else {
                // The round finished was an earlier day's Daily, so today's is open.
                Button("Play Today's WORD", systemImage: "calendar") {
                    vm.startNewRound(practice: false)
                }
                .buttonStyle(GameProminentButtonStyle(tint: .mint))
            }

            if vm.isReviewRound && !vm.hasNextReviewWord {
                Label(
                    "Review complete: \(vm.reviewSolvedCount) of \(vm.reviewWords.count) words solved.",
                    systemImage: "arrow.clockwise.heart.fill"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            }

            if let challenge = vm.challengeToSend {
                // A Practice or review word, sent unsolved for a friend to try.
                Button("Challenge a Friend", systemImage: "person.2.fill") {
                    challengeShare = AppLinkShareRequest(text: challenge.invitationText, includesAppLink: true)
                }
                .buttonStyle(GameSecondaryButtonStyle(tint: .mint))
            }

            // Share and Change Settings share a row; they stack only when the text is too
            // large to fit side by side. A challenge has neither: Send Your Result replaces
            // Share, and its settings came with the link.
            if !vm.isChallengeRound {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        shareResultButton
                        changeSettingsButton
                    }
                    VStack(spacing: 12) {
                        shareResultButton
                        changeSettingsButton
                    }
                }
            }
        }
        .sheet(item: $challengeShare) { request in
            ActivityShareSheet(items: request.activityItems) {
                challengeShare = nil
            }
        }
    }

    /// How this round compares with the friend's, for the result card.
    private func challengeComparison(_ challenge: WordChallenge) -> String {
        switch (vm.didWin ? vm.rowIndex : nil, challenge.senderGuesses) {
        case let (mine?, theirs?) where mine < theirs:
            String(localized: "You beat your friend: \(mine)/6 to their \(theirs)/6.")
        case let (mine?, theirs?) where mine == theirs:
            String(localized: "You tied your friend at \(mine)/6.")
        case let (mine?, theirs?):
            String(localized: "Your friend got it in \(theirs)/6; you took \(mine)/6.")
        case (.some, nil):
            String(localized: "You solved the one that stumped your friend!")
        case let (nil, theirs?):
            String(localized: "Your friend got it in \(theirs)/6.")
        case (nil, nil):
            String(localized: "This one stumped you both.")
        }
    }

    /// The reply to the friend who sent the challenge. The word is solved by now, so the grid
    /// gives nothing away.
    private var challengeReplyText: String {
        let headline = if vm.didWin {
            String(localized: "I solved your WORD challenge in \(vm.rowIndex)/6!")
        } else {
            String(localized: "Your WORD challenge stumped me!")
        }
        let comparison = vm.challenge.map(challengeComparison) ?? ""
        return "\(headline) \(comparison)\n\n\(shareGrid)"
    }

    private var shareResultButton: some View {
        AppLinkShareButton(title: "Share Result", text: shareText) {
            Label("Share", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(ModernPillButtonStyle(tint: .mint))
    }

    private var changeSettingsButton: some View {
        Button("Change Settings", systemImage: "slider.horizontal.3") {
            vm.returnToSetup()
        }
        .buttonStyle(GameSecondaryButtonStyle(tint: .mint))
        .lineLimit(1)
    }

    /// Spoiler-free result summary with an emoji grid of the guesses.
    private var shareText: String {
        WordleShare.text(
            dayKey: vm.roundDayKey,
            won: vm.didWin,
            rows: Array(vm.evaluations.prefix(vm.rowIndex)),
            hardMode: vm.roundHardMode,
            verseHintUsed: vm.verseHintUsed,
            colorBlind: colorBlindMode
        )
    }

    /// The guesses as colored squares, one row per guess.
    private var shareGrid: String {
        WordleShare.grid(Array(vm.evaluations.prefix(vm.rowIndex)), colorBlind: colorBlindMode)
    }

    /// Today's finished Daily, shared again from the start screen; nil if it was finished
    /// before its guesses were kept.
    private var todayDailyShareText: String? {
        guard let result = WordleGameViewModel.dailyResults()[todayKey] else { return nil }
        return WordleShare.dailyText(dayKey: todayKey, result: result, colorBlind: colorBlindMode)
    }

  private func formatElapsed(_ s: Int) -> String {
    let seconds = max(0, s)
    let h = seconds / 3600
    let m = (seconds % 3600) / 60
    let sec = seconds % 60
    if h > 0 {
      return String(format: "%d:%02d:%02d", h, m, sec)
    } else {
      return String(format: "%d:%02d", m, sec)
    }
  }
}
