import AppIntents
import Foundation

/// A feature that can be opened directly: from More › Explore the App, and from Siri,
/// Spotlight, Shortcuts, and the Action button through `OpenAppFeatureIntent`.
///
/// Raw values are saved in people's shortcuts, so they must never change; only add cases.
enum AppFeature: String, AppEnum {
    case verseOfDay = "verseOfDay"
    case continueReading = "continueReading"
    case verseByVerse = "verseByVerse"
    case readingPlans = "readingPlans"
    case search = "search"
    case study = "study"
    case notes = "notes"
    case savedVerses = "savedVerses"
    case prayerList = "prayerList"
    case guidedPrayer = "guidedPrayer"
    case games = "games"
    case stats = "stats"

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "Feature"
    }

    static var caseDisplayRepresentations: [AppFeature: DisplayRepresentation] {
        [
            .verseOfDay: DisplayRepresentation(title: "Verse of the Day", image: .init(systemName: "sun.max")),
            .continueReading: DisplayRepresentation(title: "Continue Reading", image: .init(systemName: "bookmark")),
            .verseByVerse: DisplayRepresentation(title: "Verse by Verse", image: .init(systemName: "arrow.up.left.and.arrow.down.right")),
            .readingPlans: DisplayRepresentation(title: "Reading Plans", image: .init(systemName: "calendar.badge.checkmark")),
            .search: DisplayRepresentation(title: "Search", image: .init(systemName: "magnifyingglass")),
            .study: DisplayRepresentation(title: "Study", image: .init(systemName: "text.book.closed")),
            .notes: DisplayRepresentation(title: "Notes", image: .init(systemName: "note.text")),
            .savedVerses: DisplayRepresentation(title: "Saved Verses", image: .init(systemName: "heart")),
            .prayerList: DisplayRepresentation(title: "Prayer List", image: .init(systemName: "hands.sparkles")),
            .guidedPrayer: DisplayRepresentation(title: "Guided Prayer", image: .init(systemName: "list.bullet.rectangle")),
            .games: DisplayRepresentation(title: "Games", image: .init(systemName: "gamecontroller")),
            .stats: DisplayRepresentation(title: "Stats", image: .init(systemName: "chart.bar"))
        ]
    }
}

/// Opens a feature in the app.
@MainActor
enum AppFeatureLauncher {
    static func open(_ feature: AppFeature) {
        ExploreProgress.markTried(feature)
        let router = AppRouter.shared
        switch feature {
        case .verseOfDay:
            // The same handling as the Verse of the Day notification: Home's card when it's
            // showing, otherwise the verse in the reader.
            UserDefaults.standard.set(true, forKey: AppStorageKey.pendingVerseOfDayNotification)
            router.open(.verseOfDayNotification)
        case .continueReading:
            router.open(.bibleReference(lastReadLocation(opensVerseByVerse: nil)))
        case .verseByVerse:
            router.open(.bibleReference(lastReadLocation(opensVerseByVerse: true)))
        case .readingPlans:
            router.open(.readingPlan(nil))
        case .search:
            router.open(.bibleSearch)
        case .study:
            router.open(.bibleStudy)
        case .notes:
            router.open(.notes)
        case .savedVerses:
            router.open(.favorites)
        case .prayerList:
            router.open(.prayerList)
        case .guidedPrayer:
            GuidedPrayerLaunchRequests.shared.pending = .setup
        case .games:
            router.open(.tab(.games))
        case .stats:
            router.open(.stats(.reading))
        }
    }

    /// Whether `showMe(_:)` can point at this feature's control, rather than only opening it.
    static func canShowMe(_ feature: AppFeature) -> Bool {
        feature == .verseByVerse
    }

    /// Goes to the screen where the feature lives and points at the control that opens it,
    /// so the person learns the way there. Features without a pointer just open.
    static func showMe(_ feature: AppFeature) {
        switch feature {
        case .verseByVerse:
            // Set before the reader appears; the intro waits for it to land.
            FeatureSpotlight.shared.startVerseByVerseShowMe()
            // The regular reader, even with Always Open Verse by Verse on: the control
            // being pointed at lives there.
            AppRouter.shared.open(.bibleReference(lastReadLocation(opensVerseByVerse: false)))
        default:
            open(feature)
        }
    }

    /// The regular reader where the person left off, for pages about things done there, such
    /// as Verse Actions. Unlike `open(_:)`, it marks nothing tried.
    static func openReader() {
        AppRouter.shared.open(.bibleReference(lastReadLocation(opensVerseByVerse: false)))
    }

    /// Where the person left off, or the start of the Bible for someone who hasn't read yet.
    private static func lastReadLocation(opensVerseByVerse: Bool?) -> BibleReaderLocation {
        guard let lastRead = ReadingPositionStore.shared.current else {
            return BibleReaderLocation(
                bookName: "Genesis",
                chapterNumber: 1,
                verseNumber: 1,
                opensVerseByVerse: opensVerseByVerse
            )
        }
        return BibleReaderLocation(
            bookName: lastRead.bookName,
            chapterNumber: lastRead.chapterNumber,
            verseNumber: lastRead.verseNumber ?? 1,
            opensVerseByVerse: opensVerseByVerse
        )
    }
}
