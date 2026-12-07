import XCTest

/// The guided prayer session from start to summary: the Next Guided Prayer row on Home's card, the setup sheet,
/// Next through the pages, Amen, and Done. Uses the starter prayer, which needs no saved topics,
/// so the test doesn't depend on (or change) what's in the simulator's prayer list.
final class GuidedPrayerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += [
            "-UITesting",
            // The timer card in Guided mode.
            "-guidedPrayerPresets", "YES"
        ]
    }

    @MainActor
    func testStarterSessionRunsFromBeginToSummary() throws {
        app.launchArguments += ["-prayerSessionTimeToListen", "NO"]
        app.launch()
        try openSetupFromHomeCard()

        // Pray Without a List starts the starter prayer, whether or not there are topics.
        let starterToggle = app.switches["prayerSetupStarterToggle"]
        XCTAssertTrue(starterToggle.waitForExistence(timeout: 5))
        if starterToggle.value as? String != "1" {
            starterToggle.switches.firstMatch.tap()
        }
        XCTAssertEqual(app.staticTexts["prayerTimerSetupSummary"].label, "4 topics")
        app.buttons["prayerTimerSetupStartButton"].press(forDuration: 1.5)

        // The arrow moves from the welcome page through the 4 topics, then Amen on the closing.
        try goThroughPages(topicCount: 4)

        // Every topic reached counts; there's nothing to confirm.
        XCTAssertTrue(app.staticTexts["Amen"].waitForExistence(timeout: 5))
        XCTAssertTrue(summaryLine.label.hasSuffix("· 4 topics"), summaryLine.label)
        XCTAssertFalse(app.staticTexts["Up Next When You Pray"].exists, "The starter prayer has no list to preview.")
        let done = app.buttons["prayerSessionDoneButton"]
        XCTAssertTrue(done.exists)
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "Done closes the prayer screen.")
    }

    /// With saved topics, reaching them counts them, and a Pray Once topic is archived with
    /// the choice to keep it.
    @MainActor
    func testReachedTopicsCountAndPrayOnceCanBeKept() throws {
        app.launchArguments += ["-UITestPrayerTopics", "-prayerSessionTimeToListen", "YES"]
        app.launch()
        try openSetupFromHomeCard()

        let starterToggle = app.switches["prayerSetupStarterToggle"]
        XCTAssertTrue(starterToggle.waitForExistence(timeout: 5))
        if starterToggle.value as? String == "1" {
            starterToggle.switches.firstMatch.tap()
        }
        app.buttons["prayerTimerSetupStartButton"].press(forDuration: 1.5)

        // The welcome page lists what this prayer holds.
        let upcoming = app.descendants(matching: .any)["prayerSessionUpcomingTopics"]
        XCTAssertTrue(upcoming.waitForExistence(timeout: 8))
        XCTAssertTrue(upcoming.label.contains("UI Test Topic") && upcoming.label.contains("UI Test Pray Once"), upcoming.label)

        try goThroughPages(topicCount: 2, includeListen: true)

        XCTAssertTrue(app.staticTexts["Amen"].waitForExistence(timeout: 5))
        XCTAssertTrue(summaryLine.label.hasSuffix("· 2 topics"), summaryLine.label)
        let prayed = app.descendants(matching: .any)["prayerSessionPrayedList"]
        XCTAssertTrue(prayed.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "UI Test Topic")).firstMatch.exists,
                      "The topics prayed for are listed.")
        XCTAssertTrue(app.staticTexts["Up Next When You Pray"].exists, "Suggested shows what comes up next.")
        let keep = app.buttons["Keep Praying"]
        XCTAssertTrue(keep.exists)
        keep.tap()
        XCTAssertTrue(app.buttons["Kept"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Answered")).firstMatch.exists,
                       "The wrap-up doesn't ask about answered prayers.")

        // New Prayer Note saves a prayer note, and the page then says so.
        app.buttons["prayerSessionWriteButton"].tap()
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["What did you sense, hear, or want to remember?"].exists)
        app.textViews.firstMatch.tap()
        app.textViews.firstMatch.typeText("Be still.")
        save.tap()
        XCTAssertTrue(app.descendants(matching: .any)["prayerSessionReflectionSaved"].waitForExistence(timeout: 5))

        let done = app.buttons["prayerSessionDoneButton"]
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5), "Done closes the prayer screen.")
    }

    @MainActor
    func testClosingFromTheWelcomePageSkipsTheSummary() throws {
        app.launch()
        try openSetupFromHomeCard()

        let starterToggle = app.switches["prayerSetupStarterToggle"]
        XCTAssertTrue(starterToggle.waitForExistence(timeout: 5))
        if starterToggle.value as? String != "1" {
            starterToggle.switches.firstMatch.tap()
        }
        app.buttons["prayerTimerSetupStartButton"].press(forDuration: 1.5)

        let close = app.buttons["End prayer time"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        close.tap()
        XCTAssertFalse(app.buttons["prayerSessionDoneButton"].waitForExistence(timeout: 2),
                       "Nothing was reached, so there's nothing to wrap up.")
        XCTAssertTrue(close.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testFindVerseStaysOpenWhileSearchingNewTopic() throws {
        app.launch()
        let prayerTab = app.tabBars.buttons["Prayer"]
        XCTAssertTrue(prayerTab.waitForExistence(timeout: 10))
        prayerTab.tap()

        let addMenu = app.buttons["prayerListAddMenu"]
        XCTAssertTrue(addMenu.waitForExistence(timeout: 5))
        addMenu.tap()
        app.buttons["New Topic"].tap()

        let findVerse = app.buttons["prayerTopicFindVerseButton"]
        XCTAssertTrue(findVerse.waitForExistence(timeout: 5))
        findVerse.tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("peace")
        XCTAssertTrue(app.navigationBars["Add Verses"].exists, "The verse picker stays open while searching.")
        XCTAssertEqual(search.value as? String, "peace")
    }

    @MainActor
    func testFindVerseStaysOpenWhileSearchingExistingTopic() throws {
        app.launchArguments += ["-UITestPrayerTopics"]
        app.launch()
        let prayerTab = app.tabBars.buttons["Prayer"]
        XCTAssertTrue(prayerTab.waitForExistence(timeout: 10))
        prayerTab.tap()

        let topic = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "UI Test Topic")).firstMatch
        XCTAssertTrue(topic.waitForExistence(timeout: 5))
        topic.tap()

        let findVerse = app.buttons["prayerTopicFindVerseButton"]
        XCTAssertTrue(findVerse.waitForExistence(timeout: 5))
        findVerse.tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Psalm 23")
        XCTAssertTrue(app.navigationBars["Add Verses"].exists, "The verse picker stays open while editing.")
        XCTAssertEqual(search.value as? String, "Psalm 23")
    }

    /// From the welcome page, taps the arrow through every topic and, when enabled, the Be Still
    /// page to the closing page, then Amen. The arrow's "Page N of M" checks each step.
    @MainActor
    private func goThroughPages(topicCount: Int, includeListen: Bool = false) throws {
        // Welcome, the topics, optional Be Still page, and the closing.
        let pageCount = topicCount + (includeListen ? 3 : 2)
        let arrow = app.buttons["prayerSessionNextButton"]
        XCTAssertTrue(arrow.waitForExistence(timeout: 8))
        XCTAssertTrue(waitForValue("Page 1 of \(pageCount)", of: arrow))
        for page in 1...topicCount {
            // The arrow ignores taps until the last scroll settles, which takes longer with
            // larger text, so a tap that lands too soon is tried again, as a person would.
            let next = "Page \(page + 1) of \(pageCount)"
            var tries = 0
            repeat {
                arrow.tap()
                tries += 1
            } while !waitForValue(next, of: arrow, timeout: 2) && tries < 4
            XCTAssertEqual(arrow.value as? String, next, "The arrow moves on to the next page.")
        }

        if includeListen {
            // The last topic leads to Be Still, where the arrow waits a moment before appearing.
            let listen = app.descendants(matching: .any)["prayerSessionListenPage"]
            var listenTries = 0
            repeat {
                if arrow.exists { arrow.tap() }
                listenTries += 1
            } while !arrow.waitForNonExistence(timeout: 2) && listenTries < 4
            XCTAssertTrue(listen.exists, "Be Still comes after the last topic.")
            XCTAssertTrue(arrow.waitForExistence(timeout: 15), "The arrow comes back after a moment of stillness.")
            XCTAssertEqual(arrow.value as? String, "Page \(topicCount + 2) of \(pageCount)")
        }
        // The last page before closing leads there, where Amen replaces the arrow.
        var tries = 0
        repeat {
            if arrow.exists { arrow.tap() }
            tries += 1
        } while !arrow.waitForNonExistence(timeout: 2) && tries < 4
        XCTAssertFalse(arrow.exists, "The closing page has Amen instead of the arrow.")
        let amen = app.buttons["prayerSessionAmenButton"]
        XCTAssertTrue(amen.waitForExistence(timeout: 5))
        amen.tap()
    }

    private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let matches = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        return XCTWaiter.wait(for: [matches], timeout: timeout) == .completed
    }

    /// "12 minutes in prayer · 5 topics" under Amen.
    private var summaryLine: XCUIElement {
        app.staticTexts["prayerSessionSummaryLine"]
    }

    /// Scrolls Home to the timer card and opens the guided setup sheet from its "Next Guided
    /// Prayer" row. (Begin starts the session straight away.)
    @MainActor
    private func openSetupFromHomeCard() throws {
        XCTAssertTrue(app.otherElements["homeView"].waitForExistence(timeout: 10))
        // By label: on iPad, Home's dashboard gives its cards' controls its own identifier.
        let begin = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Next Guided Prayer")).firstMatch
        for _ in 0..<15 where !(begin.exists && begin.isHittable) {
            app.swipeUp()
        }
        if !(begin.exists && begin.isHittable) {
            add(XCTAttachment(string: app.debugDescription))
            XCTFail("The Guided Prayer card's Next Guided Prayer row isn't reachable on Home.")
        }
        begin.tap()
    }
}
