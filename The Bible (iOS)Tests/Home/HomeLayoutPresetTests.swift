import Testing
@testable import Bible

struct HomeLayoutPresetTests {
    @Test
    func phoneOrdersMatchTheRequestedSetups() {
        #expect(HomeLayoutPreset.welcome.phoneOrder == [.setup, .verseOfDay, .resumeReading])
        #expect(HomeLayoutPreset.standard.phoneOrder == [.verseOfDay, .timer, .resumeReading])
        #expect(HomeLayoutPreset.reading.phoneOrder == [.verseOfDay, .streaks, .savedVerses, .readingPlan, .resumeReading])
        #expect(HomeLayoutPreset.study.phoneOrder == [.verseOfDay, .study, .readingPlan, .recentNotes, .savedVerses, .resumeReading])
        #expect(HomeLayoutPreset.prayer.phoneOrder == [.timer, .dailyFocus, .today, .resumeReading])
    }

    @Test
    func welcomePresetUsesTheRequestedDashboardColumns() {
        let layout = HomeLayoutPreset.welcome.dashboardColumns

        #expect(layout.verseOfDayWidth == .oneColumn)
        #expect(layout.left.first == .setup)
        #expect(layout.middle.first == .verseOfDay)
        #expect(layout.right.first == .resumeReading)
    }

    @Test
    func defaultPresetUsesTheRequestedDashboardColumns() {
        let layout = HomeLayoutPreset.standard.dashboardColumns

        #expect(layout.verseOfDayWidth == .oneColumn)
        #expect(layout.left.first == .verseOfDay)
        #expect(layout.middle.first == .resumeReading)
        #expect(layout.right.first == .timer)
    }

    @Test
    func readingPresetUsesTheRequestedDashboardColumns() {
        let layout = HomeLayoutPreset.reading.dashboardColumns

        #expect(layout.verseOfDayWidth == .allColumns)
        // Hidden cards follow in the columns, ready to be shown again.
        #expect(layout.stackedCards(in: .left).prefix(2) == [.resumeReading, .streaks])
        #expect(layout.middle.first == .readingPlan)
        #expect(layout.right.first == .savedVerses)
    }

    @Test
    func studyPresetUsesTheRequestedDashboardColumns() {
        let layout = HomeLayoutPreset.study.dashboardColumns

        #expect(layout.verseOfDayWidth == .leftTwoColumns)
        #expect(layout.stackedCards(in: .left).first == .study)
        #expect(layout.middle.prefix(2) == [.readingPlan, .recentNotes])
        #expect(layout.right.prefix(2) == [.savedVerses, .resumeReading])
    }

    @Test
    func prayerPresetUsesTheRequestedDashboardColumns() {
        let layout = HomeLayoutPreset.prayer.dashboardColumns

        #expect(layout.verseOfDayWidth == .oneColumn)
        #expect(layout.left.prefix(2) == [.timer, .dailyFocus])
        #expect(layout.middle.first == .today)
        #expect(layout.right.first == .resumeReading)
    }

    @Test
    func dashboardPresetsShowCardsInEveryColumn() {
        for preset in HomeLayoutPreset.allCases {
            let layout = preset.dashboardColumns
            for column in HomeColumn.allCases {
                #expect(layout.stackedCards(in: column).contains(where: preset.visibleCards.contains), "\(preset.title): \(column.title)")
            }
        }
    }

    @Test
    func dashboardPresetsShowOnlyTheirOwnCardsAtTheTopOfEachColumn() {
        // Every shown card is placed in the columns before any hidden one, so hidden cards
        // never sit between the curated cards.
        for preset in HomeLayoutPreset.allCases {
            let layout = preset.dashboardColumns
            for column in HomeColumn.allCases {
                let cards = layout[column]
                let firstHidden = cards.firstIndex { !preset.visibleCards.contains($0) } ?? cards.endIndex
                #expect(cards[firstHidden...].allSatisfy { !preset.visibleCards.contains($0) }, "\(preset.title): \(column.title)")
            }
        }
    }

    @Test
    func presetOrderRetainsEveryCardForFutureCustomization() {
        for preset in HomeLayoutPreset.allCases {
            for usesDashboard in [false, true] {
                let order = preset.orderedCards(usesDashboard: usesDashboard)
                #expect(order.count == HomeCardID.allCases.count)
                #expect(Set(order) == Set(HomeCardID.allCases))
            }
        }
    }

    @Test @MainActor
    func aNewInstallStartsWithTheWelcomeSetup() {
        #expect(Set(HomeCardID.allCases).subtracting(HomeLayoutStore.baselineHidden) == HomeLayoutPreset.welcome.visibleCards)
    }
}
