import SwiftUI

// The board itself, zooming, and the iPad playing layout with its side panel.
extension CrosswordGameView {
    // MARK: - Playing

    func ipadPlayingViewport(_ puzzle: CrosswordPuzzle) -> some View {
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
    func gameArea(_ puzzle: CrosswordPuzzle) -> some View {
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

    func board(_ puzzle: CrosswordPuzzle) -> some View {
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
    func canZoom(_ puzzle: CrosswordPuzzle) -> Bool {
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

    func setZoomed(_ zoomed: Bool) {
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
}
