import SwiftData
import SwiftUI
import UserNotifications

// Every app-wide navigation request: router destinations, opened URLs, guided prayer launches,
// and tab reselection.
extension ContentView {
    func handle(_ request: AppRouter.Request) {
        guard request.id != handledRequestID else { return }
        handledRequestID = request.id

        switch request.destination {
        case .tab(let tab):
            selectedTab = tab
        case .favorites:
            showMore(.favorites)
        case .flashcards:
            // With Saved Verses behind it, so Back goes where Flashcards lives.
            switchTab(.more) {
                morePath = [.favorites, .flashcards]
            }
        case .prayerList:
            selectedTab = .prayer
        case .notes:
            showMore(.notes)
        case .prayerReminder(let id, let kind):
            PrayerReminderLauncher.start(reminderID: id, kind: kind, context: modelContext)
        case .settings:
            showMore(.settings)
        case .stats(let page):
            UserDefaults.standard.set(page.rawValue, forKey: AppStorageKey.statsSelectedMode)
            showMore(.stats)
        case .bibleReference(let location):
            openBibleReference(location)
        case .bibleSearch:
            openBibleSearch()
        case .bibleStudy:
            openBibleStudy()
        case .bibleStudyDestination(let destination):
            openBibleStudy(destination: destination)
        case .verseOfDayNotification:
            handlePendingVerseOfDayNotification()
        case .gameStart:
            // GamesView opens the requested game once it sees this request.
            selectedTab = .games
        case .readingPlan(let planID):
            switchTab(.home) {
                homeCoordinator.path = planID.map { [.readingPlans, .readingPlan(id: $0)] } ?? [.readingPlans]
            }
        case let .readingPlanReading(planID, day, location):
            openReadingPlanReading(planID: planID, day: day, location: location)
        case let .readingPlanDay(planID, day):
            openReadingPlanDay(planID: planID, day: day)
        case .readingPlanInBible(let route):
            if usesWideLayout {
                selectedTab = .bible
                biblePlanRequest = BibleSplitView.PlanRequest(route: route)
            } else {
                // In place of what was open, so Back returns to the book list.
                switchTab(.bible) {
                    bibleCoordinator.path = [route]
                }
            }
        case .readingPlanBuilder(let book):
            switchTab(.home) {
                homeCoordinator.path = [.readingPlans, .customReadingPlanBuilder(book: book)]
            }
        case .scripturePreview:
            // Shown by the open note editor.
            break
        }
    }

    private func openBibleStudy(destination: AppRouter.StudyDestination? = nil) {
        if usesWideLayout {
            selectedTab = .bible
            bibleStudyDestination = destination
            bibleStudyRequestID += 1
        } else {
            switchTab(.bible) {
                bibleCoordinator.path = [.study(destination)]
            }
        }
    }

    private func showMore(_ destination: MoreDestination) {
        switchTab(.more) {
            morePath = [destination]
        }
    }

    /// Switches tabs, then changes navigation on the next main-queue turn, once the new tab's
    /// navigation stack is on screen. Changing its path in the same update as the switch can be
    /// dropped, or animate while the tab is still laying out.
    private func switchTab(_ tab: AppTab, thenNavigate navigate: @escaping @MainActor () -> Void) {
        selectedTab = tab
        DispatchQueue.main.async(execute: navigate)
    }

    func handleOpenURL(_ url: URL) {
        // Prayer requests someone sent, opened from Messages, Mail, AirDrop, or Files.
        if url.isFileURL {
            if url.pathExtension.lowercased() == SharedPrayerRequests.fileExtension {
                do {
                    receivedPrayerRequests = ReceivedPrayerRequests(shared: try SharedPrayerRequests.read(from: url))
                } catch {
                    prayerRequestsReadError = (error as? LocalizedError)?.errorDescription
                        ?? SharedPrayerRequests.ReadError.unreadable.errorDescription
                }
            }
            return
        }
        // Handle taps from widgets and other custom links.
        switch AppDeepLink(url: url) {
        case .home:
            selectedTab = .home
        case let .open(book, chapter, verse):
            router.openBibleReference(book: book, chapter: chapter, verse: verse)
        case let .readingPlan(planID, opensReading):
            if opensReading, let planID, ReadingPlanStore.shared.enrollment(for: planID)?.isActive == true {
                ReadingPlanStore.shared.continuePlan(planID)
            } else {
                router.open(.readingPlan(planID))
            }
        case let .wordChallenge(challenge):
            wordChallenge = challenge
        case let .guidedPrayer(launch):
            handleGuidedPrayerLaunch(launch)
        case nil:
            break
        }
    }

    /// Starts what the Guided Prayer widget or the Start Prayer control asked for.
    func handleGuidedPrayerLaunch(_ launch: GuidedPrayerLaunch) {
        // A session already on screen stays as it is.
        guard prayerSessions.activeSession == nil else { return }
        // The widget says "In session" while one is open, so return to it.
        if prayerSessions.resumableSession != nil {
            prayerSessions.returnToSession()
            return
        }
        // A timer is already running: show it rather than replacing it.
        if launch != .setup, PrayerTimerController.shared.isRunning {
            selectedTab = .home
            return
        }

        switch launch {
        case .setup:
            prayerSessions.requestSetup(minutes: nil)
        case let .guided(minutes):
            let topics = (try? modelContext.fetch(FetchDescriptor<PrayerTopic>())) ?? []
            let selection = PrayerSessionLauncher.guidedSelection()
            // With nothing to pray through, setup offers the starter prayer.
            guard !PrayerSessionBuilder.topics(for: selection, from: topics).isEmpty else {
                prayerSessions.requestSetup(minutes: minutes)
                return
            }
            if let minutes {
                PrayerSessionLauncher.startTimer(minutes: minutes, selection: selection, context: modelContext)
            } else {
                PrayerSessionLauncher.beginGuided(context: modelContext)
            }
        case let .timer(minutes):
            var selection = PrayThroughSelection.saved
            selection.mode = .timerOnly
            PrayerSessionLauncher.startTimer(minutes: minutes, selection: selection, context: modelContext)
            selectedTab = .home
        case let .topic(id):
            var descriptor = FetchDescriptor<PrayerTopic>(predicate: #Predicate { $0.identifier == id })
            descriptor.fetchLimit = 1
            if let topic = try? modelContext.fetch(descriptor).first, topic.isActive {
                PrayerSessionPresenter.shared.discardResumable()
                PrayerSessionLauncher.begin(with: topic)
            } else {
                prayerSessions.requestSetup(minutes: nil)
            }
        }
    }

    /// Opens a plan reading in the Bible tab. Reading there keeps verse and time tracking
    /// running, and on iPhone the plan and day sit behind the reader so Back returns to them.
    /// A plan screen already in the Bible tab just gains the reader; a reader for the day's
    /// previous reading is replaced.
    private func openReadingPlanReading(planID: String, day: Int, location: BibleReaderLocation) {
        guard !usesWideLayout,
              let book = bibleStore.books.first(where: { $0.name == location.bookName }),
              let chapter = book.chapters.first(where: { $0.number == location.chapterNumber }) else {
            openBibleReference(location)
            return
        }
        let reader = Route.reader(book: book, chapter: chapter, startVerse: location.verseNumber)
        let dayRoute = Route.readingPlanDay(planID: planID, day: day)

        var path = selectedTab == .bible ? bibleCoordinator.path : []
        if case .reader = path.last { path.removeLast() }
        if !path.contains(dayRoute) && !path.contains(.readingPlan(id: planID)) {
            path = [.readingPlan(id: planID), dayRoute]
        }
        path.append(reader)

        switchTab(.bible) {
            var transaction = Transaction()
            transaction.disablesAnimations = path.count > bibleCoordinator.path.count + 1
            withTransaction(transaction) {
                bibleCoordinator.path = path
            }
        }
    }

    /// Returns to a plan day: popping back to it when it's behind the Bible tab's reader,
    /// otherwise opening it in the Home tab.
    private func openReadingPlanDay(planID: String, day: Int) {
        let dayRoute = Route.readingPlanDay(planID: planID, day: day)
        if !usesWideLayout, selectedTab == .bible, let index = bibleCoordinator.path.firstIndex(of: dayRoute) {
            bibleCoordinator.path = Array(bibleCoordinator.path.prefix(through: index))
            return
        }
        if !usesWideLayout, selectedTab == .bible {
            bibleCoordinator.path.append(dayRoute)
            return
        }
        switchTab(.home) {
            homeCoordinator.path = [.readingPlans, .readingPlan(id: planID), dayRoute]
        }
    }

    private func openBibleReference(_ location: BibleReaderLocation) {
        let bookName = location.bookName
        let chapterNum = location.chapterNumber
        let verseNum = location.verseNumber

        if usesWideLayout {
            // Store the route in ContentView so a newly created split view
            // can consume it after the tab switch. A transient notification
            // could arrive before that view is in the hierarchy.
            launchBibleLocation = BibleReaderLocation(
                bookName: bookName,
                chapterNumber: chapterNum,
                verseNumber: verseNum,
                opensVerseByVerse: location.opensVerseByVerse
            )
            // Search focus can cause iPadOS to dismiss the floating tab
            // bar. Recreate only the TabView container after this cross-tab
            // handoff so the system restores its top-level controls.
            switchTab(.bible) {
                tabViewRecoveryID &+= 1
            }
        } else {
            // iPhone: push a Route.reader on the Bible NavigationStack
            guard
                let book = bibleStore.books.first(where: { $0.name == bookName }),
                let chapter = book.chapters.first(where: { $0.number == chapterNum })
            else {
                selectedTab = .bible
                return
            }

            // Reset the stack to avoid stacking multiple readers.
            let installReader = {
                // Replace the stack in one unanimated step (also prevents duplicate stacked
                // readers). Animating a pop and push while the tab switch is still settling
                // briefly lays the reader out at a transitional width, shifting the card left.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    bibleCoordinator.path = [.reader(
                        book: book,
                        chapter: chapter,
                        startVerse: verseNum,
                        requestID: location.id,
                        opensVerseByVerse: location.opensVerseByVerse
                    )]
                }
                // Safety net: Ensure the reading tracker is running even if the inner view's onAppear is delayed.
                ReadingTimeTracker.shared.start(bookName: book.name, chapter: chapter.number)
                ReadingTimeTracker.shared.setCurrentLocation(bookName: book.name, chapter: chapter.number)
                ReadingTimeTracker.shared.resume()
            }
            if location.opensVerseByVerse ?? UserDefaults.standard.bool(forKey: AppStorageKey.focusReadingEnabled) {
                // Focus Mode opens over the reader at once, so the reader goes in before the tab
                // shows: otherwise the tab's first frames are its book list, seen until the
                // reader and Focus Mode arrive.
                installReader()
                selectedTab = .bible
            } else {
                switchTab(.bible, thenNavigate: installReader)
            }
        }
    }

    func openBibleReaderAtLaunchIfNeeded() {
        guard selectedTab == .bible, !didOpenLaunchBible else { return }
        didOpenLaunchBible = true

        Task {
            let books = await BibleRepository.shared.loadAllBooks()
            guard selectedTab == .bible else { return }

            // The same place Continue Reading on Home goes: the bookmark, or the chapter last
            // read once the reader has moved on from it.
            var newestBookmark = FetchDescriptor<Bookmark>(sortBy: [SortDescriptor(\Bookmark.createdAt, order: .reverse)])
            newestBookmark.fetchLimit = 1
            let bookmark = (try? modelContext.fetch(newestBookmark))?.first
            let savedLocation = ContinueReadingTarget.resolve(
                bookmark: bookmark.map(ContinueReadingTarget.BookmarkPoint.init),
                reading: ReadingPositionStore.shared.current.map(ContinueReadingTarget.ReadingPoint.init)
            )?.destination
            guard let start = BibleLaunchPosition.resolve(in: books, saved: savedLocation) else { return }

            if usesWideLayout {
                launchBibleLocation = start.location
            } else {
                bibleCoordinator.reset()
                bibleCoordinator.push(.reader(book: start.book, chapter: start.chapter, startVerse: start.verse))
                ReadingTimeTracker.shared.start(bookName: start.book.name, chapter: start.chapter.number)
                ReadingTimeTracker.shared.setCurrentLocation(bookName: start.book.name, chapter: start.chapter.number)
                ReadingTimeTracker.shared.resume()
            }
        }
    }

    private func openBibleSearch() {
        if usesWideLayout {
            selectedTab = .bible
            bibleSearchRequestID &+= 1
        } else {
            switchTab(.bible) {
                bibleCoordinator.reset()
                bibleCoordinator.push(.search)
            }
        }
    }

    func handlePendingVerseOfDayNotification() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppStorageKey.pendingVerseOfDayNotification) else { return }
        defaults.set(false, forKey: AppStorageKey.pendingVerseOfDayNotification)

        let verseCardIsVisible = !HomeLayoutStore().load().hidden.contains(.verseOfDay)
        if verseCardIsVisible {
            homeCoordinator.reset()
            selectedTab = .home
            // The card may be far down Home, so scroll to it and ring it.
            FeatureSpotlight.shared.homeCard = .verseOfDay
            return
        }

        let book = defaults.string(forKey: AppStorageKey.verseOfDayBook) ?? ""
        let chapter = defaults.integer(forKey: AppStorageKey.verseOfDayChapter)
        let verse = defaults.integer(forKey: AppStorageKey.verseOfDayNumber)
        guard !book.isEmpty, chapter > 0, verse > 0 else {
            homeCoordinator.reset()
            selectedTab = .home
            return
        }

        openBibleReference(BibleReaderLocation(bookName: book, chapterNumber: chapter, verseNumber: verse))
    }

    func handleTabReselection(_ tab: AppTab) {
        let returnedToRoot: Bool

        switch tab {
        case .home:
            returnedToRoot = !homeCoordinator.path.isEmpty
            homeCoordinator.reset()
        case .bible:
            returnedToRoot = !usesWideLayout && !bibleCoordinator.path.isEmpty
            if !usesWideLayout {
                bibleCoordinator.reset()
            }
        case .prayer:
            returnedToRoot = !prayerPath.isEmpty
            if returnedToRoot {
                prayerPath.removeLast(prayerPath.count)
            }
        case .games:
            returnedToRoot = !gamesPath.isEmpty
            if returnedToRoot {
                gamesPath.removeLast(gamesPath.count)
            }
        case .more:
            returnedToRoot = !morePath.isEmpty
            morePath.removeAll()
        }

        guard !returnedToRoot else { return }

        DispatchQueue.main.async {
            TabBarScrollToTop.scrollSelectedTab()
        }
    }
}
