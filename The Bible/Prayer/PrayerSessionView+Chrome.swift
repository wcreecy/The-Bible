import SwiftUI

// The controls over the pages (close, timer, and menu), the time-up banner, the summary,
// and the sheets the menu opens.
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

    var timeUpBanner: some View {
        Label("Your time is up. Take as long as you need.", systemImage: "hourglass")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .glassEffect()
            .padding(.bottom, 24)
            .padding(.horizontal)
            .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: Summary

    var summaryView: some View {
        PrayerSessionSummaryView(
            isStarter: plan.isStarter,
            topics: progress.topics,
            viewedIDs: progress.viewedIDs,
            prayedIDs: progress.prayedIDs,
            startedAt: progress.startedAt,
            confirmedIDs: $progress.confirmedIDs,
            answeredIDs: $progress.answeredIDs,
            keptIDs: $progress.keptIDs,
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
        }
    }
}
