import SwiftUI

/// iPad Bible tab: a split view built from the same pieces as the iPhone flow —
/// the shared book list, chapter grid, reader, and search.
struct BibleSplitView: View {
    let searchRequestID: Int
    let studyRequestID: Int
    let studyDestination: AppRouter.StudyDestination?
    let initialReaderLocation: BibleReaderLocation?
    var planRequest: PlanRequest? = nil

    /// Asks the detail pane to show a reading plan screen. Each request is distinct.
    struct PlanRequest: Equatable {
        let id = UUID()
        let route: Route
    }

    @State private var handledSearchRequestID: Int = 0
    @State private var handledStudyRequestID: Int = 0
    @State private var handledInitialReaderLocation: BibleReaderLocation?
    /// The app-wide request whose reader is now showing. Until it matches
    /// `initialReaderLocation`, the split view shows only its background, so opening a verse
    /// from elsewhere doesn't flash the previous screen, the book list, or the chapter grid.
    @State private var installedReaderLocation: BibleReaderLocation?
    @AppStorage(AppStorageKey.focusReadingEnabled) private var focusReadingEnabled = false
    @State private var handledPlanRequestID: UUID?
    @State private var selectedBook: Book?
    @State private var sidebarSearch: String = ""
    @State private var detailPath = NavigationPath()
    @State private var isShowingBookOverview = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    /// The columns shown before Verse by Verse took the full screen, restored when it closes.
    @State private var columnsBeforeFocusMode: NavigationSplitViewVisibility?
    @State private var searchModel = BibleSearchModel()
    /// While on, choosing a book opens its study page instead of its chapter grid. Not
    /// saved, so the tab always opens for reading.
    @State private var isStudyMode = false

    // Shared preference for sort mode across iPhone/iPad
    @AppStorage(AppStorageKey.bibleBooksSortAlphabetical) private var sortAlphabetically: Bool = false
    private struct ReadingRoute: Hashable {
        let bookName: String
        let chapterNumber: Int
        let verseNumber: Int
        /// Off when a chapter is picked from the chapter list; see `Route.reader`.
        var highlightsStartVerse = true
        /// The app-wide request that opened this reader, so a repeat request opens it afresh.
        var requestID: UUID? = nil
        /// The mode for this opening only; nil follows the Verse by Verse setting.
        var opensVerseByVerse: Bool? = nil
    }

    private struct SearchRoute: Hashable {}

    private struct OverviewRoute: Hashable {
        let bookName: String
    }

    /// A book's study page, above the Bible Study home so Back returns there.
    private struct StudyBookRoute: Hashable {
        let bookName: String
    }

    private struct ChapterInsightsRoute: Hashable {
        let bookName: String
        let chapterNumber: Int
    }

    private var books: [Book] { BibleData.books }

    private var sidebarReference: (reference: ScriptureRef, book: Book, chapter: Chapter)? {
        BibleNavigationReference.resolve(sidebarSearch, in: books)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarView
        } detail: {
            detailView
        }
        .overlay {
            if let initialReaderLocation, initialReaderLocation != installedReaderLocation {
                AppBackgroundView(tab: .bible)
                    .ignoresSafeArea()
            }
        }
        // With Focus Reading on, the cover lifts once Focus Mode is over everything.
        .environment(\.focusModeDidAppear, FocusModeDidAppearAction(id: initialReaderLocation) {
            installedReaderLocation = initialReaderLocation
        })
        // Verse by Verse fills the screen, as on iPhone, rather than sharing it with the Books column.
        .environment(\.focusModeVisibilityChanged, FocusModeVisibilityAction { isVisible in
            withAnimation(.snappy) {
                if isVisible {
                    if columnsBeforeFocusMode == nil { columnsBeforeFocusMode = columnVisibility }
                    columnVisibility = .detailOnly
                } else if let columns = columnsBeforeFocusMode {
                    columnsBeforeFocusMode = nil
                    columnVisibility = columns
                }
            }
        })
        .onAppear {
            openStudyIfRequested()
            openPlanIfRequested()
        }
        .onChange(of: studyRequestID) { _, _ in
            openStudyIfRequested()
        }
        .onChange(of: planRequest) { _, _ in
            openPlanIfRequested()
        }
    }

    private func openPlanIfRequested() {
        guard let planRequest, planRequest.id != handledPlanRequestID else { return }
        handledPlanRequestID = planRequest.id
        openPlanScreen(planRequest.route)
    }

    /// Shows a reading plan screen in the detail pane, over what's there, so Back returns to it.
    private func openPlanScreen(_ route: Route) {
        searchModel.query = ""
        if columnVisibility == .detailOnly {
            columnVisibility = .all
        }
        detailPath.append(route)
    }

    private var planNavigation: PlanNavigation {
        PlanNavigation(
            push: { detailPath.append($0) },
            replaceLast: { route in
                if !detailPath.isEmpty { detailPath.removeLast() }
                detailPath.append(route)
            },
            popLast: {
                if !detailPath.isEmpty { detailPath.removeLast() }
            }
        )
    }

    private func openStudyIfRequested() {
        guard studyRequestID > handledStudyRequestID else { return }
        handledStudyRequestID = studyRequestID

        guard let studyDestination else {
            setStudyMode(true)
            return
        }

        searchModel.query = ""
        isShowingBookOverview = false
        detailPath = NavigationPath()
        withAnimation(.snappy) { isStudyMode = true }
        Haptics.selection()

        Task { @MainActor in
            await Task.yield()
            var path = NavigationPath()
            switch studyDestination {
            case .bookOverview(let bookName):
                path.append(OverviewRoute(bookName: bookName))
            case .chapterInsights(let bookName, let chapterNumber):
                path.append(ChapterInsightsRoute(bookName: bookName, chapterNumber: chapterNumber))
            }
            detailPath = path
        }
    }

    /// Switches modes, keeping the selected book: its study page and its chapter grid
    /// swap places.
    private func setStudyMode(_ isOn: Bool) {
        searchModel.query = ""
        isShowingBookOverview = false
        detailPath = NavigationPath()
        withAnimation(.snappy) { isStudyMode = isOn }
        Haptics.selection()

        guard let bookName = selectedBook?.name else { return }
        Task { @MainActor in
            // Changing modes replaces the detail stack; install the book's page after it.
            await Task.yield()
            detailPath = bookPath(for: bookName)
        }
    }

    /// The detail stack showing a book. Reading mode shows its chapter grid at the root;
    /// Study mode puts its study page above the Bible Study home.
    private func bookPath(for bookName: String) -> NavigationPath {
        var path = NavigationPath()
        if isStudyMode {
            path.append(StudyBookRoute(bookName: bookName))
        }
        return path
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    sortAlphabetically.toggle()
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Toggle book sort order")
                .accessibilityValue(sortAlphabetically ? "Alphabetical" : "Canonical")
                .accessibilityHint("Switches to \(sortAlphabetically ? "canonical" : "alphabetical") order")
                    .frame(width: 44, height: 44)

                Spacer()

                Text("Books")
                    .font(.headline)

                Spacer()

                Button {
                    columnVisibility = .detailOnly
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .accessibilityLabel("Hide Books pane")
                .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 8)

            // Pinned above the scrolling book list so they stay reachable.
            VStack(alignment: .leading, spacing: 16) {
                sidebarSearchField

                Button {
                    setStudyMode(!isStudyMode)
                } label: {
                    StudyBibleSidebarCard(isActive: isStudyMode)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("studyBibleSidebarCard")
                .accessibilityAddTraits(isStudyMode ? .isSelected : [])
                .accessibilityHint(isStudyMode ? "Turns off Study mode so books open for reading" : "Books open their study pages until you turn it off")

                Button {
                    openPlanScreen(.readingPlans)
                } label: {
                    ReadingPlansEntryCard(compact: true)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens reading plans")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if let match = sidebarReference {
                        BibleReferenceJumpRow(reference: match.reference, action: openSidebarReference)
                    }

                    BibleBookSections(
                        books: books,
                        filterText: sidebarSearch,
                        alphabetical: sortAlphabetically,
                        // On the Bible Study home, no book is open.
                        selectedBookName: isStudyMode && detailPath.isEmpty ? nil : selectedBook?.name,
                        onSelect: select,
                        pencilActions: BookPencilActions(
                            openChapter: { book, chapter, verse in
                                openReader(
                                    bookName: book.name,
                                    chapter: chapter.number,
                                    verse: verse ?? 1,
                                    highlightsStartVerse: verse != nil
                                )
                            },
                            openOverview: { book in
                                openOverview(of: book)
                            }
                        )
                    )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .overlay {
                if BibleStore.shared.loadFailed {
                    BibleLoadFailedView()
                }
            }
        }
        .background(AppBackgroundView(tab: .bible))
        .toolbar(.hidden, for: .navigationBar)
    }

    private var sidebarSearchField: some View {
        HStack(spacing: 8) {
            Button {
                detailPath.append(SearchRoute())
            } label: {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search Bible text")

            TextField("Books or a reference", text: $sidebarSearch)
                .textFieldStyle(.plain)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.sentences)
                .submitLabel(.go)
                .onSubmit(openSidebarReference)

            if !sidebarSearch.isEmpty {
                Button {
                    sidebarSearch = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .overlay {
            Capsule()
                .strokeBorder(.secondary.opacity(0.2), lineWidth: 1)
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailRoot: some View {
        if searchModel.canSearch {
            BibleSearchResultsView(
                model: searchModel,
                bookSelectionMessage: "Select a book in the sidebar to search within it.",
                onOpen: { result in
                    openReader(
                        bookName: result.bookName,
                        chapter: result.chapterNumber,
                        verse: result.verseNumber,
                        preservingSearchContext: true
                    )
                }
            )
            .background(AppBackgroundView(tab: .bible))
            .navigationTitle(searchModel.statusText)
            .navigationBarTitleDisplayMode(.inline)
        } else if isStudyMode {
            StudyBibleView(
                books: books,
                isBooksPaneHidden: columnVisibility == .detailOnly,
                onSelectBook: select
            )
        } else if let book = selectedBook {
            ChaptersView(
                book: book,
                onSelectChapter: { chapter in
                    detailPath.append(ReadingRoute(
                        bookName: book.name,
                        chapterNumber: chapter.number,
                        verseNumber: 1,
                        highlightsStartVerse: false
                    ))
                },
                onSelectChapterInMode: { chapter, verseByVerse in
                    detailPath.append(ReadingRoute(
                        bookName: book.name,
                        chapterNumber: chapter.number,
                        verseNumber: 1,
                        highlightsStartVerse: false,
                        opensVerseByVerse: verseByVerse
                    ))
                },
                onSelectOverview: {
                    detailPath.append(OverviewRoute(bookName: book.name))
                }
            )
        } else {
            ContentUnavailableView("Select a Book", systemImage: "book")
        }
    }

    private var detailView: some View {
        NavigationStack(path: $detailPath) {
            detailRoot
                .navigationDestination(for: SearchRoute.self) { _ in
                    SearchView()
                }
                .navigationDestination(for: OverviewRoute.self) { route in
                    BookOverviewView(bookName: route.bookName)
                        .onAppear {
                            isShowingBookOverview = true
                        }
                        .onDisappear {
                            if selectedBook?.name == route.bookName {
                                isShowingBookOverview = false
                            }
                        }
                }
                .navigationDestination(for: StudyBookRoute.self) { route in
                    if let book = books.first(where: { $0.name == route.bookName }) {
                        StudyBookView(book: book)
                    }
                }
                .navigationDestination(for: ChapterInsightsRoute.self) { route in
                    ChapterInsightsView(bookName: route.bookName, chapterNumber: route.chapterNumber)
                }
                .navigationDestination(for: ReadingRoute.self) { route in
                    readingDestination(for: route)
                }
                .navigationDestination(for: Route.self) { route in
                    ReadingPlanDestination(route: route)
                }
                .environment(\.planNavigation, planNavigation)
        }
        .background(AppBackgroundView(tab: .bible))
        // Changing modes, or choosing another book to read, starts the detail stack
        // fresh. Study mode keeps one stack, since its books open above the Bible Study home.
        .id(isStudyMode ? "study" : "read-\(selectedBook?.name ?? "__no_book__")")
        .searchable(
            text: $searchModel.query,
            placement: .navigationBarDrawer(displayMode: .automatic),
            prompt: "Search Bible text"
        )
        .searchScopes($searchModel.scope) {
            ForEach(BibleSearchScope.allCases) { scope in
                Text(scope == .book ? "This Book" : scope.rawValue).tag(scope)
            }
        }
        .onSubmit(of: .search) {
            searchModel.saveRecentSearch()
            if let direct = searchModel.directReferenceResult() {
                openReader(
                    bookName: direct.bookName,
                    chapter: direct.chapterNumber,
                    verse: direct.verseNumber,
                    preservingSearchContext: true
                )
            }
        }
        .onAppear {
            searchModel.scopeBook = selectedBook
        }
        .onChange(of: selectedBook?.name) { _, _ in
            searchModel.scopeBook = selectedBook
        }
        .task(id: searchRequestID) {
            guard searchRequestID != 0, searchRequestID != handledSearchRequestID else { return }
            handledSearchRequestID = searchRequestID
            detailPath.append(SearchRoute())
        }
        .task(id: initialReaderLocation) {
            guard let location = initialReaderLocation else { return }
            guard location != handledInitialReaderLocation else {
                installedReaderLocation = location
                return
            }
            handledInitialReaderLocation = location
            // Changing the selected book replaces the detail stack's identity.
            // Yield before installing the reader route into the new stack.
            selectBookForReader(named: location.bookName)
            await Task.yield()
            // In one unanimated step, as on iPhone: the reader appears in place rather than
            // sliding in over the chapter grid.
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                var path = bookPath(for: location.bookName)
                path.append(ReadingRoute(
                    bookName: location.bookName,
                    chapterNumber: location.chapterNumber,
                    verseNumber: location.verseNumber,
                    requestID: location.id,
                    opensVerseByVerse: location.opensVerseByVerse
                ))
                detailPath = path
            }
            // A moment for the stack to show the reader before uncovering it. With Focus
            // Reading on, Focus Mode appearing uncovers it sooner; this is only a fallback.
            let opensFocusMode = location.opensVerseByVerse ?? focusReadingEnabled
            try? await Task.sleep(for: opensFocusMode ? .seconds(2) : .milliseconds(50))
            installedReaderLocation = location
        }
        // App-wide requests to open a verse arrive through `initialReaderLocation`,
        // which ContentView sets when it handles `AppRouter` requests.
    }

    @ViewBuilder
    private func readingDestination(for route: ReadingRoute) -> some View {
        if let book = books.first(where: { $0.name == route.bookName }),
           let chapter = book.chapters.first(where: { $0.number == route.chapterNumber }) {
            ReadingView(
                book: book,
                chapter: chapter,
                startVerse: route.verseNumber,
                highlightsStartVerse: route.highlightsStartVerse,
                opensVerseByVerse: route.opensVerseByVerse,
                onSearch: {
                    detailPath.append(SearchRoute())
                },
                onNavigateBack: { currentBook in
                    // When a reader was opened from search, the searchable root remains in
                    // place so this returns to the results instead of discarding the query.
                    selectedBook = currentBook
                    detailPath = bookPath(for: currentBook.name)
                },
                onBookSelected: { newBook in
                    selectedBook = newBook
                    detailPath = bookPath(for: newBook.name)
                },
                onReferenceSelected: { book, chapter, verse in
                    selectedBook = book
                    detailPath.append(ReadingRoute(
                        bookName: book.name,
                        chapterNumber: chapter.number,
                        verseNumber: verse
                    ))
                }
            )
            .id("\(route.bookName)-\(route.chapterNumber)-\(route.verseNumber)")
        } else {
            ContentUnavailableView("Passage not found", systemImage: "exclamationmark.triangle")
        }
    }

    // MARK: - Actions

    private func select(_ book: Book) {
        if isStudyMode {
            selectedBook = book
            searchModel.query = ""
            detailPath = bookPath(for: book.name)
            return
        }

        let shouldKeepOverviewOpen = isShowingBookOverview
        selectedBook = book
        searchModel.query = ""
        detailPath = NavigationPath()

        guard shouldKeepOverviewOpen else { return }
        Task { @MainActor in
            // The selected book changes the detail stack's identity. Install the new
            // overview route after the replacement stack is ready.
            await Task.yield()
            detailPath.append(OverviewRoute(bookName: book.name))
        }
    }

    private func selectBookForReader(named bookName: String, clearingSearchContext: Bool = true) {
        if clearingSearchContext {
            searchModel.query = ""
        }
        if selectedBook?.name != bookName {
            selectedBook = books.first(where: { $0.name == bookName })
        }
    }

    private func openSidebarReference() {
        guard let match = sidebarReference else { return }
        sidebarSearch = ""
        selectedBook = match.book
        searchModel.query = ""
        detailPath = bookPath(for: match.book.name)
        detailPath.append(ReadingRoute(
            bookName: match.book.name,
            chapterNumber: match.chapter.number,
            verseNumber: match.reference.startVerse
        ))
    }

    /// Opens a passage from search results, keeping the book selection in step.
    private func openReader(
        bookName: String,
        chapter: Int,
        verse: Int,
        preservingSearchContext: Bool = false,
        highlightsStartVerse: Bool = true
    ) {
        selectBookForReader(named: bookName, clearingSearchContext: !preservingSearchContext)
        Task { @MainActor in
            // The book change may replace the detail stack; install the route after it.
            await Task.yield()
            detailPath = bookPath(for: bookName)
            detailPath.append(ReadingRoute(
                bookName: bookName,
                chapterNumber: chapter,
                verseNumber: verse,
                highlightsStartVerse: highlightsStartVerse
            ))
        }
    }

    /// Shows a book's overview in the detail pane, over its chapter grid.
    private func openOverview(of book: Book) {
        selectBookForReader(named: book.name)
        Task { @MainActor in
            await Task.yield()
            detailPath = bookPath(for: book.name)
            detailPath.append(OverviewRoute(bookName: book.name))
        }
    }
}

/// Turns Study mode on and off; stays highlighted while it's on.
private struct StudyBibleSidebarCard: View {
    let isActive: Bool

    var body: some View {
        SidebarFeatureCard(
            style: .bibleStudy,
            title: isActive ? "Studying" : "Bible Study",
            subtitle: isActive ? "Books open their study pages" : "Overviews and insights",
            isOn: isActive,
            trailingSymbol: isActive ? "xmark.circle.fill" : "chevron.right"
        )
        .modifier(SurfaceStyle(isActive: isActive))
        .contentShape(.rect(cornerRadius: AppDesignMetrics.cardCornerRadius))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bible Study")
        .accessibilityValue(isActive ? "On" : "Off")
    }
}

/// The standard card surface, or a tinted, outlined one while Study mode is on.
private struct SurfaceStyle: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive {
            content
                .glassEffect(
                    .regular.tint(Color.accentColor.opacity(0.25)),
                    in: .rect(cornerRadius: AppDesignMetrics.cardCornerRadius)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: AppDesignMetrics.cardCornerRadius, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.7), lineWidth: 1.5)
                }
        } else {
            content.heroCardSurface()
        }
    }
}

#Preview {
    BibleSplitView(
        searchRequestID: 0,
        studyRequestID: 0,
        studyDestination: nil,
        initialReaderLocation: nil
    )
}
