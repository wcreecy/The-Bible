import SwiftUI
import TipKit
import SwiftData
import UIKit
import Foundation

// The Home cards and how they are laid out in one column or as a dashboard.
extension HomeView {
    // MARK: - Content

    @ViewBuilder
    var compactHomeContent: some View {
        homeHeader()
            .frame(maxWidth: .infinity)
        if quickSearchVisible {
            quickSearchCard
        }
        contextualHomeTip
            .frame(maxWidth: .infinity)
        ReadingPlansNewTip(onBrowse: { coordinator.push(.readingPlans) })

        ForEach(layout.visibleOrder) { cardID in
            spotlightableCard(for: cardID)
                .frame(maxWidth: .infinity)
        }

        if customizeButtonVisible {
            customizeHomeLink
        }
    }

    @ViewBuilder
    func dashboardContent(width: CGFloat, availableHeight: CGFloat) -> some View {
        // While editing, the columns stay up even if every card is hidden, so cards can be shown again.
        if showsMinimalHome && !isEditingLayout {
            HomeMinimalQuickActions(
                target: continueReadingTarget,
                onOpenBooks: { switchTo(.bible) },
                onContinueReading: openContinueReading,
                onSearch: { coordinator.push(.search) }
            )
            .frame(minHeight: max(0, availableHeight - 96), alignment: .center)
        } else {
            homeHeader()

            if !isEditingLayout && quickSearchVisible {
                quickSearchCard
            }

            if isEditingLayout {
                HomeEditHint()
            } else {
                contextualHomeTip
                ReadingPlansNewTip(onBrowse: { coordinator.push(.readingPlans) })
            }

            dashboardColumns(width: width)
        }
    }

    private func dashboardColumns(width: CGFloat) -> some View {
        HomeCardColumnsView(
            columns: layout.columns,
            hiddenCards: layout.hidden,
            isEditing: isEditingLayout,
            width: width,
            columnSpacing: 16,
            cardSpacing: 10,
            onMoveAcross: { id, offset in
                updateColumns { $0.moveAcross(id, by: offset) }
            },
            onMoveWithinColumn: { id, offset in
                updateColumns { $0.move(id, by: offset) }
            },
            onToggleHidden: toggleCardHidden,
            onSetVerseOfDayColumnCount: { count in
                updateColumns {
                    $0.setVerseOfDayColumnCount(count)
                }
            }
        ) { cardID in
            spotlightableCard(for: cardID)
        }
    }

    /// A card, identified so Home can scroll to it, and ringed while it's spotlighted.
    func spotlightableCard(for id: HomeCardID) -> some View {
        card(for: id)
            .id(id)
            .spotlightRing(
                spotlightedCard == id,
                shape: RoundedRectangle(cornerRadius: AppDesignMetrics.cardCornerRadius, style: .continuous),
                outset: 4
            )
    }

    @ViewBuilder
    func card(for id: HomeCardID) -> some View {
        switch id {
        case .verseOfDay:
            verseOfDayCard
        case .dailyFocus:
            DailyFocusCard(
                focus: focusVM,
                liveActivitiesEnabled: liveActivitiesEnabled,
                onEnableLiveActivities: {
                    AppRouter.shared.open(.settings)
                }
            )
        case .timer:
            HomePrayerTimerCard(
                timerController: timerController,
                onOpenSetup: {
                    Haptics.selection()
                    prayerSetupMinutes = nil
                    showPrayerStudySheet = true
                },
                onOpenPrayerList: {
                    Haptics.selection()
                    AppRouter.shared.open(.prayerList)
                }
            )
        case .resumeReading:
            ResumeReadingCard(
                target: continueReadingTarget,
                usesCompactLayout: !isPad,
                onOpen: { book, chapter, verse in
                    openBibleReference(book: book, chapter: chapter, verse: verse)
                },
                onStartReading: {
                    openBibleReference(book: "Genesis", chapter: 1, verse: 1)
                },
                onChoosePassage: { bookName, chapterNumber, verseNumber in
                    openBibleReference(book: bookName, chapter: chapterNumber, verse: verseNumber)
                }
            )
        case .readingPlan:
            ReadingPlanHomeCard(
                usesCompactLayout: !isPad,
                onOpenLibrary: { coordinator.push(.readingPlans) },
                onOpenPlan: { id in coordinator.push(.readingPlan(id: id)) },
                onCreatePlan: { coordinator.push(.customReadingPlanBuilder(book: nil)) }
            )
        case .savedVerses:
            SavedVersesHomeCardContainer(
                onOpenSavedVerses: { AppRouter.shared.open(.favorites) },
                onOpenVerse: { preview in
                    openBibleReference(
                        book: preview.bookName,
                        chapter: preview.chapterNumber,
                        verse: preview.verseNumber
                    )
                }
            )
        case .recentNotes:
            RecentNotesHomeCard()
        case .study:
            studyCard
        case .today:
            HomeTodayCard(onStartPrayerTimer: startPrayerChallengeTimer)
        case .streaks:
            StreaksCard(
                onOpenStats: openReadingStats,
                onReadNow: openContinueReading
            )
        case .setup:
            SetupChecklistCard(
                onEditHome: {
                    if isPad && isShowingDashboard {
                        showEditHomeOnboardingCue()
                    } else {
                        showsSetupLayoutEditor = true
                    }
                },
                onDismiss: finishSetupCard
            )
        }
    }

    private var verseOfDayCard: some View {
        VerseOfDayCard(
            verseOfDay: $votdVM.verse,
            verseOfDayPaused: $votdVM.paused,
            isBibleStoreReady: bibleStore.isReady,
            nextRefreshDescription: votdVM.nextRefreshDescription,
            canUndoRefresh: votdVM.canUndoManualRefresh,
            onRefresh: refreshVerseOfDay,
            onUndoRefresh: { withAnimation(.easeInOut(duration: 0.25)) { votdVM.undoManualRefresh() } },
            onVerseActionFeedback: handleVerseActionFeedback,
            onOpenReader: { verse in
                openInBibleTab(verse)
            },
            onTogglePaused: {
                votdVM.togglePaused()
            },
            title: verseCardTitle,
            icon: verseCardIcon,
            columnCount: isShowingDashboard ? layout.columns.verseOfDayWidth.columnCount : 1
        )
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.selection()
            guard let verse = votdVM.verse else { return }
            openInBibleTab(verse)
        }
    }

    private var studyCard: some View {
        let target = studyTarget
        return StudyHomeCard(
            bookName: target.bookName,
            chapterNumber: target.chapterNumber,
            startVerseNumber: target.verseNumber,
            verseText: target.verseText,
            source: target.source
        ) {
            openBibleReference(book: target.bookName, chapter: target.chapterNumber, verse: target.verseNumber)
        }
    }

    /// The inline search field above the cards, in both the compact and dashboard layouts.
    private var quickSearchCard: some View {
        SearchHomeCard(
            onOpenSearch: { coordinator.push(.search) },
            onSelectResult: { result in
                openBibleReference(
                    book: result.bookName,
                    chapter: result.chapterNumber,
                    verse: result.verseNumber
                )
            }
        )
    }

    /// The chapter the Study card prepares for; see `StudyHomeCard.Target`.
    private var studyTarget: StudyHomeCard.Target {
        let planReading = ReadingPlanStore.shared.todaysReading()
        let dailyStudy = TodayChallengeStore.shared.challenges.first { $0.kind == .studyChapter && !$0.isCompleted }
        return StudyHomeCard.Target(
            planReading: planReading.map { (planTitle: $0.plan.title, reading: $0.reading) },
            dailyStudy: dailyStudy.flatMap { challenge in
                guard let bookName = challenge.bookName, let chapterNumber = challenge.chapterNumber else { return nil }
                return (bookName: bookName, chapterNumber: chapterNumber)
            },
            bookmark: bookmark.map {
                HomeVerseRef(
                    bookName: $0.bookName,
                    chapterNumber: $0.chapterNumber,
                    verseNumber: $0.verseNumber,
                    verseText: $0.verseText
                )
            },
            verseOfDay: votdVM.verse,
            verseOfDayTitle: verseCardTitle
        )
    }

    private var showsMinimalHome: Bool {
        isPad && layout.hidesEveryCard
    }

    @ViewBuilder
    private func homeHeader() -> some View {
        TitleCardView(isPad: isPad, isLandscape: isLandscape)
    }

    @ViewBuilder
    private var contextualHomeTip: some View {
        TipView(HomeCustomizationTip(isPad: isPad)) { _ in
            showsSetupLayoutEditor = true
        }
    }

    func layoutEditor(usesDashboard: Bool) -> some View {
        @Bindable var layout = layout

        return HomeLayoutEditorView(
            order: $layout.order,
            hiddenSet: $layout.hidden,
            columns: $layout.columns,
            usesDashboard: usesDashboard,
            onDone: { layout.save() },
            onSaveFavorite: { layout.saveFavorite() },
            onResetToFavorite: { layout.applyFavorite() }
        )
    }

    private var customizeHomeLink: some View {
        NavigationLink {
            layoutEditor(usesDashboard: isPad)
        } label: {
            Label("Customize Home", systemImage: "slider.horizontal.3")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(GameProminentButtonStyle(tint: .accentColor))
    }
}
