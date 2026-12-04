import SwiftUI

// The iPhone playing layout: status row, current clue, tools, keyboard, and the clue list.
extension CrosswordGameView {
    // MARK: - iPhone

    /// iPhone play: time and progress, the board, then the current clue, tools and keyboard
    /// pinned at the bottom, with nothing to scroll. The full clue list opens as a sheet.
    ///
    /// The clue, tools and keyboard always get the height they need (a long clue wraps instead of
    /// spilling over the tools), and the board shrinks to fit what's left.
    func iPhonePlayingLayout(_ puzzle: CrosswordPuzzle) -> some View {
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

    func keyboard(keyHeight: CGFloat) -> some View {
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

    func clueList(_ puzzle: CrosswordPuzzle) -> some View {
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
}
