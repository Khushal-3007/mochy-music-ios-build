import XCTest

final class MochyUITests: XCTestCase {
    @MainActor
    func testHomeReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_HOME_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.staticTexts["Random plays"].waitForExistence(timeout: 45))
        capture("Home approval", app)
    }

    @MainActor
    func testHomeSearchAndPlaylistPersistence() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launch()

        XCTAssertTrue(app.staticTexts["Release picks"].firstMatch.waitForExistence(timeout: 10))
        capture("Rebuilt Home", app)

        app.buttons["rebuild-tab-search"].tap()
        XCTAssertTrue(app.textFields["rebuild-search"].waitForExistence(timeout: 8))
        capture("Rebuilt Search", app)

        app.buttons["rebuild-tab-library"].tap()
        XCTAssertTrue(app.textFields["rebuild-library-search"].waitForExistence(timeout: 8))
        capture("Rebuilt Library", app)
        app.buttons["New playlist"].firstMatch.tap()
        let create = app.alerts["New playlist"]
        XCTAssertTrue(create.waitForExistence(timeout: 5))
        let playlist = "Video test " + String(UUID().uuidString.prefix(6))
        create.textFields.firstMatch.tap()
        create.textFields.firstMatch.typeText(playlist)
        create.buttons["Create"].tap()
        app.terminate()
        app.launch()

        app.buttons["rebuild-tab-library"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Playlists")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts[playlist].waitForExistence(timeout: 8))
    }

    @MainActor
    func testLocalPlaybackLyricsAndQueue() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] = "1"
        app.launch()

        let open = app.buttons["Open player"]
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        open.tap()
        let track = app.staticTexts["rebuild-track-title"]
        XCTAssertTrue(track.waitForExistence(timeout: 8))
        XCTAssertEqual(track.label, "Fixture first")
        let pause = app.buttons["rebuild-player-transport"]
        let playing = expectation(for: NSPredicate(format: "exists == true AND label == %@", "Pause"),
                                  evaluatedWith: pause)
        wait(for: [playing], timeout: 8)
        pause.tap()
        capture("Rebuilt player", app)
        app.buttons["Lyrics"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-lyrics-page"].waitForExistence(timeout: 8))
        capture("Rebuilt lyrics page", app)
        app.buttons["Back to cover"].tap()
        app.buttons["Queue"].tap()
        XCTAssertTrue(app.staticTexts["Fixture next"].waitForExistence(timeout: 5))
        app.staticTexts["Fixture next"].tap()
        app.buttons["Done"].tap()
        let next = expectation(for: NSPredicate(format: "exists == true AND label == %@", "Fixture next"),
                               evaluatedWith: track)
        wait(for: [next], timeout: 8)
    }

    @MainActor
    func testLyricsPageReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_LYRICS_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-lyrics-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.5)
        capture("Lyrics page review", app)
    }

    @MainActor
    func testTurntableReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_TURNTABLE_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-turntable-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.5)
        capture("Turntable review", app)
    }

    @MainActor
    func testStylesReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_STYLES_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-styles-selector"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Styles"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.5)
        capture("Styles review", app)
    }

    @MainActor
    func testFullViewReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_FULLVIEW_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-fullview-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.0)
        capture("Full view review", app)
    }

    @MainActor
    func testIpodReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_IPOD_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-ipod-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.0)
        capture("iPod review", app)
    }

    @MainActor
    func testBedsideReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_BEDSIDE_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-bedside-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.0)
        capture("Bedside review", app)
    }

    @MainActor
    func testCoverReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_COVER_REVIEW"] = "1"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-cover-page"].waitForExistence(timeout: 90))
        XCTAssertTrue(app.staticTexts["Zinda"].waitForExistence(timeout: 45))
        Thread.sleep(forTimeInterval: 2.0)
        capture("Cover review", app)
    }

    @MainActor
    func testProfileAndAudioLabReview() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launch()
        app.buttons["rebuild-tab-profile"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-profile-screen"].waitForExistence(timeout: 15))
        capture("Profile review", app)
        app.buttons["rebuild-open-audiolab"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-audiolab-screen"].waitForExistence(timeout: 15))
        capture("Audio Lab review", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
