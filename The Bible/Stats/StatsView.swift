import SwiftUI

/// Card widths shared by Reading Stats and Game Stats, so switching modes on iPad keeps
/// the cards the same size.
private enum StatsLayoutWidth {
    static let column: CGFloat = 560
    /// Two columns plus the 16-point gap between them.
    static let wide: CGFloat = column * 2 + 16
}

private struct ReadingStatsSections<
    Progress: View,
    Insights: View,
    History: View,
    Prayer: View
>: View {
    let usesWideLayout: Bool
    let progress: Progress
    let insights: Insights
    let history: History
    let prayer: Prayer

    var body: some View {
        Group {
            if usesWideLayout {
                // Reading History and Prayer sit in the columns too, so they don't
                // stretch across the full width on iPad.
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        progress
                        insights
                    }
                    .frame(maxWidth: StatsLayoutWidth.column, alignment: .topLeading)

                    VStack(spacing: 16) {
                        history
                        prayer
                    }
                    .frame(maxWidth: StatsLayoutWidth.column, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, alignment: .top)
            } else {
                VStack(spacing: 16) {
                    progress
                    insights
                    history
                    prayer
                }
                .frame(maxWidth: StatsLayoutWidth.column)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

private struct GameStatsSections: View {
    let usesWideLayout: Bool

    var body: some View {
        Group {
            if usesWideLayout {
                HStack(alignment: .top, spacing: 16) {
                    VStack(spacing: 16) {
                        GamesOverviewCardView()
                    }
                    .frame(maxWidth: StatsLayoutWidth.column, alignment: .topLeading)

                    VStack(spacing: 16) {
                        AllGamesComparisonCardView()
                        GameInsightsCardView()
                    }
                    .frame(maxWidth: StatsLayoutWidth.column, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, alignment: .top)
            } else {
                VStack(spacing: 16) {
                    GamesOverviewCardView()
                    GameInsightsCardView()
                    AllGamesComparisonCardView()
                }
                .frame(maxWidth: StatsLayoutWidth.column)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

struct StatsView: View {
    private enum StatsMode: String, CaseIterable, Identifiable {
        case bible = "Reading Stats"
        case games = "Game Stats"
        var id: String { rawValue }
    }

    // Persist the selected mode so the user’s choice sticks
    @AppStorage(AppStorageKey.statsSelectedMode) private var statsSelectedModeRaw: String = StatsMode.bible.rawValue
    private var statsSelectedMode: StatsMode {
        get { StatsMode(rawValue: statsSelectedModeRaw) ?? .bible }
        set { statsSelectedModeRaw = newValue.rawValue }
    }

    // View model
    @State private var model = StatsViewModel()

    // New: selected book for chapter detail sheet — UI-only
    @State private var selectedBookForChapters: String? = nil

    // Expand/collapse for existing sections — UI-only
    @State private var showBookProgressDetails: Bool = false

    // New: filter/search for Book Progress grid — UI-only
    @State private var bookFilter: BookFilter = .all
    @State private var bookSearch: String = ""

    // Size-class aware layout
    @Environment(\.horizontalSizeClass) private var hSizeClass
    @Environment(\.verticalSizeClass) private var vSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    // Segmented control tint for readability
    private var segmentedTint: Color {
        colorScheme == .light ? Color.black.opacity(0.85) : Color.accentColor
    }

    // Explicit typed bindings to help the type-checker
    private var statsModeBinding: Binding<StatsMode> {
        $statsSelectedModeRaw.derived(
            get: { StatsMode(rawValue: $0) ?? .bible },
            set: { $0.rawValue }
        )
    }

    private var chapterDetailItemBinding: Binding<ChapterDetailKey?> {
        $selectedBookForChapters.derived(
            get: { $0.map { ChapterDetailKey(bookName: $0) } },
            set: { $0?.bookName }
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Top toggle: Reading Stats vs Game Stats
                HStack {
                    Picker("Mode", selection: statsModeBinding) {
                        ForEach(StatsMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode as StatsMode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .tint(segmentedTint)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                // Ensure the mode picker is always above scroll content and captures taps
                .background(.clear)
                .zIndex(10)

                // Mode-specific content
                if statsSelectedMode == .bible {
                    bibleContent
                } else {
                    gameContent
                }
            }
        }
        .tabBarContentClearance()
        .background(AppBackgroundView(tab: .more))
        .navigationTitle("Stats")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            ExploreProgress.markTried(.stats)
            model.start()
        }
        .onDisappear {
            model.stop()
        }
        .sheet(item: chapterDetailItemBinding) { key in
            NavigationStack {
                BookChaptersDetailView(bookName: key.bookName)
                    .navigationTitle(key.bookName)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { selectedBookForChapters = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            if let next = nextUnreadChapter(in: key.bookName) {
                                Button("Open Next Unread") {
                                    openReader(bookName: key.bookName, chapter: next, verse: 1)
                                    selectedBookForChapters = nil
                                }
                            }
                        }
                    }
            }
        }
        // Close the chapter sheet when the app navigates somewhere else.
        .onChange(of: AppRouter.shared.latest) { _, request in
            if let request, case .stats = request.destination { return }
            selectedBookForChapters = nil
        }
    }

    // MARK: - Mode-specific content

    private var usesWideStatsLayout: Bool {
        !dynamicTypeSize.isAccessibilitySize && (hSizeClass == .regular || vSizeClass == .compact)
    }

    /// The weekly summary spans both card columns in the wide layout, or one otherwise.
    private var summaryCardMaxWidth: CGFloat {
        usesWideStatsLayout ? StatsLayoutWidth.wide : StatsLayoutWidth.column
    }

    private var bibleContent: some View {
        VStack(spacing: 16) {
            WeeklyReadingSummaryCard(
                activeDays: model.activeReadingDaysThisWeek,
                chaptersFinished: model.chaptersFinishedThisWeek,
                currentStreak: model.readingInsights.currentStreak,
                prayerDays: prayerDaysLast7
            )
            .frame(maxWidth: summaryCardMaxWidth)
            .padding(.horizontal, 16)

            ReadingStatsSections(
                usesWideLayout: usesWideStatsLayout,
                progress: progressCard,
                insights: readingInsightsCard,
                history: readingHistoryCard,
                prayer: PrayerStatsCard()
            )
        }
    }

    /// Days with prayer in the last 7 for Your Week, or nil with no prayer days yet.
    private var prayerDaysLast7: Int? {
        // Reading this redraws Your Week when prayer days change.
        let _ = AppDataChanges.shared.prayerStats
        let record = ActivityDayStore.prayer.load()
        guard !record.days.isEmpty else { return nil }
        return record.days(inLast: 7, calendar: ActivityDayStore.calendar)
    }

    private var readingHistoryCard: some View {
        ReadingHistoryCalendarCard(usesCompactLayout: usesWideStatsLayout)
    }

    private var gameContent: some View {
        VStack(spacing: 16) {
            GameWeekSummaryCardView()
                .frame(maxWidth: summaryCardMaxWidth)
                .padding(.horizontal, 16)

            GameStatsSections(usesWideLayout: usesWideStatsLayout)
        }
    }

    // Extracted card views for reuse in both layouts

    private var progressCard: some View {
        ProgressCardView(
            booksCompleted: model.booksCompleted,
            totalBooks: model.totalBooks,
            chaptersCompleted: model.chaptersCompleted,
            chaptersInProgress: model.chaptersInProgress,
            totalChapters: model.totalChapters,
            completedVerses: model.completedVerses,
            totalVerses: model.totalVerses,
            orderedBookNames: model.orderedBookNames,
            bookProgress: model.bookProgress,
            isExpanded: $showBookProgressDetails,
            filter: $bookFilter,
            search: $bookSearch,
            selectedBookForChapters: $selectedBookForChapters
        )
        .frame(maxWidth: CGFloat.infinity, alignment: Alignment.topLeading)
    }

    private var readingInsightsCard: some View {
        ReadingInsightsCardView(
            insights: model.readingInsights
        )
        .frame(maxWidth: CGFloat.infinity, alignment: Alignment.topLeading)
    }

    // MARK: - Glance helpers

    private func openReader(bookName: String, chapter: Int, verse: Int = 1) {
        AppRouter.shared.openBibleReference(book: bookName, chapter: chapter, verse: verse)
    }

    private func nextUnreadChapter(in bookName: String) -> Int? {
        guard let b = BibleData.book(named: bookName) else { return nil }
        for c in b.chapters {
            let totalVerses = c.verses.count
            let complete = totalVerses > 0 && BibleStatsStore.shared.isChapterComplete(bookName: b.name, chapter: c.number, totalVerses: totalVerses)
            if !complete { return c.number }
        }
        return nil
    }
}

// MARK: - Binding helper

private extension Binding {
    func derived<T>(get: @escaping (Value) -> T, set: @escaping (T) -> Value) -> Binding<T> {
        Binding<T>(
            get: { get(self.wrappedValue) },
            set: { self.wrappedValue = set($0) }
        )
    }
}
