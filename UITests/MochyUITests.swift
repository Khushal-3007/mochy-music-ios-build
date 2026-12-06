import XCTest

final class MochyUITests: XCTestCase {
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
    private func capture(_ name: String, _ app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
