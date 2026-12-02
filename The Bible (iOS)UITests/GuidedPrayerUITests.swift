import XCTest

/// The guided prayer session from start to summary: the Next Guided Prayer row on Home's card, the setup sheet,
/// Prayed · Next, Skip, Amen, and Done. Uses the starter prayer, which needs no saved topics,
/// so the test doesn't depend on (or change) what's in the simulator's prayer list.
final class GuidedPrayerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += [
            "-UITesting",
            // The timer card in Guided mode.
            "-prayerTimerKind", "prayer",
            "-guidedPrayerPresets", "YES"
        ]
    }

    @MainActor
    func testStarterSessionRunsFromBeginToSummary() throws {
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

        // Welcome, then the first topic.
        let next = app.buttons["Next"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 8))
        next.tap()

        // Every topic page has its own buttons; the first is on Gratitude, the second on Confession.
        let prayedNext = app.buttons.matching(identifier: "prayerSessionPrayedNextButton")
        let skip = app.buttons.matching(identifier: "prayerSessionSkipButton")
        XCTAssertTrue(prayedNext.element(boundBy: 0).waitForExistence(timeout: 5))
        XCTAssertEqual(prayedNext.count, 4, "Each of the 4 starter topics has Prayed · Next.")
        prayedNext.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Prayed"].waitForExistence(timeout: 5), "Marking a topic shows its Prayed badge.")
        skip.element(boundBy: 1).tap()

        let amen = app.buttons["prayerSessionAmenButton"]
        XCTAssertTrue(amen.waitForExistence(timeout: 5))
        amen.tap()

        // Only the topic marked Prayed · Next counts; Skip never marks.
        XCTAssertTrue(app.staticTexts["You prayed for 1 topic"].waitForExistence(timeout: 5))
        let done = app.buttons["prayerSessionDoneButton"]
        XCTAssertTrue(done.exists)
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
