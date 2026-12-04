import Foundation

/// Curated Home arrangements that people can apply and then continue to customize.
///
/// Welcome is what a new install starts with; Default is what Restore Default Layout returns to.
enum HomeLayoutPreset: CaseIterable, Identifiable, Equatable {
    case welcome
    case standard
    case reading
    case study
    case prayer

    var id: Self { self }

    var title: String {
        switch self {
        case .welcome: return "Welcome"
        case .standard: return "Default"
        case .reading: return "Reading"
        case .study: return "Study"
        case .prayer: return "Prayer"
        }
    }

    var detail: String {
        switch self {
        case .welcome: return "Get started, see today's steps, and read today's verse."
        case .standard: return "Today's verse, prayer, and your place in the Bible."
        case .reading: return "Your place, your plan, your progress, and the verses you've saved."
        case .study: return "Study a chapter, follow your plan, and keep what you find."
        case .prayer: return "Pray, set today's intention, and keep the day's steps in view."
        }
    }

    var systemImage: String {
        switch self {
        case .welcome: return "hand.wave"
        case .standard: return "house"
        case .reading: return "book.pages"
        case .study: return "text.book.closed"
        case .prayer: return "hands.sparkles"
        }
    }

    /// The shown cards, top to bottom, on iPhone. Unlisted cards stay hidden but available
    /// in Customize Home.
    var phoneOrder: [HomeCardID] {
        switch self {
        case .welcome:
            [.setup, .today, .verseOfDay]
        case .standard:
            [.verseOfDay, .timer, .resumeReading]
        case .reading:
            [.verseOfDay, .streaks, .savedVerses, .readingPlan, .resumeReading]
        case .study:
            // The iPad columns read left to right.
            [.verseOfDay, .study, .readingPlan, .savedVerses, .resumeReading]
        case .prayer:
            // The iPad columns read left to right.
            [.timer, .dailyFocus, .today, .resumeReading]
        }
    }

    /// The cards the preset shows. iPhone and iPad show the same cards, arranged differently.
    var visibleCards: Set<HomeCardID> {
        Set(phoneOrder)
    }

    /// The three-column arrangement used on iPad. Hidden cards are added to the shortest
    /// columns so people can reveal and customize them later.
    var dashboardColumns: HomeColumnLayout {
        let layout: HomeColumnLayout

        switch self {
        case .welcome:
            layout = HomeColumnLayout(
                left: [.setup],
                middle: [.today],
                right: [.verseOfDay]
            )
        case .standard:
            layout = HomeColumnLayout(
                left: [.verseOfDay],
                middle: [.resumeReading],
                right: [.timer]
            )
        case .reading:
            layout = HomeColumnLayout(
                left: [.verseOfDay, .resumeReading, .streaks],
                middle: [.readingPlan],
                right: [.savedVerses],
                verseOfDayWidth: .allColumns
            )
        case .study:
            layout = HomeColumnLayout(
                left: [.verseOfDay, .study],
                middle: [.readingPlan],
                right: [.savedVerses, .resumeReading],
                verseOfDayWidth: .leftTwoColumns
            )
        case .prayer:
            layout = HomeColumnLayout(
                left: [.timer, .dailyFocus],
                middle: [.today],
                right: [.resumeReading]
            )
        }

        return layout.normalized()
    }

    /// Every card in the order Home uses at narrow widths. On iPad this reads the columns
    /// row by row, so the narrow order matches the dashboard.
    func orderedCards(usesDashboard: Bool) -> [HomeCardID] {
        if usesDashboard {
            return dashboardColumns.flatOrder
        }
        return phoneOrder + HomeCardID.allCases.filter { !phoneOrder.contains($0) }
    }

    /// The columns to save with the preset: the curated columns on iPad, otherwise columns
    /// that follow the iPhone order.
    func columns(usesDashboard: Bool) -> HomeColumnLayout {
        if usesDashboard {
            return dashboardColumns
        }
        let order = orderedCards(usesDashboard: false)
        return HomeColumnLayout.seeded(from: order, hidden: Set(HomeCardID.allCases).subtracting(visibleCards))
    }
}
