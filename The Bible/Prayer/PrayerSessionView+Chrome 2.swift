import SwiftUI

// The controls over the pages (close, timer, menu, and the next-page arrow), the time-up
// banner, the summary, and the sheets the menu opens.
extension PrayerSessionView {
    // MARK: Top bar

    var topBar: some View {
        HStack(spacing: 12) {
            Button {
                if showsTimer {
                    isConfirmingEnd = true
                } else {
                    finish()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .accessibilityLabel("End prayer time")

            Spacer()

            if showsTimer {
                timerChip
            }

            sessionMenu
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    var timerChip: some View {
        Button {
            Haptics.selection()
            withAnimation(.snappy) { hidesTimer.toggle() }
        } label: {
            if hidesTimer {
                Image(systemName: "timer")
                    .font(.headline)
            } else {
                Label {
                    Text(timer.isPaused ? "Paused" : TimeFormatters.compactClock(timer.remainingSeconds))
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                } icon: {
                    Image(systemName: timer.isPaused ? "pause.fill" : "timer")
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .accessibilityLabel(hidesTimer ? "Show time remaining" : "Time remaining")
        .accessibilityValue(hidesTimer ? "" : TimeFormatters.compactClock(timer.remainingSeconds))
        .accessibilityHint(hidesTimer ? "" : "Hides the countdown")
    }

    var sessionMenu: some View {
        Menu {
            if let topic = currentTopic, !plan.isStarter {
                Section(topic.title) {
                    if !progress.isAnswered(topic) {
                        Button("Mark Answered", systemImage: "checkmark.seal") {
                            markAnswered(topic)
                        }
                    }
                    Button("Edit Topic", systemImage: "pencil") {
                        sheet = .edit(topic)
                    }
                    Button("Skip for Now", systemImage: "forward") {
                        skip(topic)
                    }
                    Button("Skip Today", systemImage: "moon.zzz") {
                        skip(topic, untilTomorrow: true)
                    }
                    Button("Archive", systemImage: "archivebox") {
                        archive(topic)
                    }
                }
            }
            Section {
                Button("New Prayer Note", systemImage: "square.and.pencil") {
                    sheet = .reflection(nil, topic: currentTopic)
                }
                Button("Add Prayer", systemImage: "plus.circle") { sheet = .add }
                Button("Prayer List", systemImage: "list.bullet") { sheet = .list }
                Button("Answered", systemImage: "checkmark.circle") { sheet = .answered }
                Button("Prayer Reminder", systemImage: "bell") { sheet = .reminder }
            }
            if showsTimer {
                Section {
                    Button(timer.isPaused ? "Resume Timer" : "Pause Timer",
                           systemImage: timer.isPaused ? "play" : "pause") {
                        timer.togglePause()
                    }
                    Button(hidesTimer ? "Show Time Remaining" : "Hide Time Remaining",
                           systemImage: hidesTimer ? "eye" : "eye.slash") {
                        hidesTimer.toggle()
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.headline)
                .frame(height: 22)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("Prayer options")
    }

    // MARK: Next-page arrow

    /// The page being shown, counting the welcome page before the scroll position is known.
    var currentPageIndex: Int {
        pages.firstIndex { $0.id == currentPage } ?? 0
    }

    /// Every page but the closing one, where Amen is the way on, and the Be Still page until
    /// it has been still a moment.
    var hasNextPage: Bool {
        guard currentPageIndex + 1 < pages.count else { return false }
        if currentPage == Page.listen.id {
            return listenArrowIsReady || isVoiceOverRunning
        }
        return true
    }

    /// One arrow for every page: it shows that the pages scroll and moves to the next one.
    /// Swiping does the same, and swiping down goes back. Shown only while `hasNextPage`.
    var nextPageArrow: some View {
        let pageIDs = pages.map(\.id)
        let index = currentPageIndex
        return Button {
            guard index + 1 < pageIDs.count else { return }
            goToPage(pageIDs[index + 1])
        } label: {
            Image(systemName: "chevron.down")
                .font(.headline)
                .symbolEffect(.bounce.down, value: arrowHintCount)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        // Out of the way while the pages move, back once they settle. Not tappable meanwhile,
        // so a quick second tap can't skip a topic.
        .opacity(isScrolling ? 0 : 1)
        .allowsHitTesting(!isScrolling)
        .accessibilityLabel("Next")
        .accessibilityValue("Page \(index + 1) of \(pageIDs.count)")
        .accessibilityAction(named: "Previous") {
            guard index > 0 else { return }
            goToPage(pageIDs[index - 1])
        }
        .accessibilityIdentifier("prayerSessionNextButton")
    }

    var timeUpBanner: some View {
        Label("Your time is up. Take as long as you need.", systemImage: "hourglass")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect()
            .padding(.horizontal)
            .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Summary

    var summaryView: some View {
        PrayerSessionSummaryView(
            isStarter: plan.isStarter,
            prayedTopics: progress.prayedTopics,
            secondsPrayed: summarySecondsPrayed,
            secondsToday: summarySecondsToday,
            startedAt: progress.startedAt,
            keptIDs: $progress.keptIDs,
            onWrite: { sheet = .reflection(nil, topic: nil) },
            onOpenReflection: { sheet = .reflection($0, topic: nil) },
            onDone: closeSummary
        )
    }

    // MARK: Sheets

    @ViewBuilder
    func sheetContent(_ sheet: SessionSheet) -> some View {
        switch sheet {
        case .add:
            NavigationStack { PrayerTopicEditorView() }
        case .edit(let topic):
            NavigationStack { PrayerTopicEditorView(topic: topic) }
        case .list:
            NavigationStack {
                PrayerListView(showsStartButton: false)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { self.sheet = nil }
                        }
                    }
            }
        case .answered:
            NavigationStack {
                AnsweredPrayersView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { self.sheet = nil }
                        }
                    }
            }
        case .reminder:
            PrayerRemindersSheet()
        case .passage(let reference):
            ScripturePassageSheet(reference: reference)
        case .reflection(let note, let topic):
            NavigationStack {
                UserNoteEditorView(
                    existingNote: note,
                    defaultCategory: .prayer,
                    prefill: note == nil ? reflectionPrefill(topic: topic) : nil
                )
            }
        }
    }

    /// A new prayer note's title: the topic it was written on, or just "Prayer", and the day.
    /// Its draft is kept per prayer and topic, so closing the editor doesn't lose it.
    private func reflectionPrefill(topic: PrayerTopic?) -> UserNotePrefill {
        let day = progress.startedAt.formatted(.dateTime.month(.abbreviated).day())
        let started = Int(progress.startedAt.timeIntervalSince1970)
        return UserNotePrefill(
            id: "prayerReflection.\(started).\(topic?.identifier ?? "session")",
            title: topic.map { "\($0.title) · \(day)" } ?? String(localized: "Prayer · \(day)"),
            body: "",
            passageReference: ""
        )
    }
}
