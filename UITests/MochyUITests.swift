import XCTest

final class MochyUITests: XCTestCase {

    @MainActor
    func testMusicXPlaybackNavigation() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_RESTORE_TEST"] = "1"
        app.launch()
        let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Play Home audio")).firstMatch
        guard play.waitForExistence(timeout: 25) else { XCTFail("Fixture unavailable"); return }
        play.tap()
        let open = app.buttons["Open player"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        for (tab, target) in [("search", "rebuild-search"), ("library", "velora-grid-search"), ("home", "velora-feature-")] {
            app.descendants(matching: .any)["rebuild-tab-" + tab].firstMatch.tap()
            let item = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", target)).firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 8))
            XCTAssertTrue(open.exists)
            capture("Playing across " + tab, app)
        }
    }

    @MainActor
    func testMusicXRestoresPausedQueue() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_RESTORE_TEST"] = "1"
        app.launch()
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("Fixture unavailable"); return }
        feature.tap()
        app.buttons["deck-play"].tap()
        let open = app.buttons["Open player"]
        guard open.waitForExistence(timeout: 10) else { XCTFail("Playback unavailable"); return }
        open.tap()
        let controls = app.buttons["rebuild-player-transport"]
        XCTAssertTrue(controls.waitForExistence(timeout: 8))
        if controls.label == "Pause" { controls.tap() }
        let paused = expectation(for: NSPredicate(format: "label == %@", "Play"), evaluatedWith: controls)
        wait(for: [paused], timeout: 8)
        app.buttons["Close player"].firstMatch.tap()
        let title = open.value as? String
        let transport = app.buttons["musicx-mini-transport"]
        capture("Paused before relaunch", app)
        app.terminate()
        app.launch()
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        XCTAssertEqual(open.value as? String, title)
        XCTAssertTrue(transport.waitForExistence(timeout: 8))
        XCTAssertEqual(transport.label, "Play")
        capture("Restored paused track", app)
    }

    @MainActor
    func testMusicXPlayerStyles() {
        let app = XCUIApplication()
        app.launchEnvironment["MUSICX_RESET_PLAYER_STYLE"] = "1"
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_LYRICS_TEST"] = "1"
        app.launch()
        let open = app.buttons["Open player"]
        guard open.waitForExistence(timeout: 25) else { XCTFail("Audio fixture unavailable"); return }
        open.tap()
        app.buttons["Playback options"].tap()
        app.buttons["Styles"].firstMatch.tap()
        let styles = [("Turntable", "turntable"), ("Full view", "fullview"), ("iPod", "ipod"), ("Bedside", "bedside"), ("Cover", "cover")]
        for (i, style) in styles.enumerated() {
            if i > 0 { app.buttons["Styles"].firstMatch.tap() }
            let dot = app.buttons["rebuild-style-dot-" + style.0]
            guard dot.waitForExistence(timeout: 8) else { XCTFail("Style selector missing"); return }
            dot.tap()
            app.buttons["rebuild-styles-set"].tap()
            let page = app.descendants(matching: .any)["rebuild-" + style.1 + "-page"]
            guard page.waitForExistence(timeout: 8) else { XCTFail("Missing style " + style.0); return }
            capture("Player style " + style.0, app)
        }
    }

    @MainActor
    func testMusicXSleepTimerControls() {
        let app = XCUIApplication()
        app.launchEnvironment["MUSICX_RESET_PLAYER_STYLE"] = "1"
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_LYRICS_TEST"] = "1"
        app.launch()
        let open = app.buttons["Open player"]
        guard open.waitForExistence(timeout: 25) else { XCTFail("Audio fixture unavailable"); return }
        open.tap()
        app.buttons["Playback options"].tap()
        app.buttons["Sleep timer"].tap()
        let preset = app.buttons["musicx-sleep-preset-5"]
        guard preset.waitForExistence(timeout: 8) else { XCTFail("Sleep timer unavailable"); return }
        XCTAssertFalse(app.buttons["musicx-sleep-cancel"].exists)
        preset.tap()
        let countdown = app.staticTexts["musicx-sleep-countdown"]
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        capture("Sleep timer running", app)
        let pause = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Pause timer")).firstMatch
        XCTAssertTrue(pause.waitForExistence(timeout: 10), "Pause control")
        pause.tap()
        let pausedState = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Timer paused")).firstMatch
        XCTAssertTrue(pausedState.waitForExistence(timeout: 10), "Timer must enter paused state")
        let paused = countdown.label
        RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        XCTAssertEqual(countdown.label, paused)
        capture("Sleep timer paused", app)
        let resume = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Resume timer")).firstMatch
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        resume.tap()
        app.buttons["Done"].tap()
        app.buttons["Playback options"].tap()
        app.buttons["Sleep timer"].tap()
        XCTAssertTrue(countdown.waitForExistence(timeout: 5))
        let cancel = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Cancel timer")).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 10))
        cancel.tap()
        XCTAssertTrue(app.staticTexts["Timer off"].waitForExistence(timeout: 5))
        capture("Sleep timer cleared", app)
    }

    @MainActor
    func testMusicXLyricsTiming() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_LYRICS_TEST"] = "1"
        app.launch()
        let open = app.buttons["Open player"]
        guard open.waitForExistence(timeout: 25) else { XCTFail("Timed fixture unavailable"); return }
        open.tap()
        app.buttons["Lyrics"].tap()
        let line = app.buttons["musicx-lyric-line-1"]
        guard line.waitForExistence(timeout: 10) else { XCTFail("Timed lines unavailable"); return }
        capture("Timed lyrics", app)
        line.tap()
        let sought = expectation(for: NSPredicate(format: "selected == true"), evaluatedWith: line)
        wait(for: [sought], timeout: 8)
        capture("Lyrics tap seeks", app)
        app.buttons["Playback options"].tap()
        let offset = app.staticTexts["musicx-lyric-offset"]
        app.buttons["Reset lyrics offset"].tap()
        app.buttons["Lyrics later by 0.25 s"].tap()
        XCTAssertTrue(offset.label.contains("0.25"))
        capture("Lyrics timing offset", app)
        app.buttons["Reset lyrics offset"].tap()
        app.buttons["Done"].firstMatch.tap()
        capture("Lyrics timing reset", app)
    }

    @MainActor
    func testMusicXQueueTransport() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launch()
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("Fixture catalog unavailable"); return }
        feature.tap()
        let play = app.buttons["deck-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        play.tap()
        let open = app.buttons["Open player"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        let transport = app.buttons["rebuild-player-transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 10))
        let current = app.staticTexts["rebuild-track-title"]
        let original = current.label
        if transport.label == "Pause" { transport.tap() }
        capture("Now Playing paused", app)
        app.buttons["Queue"].tap()
        let first = app.buttons["musicx-queue-row-0"]
        let second = app.buttons["musicx-queue-row-1"]
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        XCTAssertTrue(first.isSelected)
        capture("Queue current and upcoming", app)
        let shuffle = app.buttons["musicx-queue-shuffle"]
        let repeatMode = app.buttons["musicx-queue-repeat"]
        XCTAssertTrue(shuffle.exists)
        XCTAssertTrue(repeatMode.exists)
        app.buttons["Edit"].tap()
        capture("Queue editing", app)
        app.buttons["Done"].firstMatch.tap()
        if !second.exists {
            app.buttons["Queue"].tap()
        }
        XCTAssertTrue(second.waitForExistence(timeout: 8))
        second.tap()
        XCTAssertTrue(second.isSelected)
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(current.waitForExistence(timeout: 8))
        XCTAssertNotEqual(current.label, original)
        capture("Queue selection updates player", app)
    }

    @MainActor
    func testMusicXLibraryLifecycle() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launch()
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("Fixture catalog unavailable"); return }
        let tab = app.descendants(matching: .any)["rebuild-tab-library"].firstMatch
        if tab.exists { tab.tap() } else { app.tabBars.buttons["Library"].tap() }
        let playlists = app.buttons["musicx-grid-playlists"]
        XCTAssertTrue(playlists.waitForExistence(timeout: 8))
        playlists.tap()
        XCTAssertTrue(playlists.isSelected)
        XCTAssertTrue(app.staticTexts["Your playlists"].waitForExistence(timeout: 8))
        capture("Library playlists selected", app)
        let manage = app.buttons["Manage library"].firstMatch
        manage.tap()
        let create = app.buttons["New playlist"].firstMatch
        for _ in 0..<4 {
            if create.exists && create.isHittable { break }
            app.swipeUp()
        }
        guard create.exists && create.isHittable else { XCTFail("New playlist unavailable"); return }
        create.tap()
        let alert = app.alerts["New playlist"]
        XCTAssertTrue(alert.waitForExistence(timeout: 8))
        alert.textFields.firstMatch.tap()
        let name = "QA " + String(UUID().uuidString.prefix(6))
        alert.textFields.firstMatch.typeText(name)
        alert.buttons["Create"].tap()
        let count = app.staticTexts["musicx-playlist-count"]
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        capture("Playlist created", app)
        app.buttons["Add songs"].tap()
        let add = app.buttons["Add Home audio 1"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(count.waitForExistence(timeout: 8))
        XCTAssertEqual(count.label, "1 song")
        capture("Playlist with saved song", app)
        app.buttons["Rename playlist"].tap()
        let rename = app.alerts["Rename playlist"]
        XCTAssertTrue(rename.waitForExistence(timeout: 8))
        let field = rename.textFields.firstMatch
        field.tap()
        field.typeText(" updated")
        rename.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars[name + " updated"].waitForExistence(timeout: 8))
        capture("Playlist renamed", app)
    }

    @MainActor
    func testMusicXSearchRecoveryAndFilters() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launchEnvironment["MUSICX_SEARCH_TEST"] = "1"
        app.launch()
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("Fixture music unavailable"); return }
        let tab = app.descendants(matching: .any)["rebuild-tab-search"].firstMatch
        if tab.exists { tab.tap() } else { app.tabBars.buttons["Search"].tap() }
        let field = app.textFields["rebuild-search"]
        guard field.waitForExistence(timeout: 10) else { XCTFail("Search unavailable"); return }
        let categories = app.buttons["Retry categories"]
        XCTAssertTrue(categories.waitForExistence(timeout: 8))
        capture("Search categories recoverable failure", app)
        categories.tap()
        XCTAssertTrue(app.buttons["Fixture category"].waitForExistence(timeout: 8) || app.staticTexts["Fixture category"].exists)
        func submit(_ value: String) {
            let clear = app.buttons["Clear search"]
            if clear.exists { clear.tap() }
            field.tap()
            field.typeText(value + "\n")
        }
        submit("alpha")
        submit("beta")
        let catalog = app.descendants(matching: .any)["musicx-search-catalog"].firstMatch
        XCTAssertTrue(catalog.waitForExistence(timeout: 10))
        XCTAssertTrue(catalog.staticTexts["Home audio 2"].waitForExistence(timeout: 10))
        XCTAssertFalse(catalog.staticTexts["Home audio 1"].exists)
        capture("Search recent request result", app)
        let albums = app.buttons["musicx-filter-Albums"]
        albums.tap()
        XCTAssertTrue(app.staticTexts["Fixture album"].waitForExistence(timeout: 10))
        XCTAssertTrue(albums.isSelected)
        capture("Search Albums filter", app)
        submit("retry")
        let retry = app.buttons["Retry search"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10))
        capture("Search failure", app)
        retry.tap()
        XCTAssertTrue(app.staticTexts["Home audio 3"].waitForExistence(timeout: 10))
        capture("Search retry recovered", app)
    }

    @MainActor
    func testMusicXWholeAppSmoke() {
        let app = XCUIApplication()
        app.launchEnvironment["MUSICX_RESET_PLAYER_STYLE"] = "1"
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launch()
        func tab(_ name: String) -> XCUIElement {
            let id = "rebuild-tab-" + name.lowercased()
            let identified = app.descendants(matching: .any).matching(identifier: id).firstMatch
            if identified.exists { return identified }
            return app.tabBars.buttons[name].firstMatch
        }
        let home = tab("Home")
        XCTAssertTrue(home.waitForExistence(timeout: 20), "Native Home tab")
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("Home catalog fixture missing"); return }
        capture("01 Home", app)
        feature.tap()
        let play = app.buttons["deck-play"]
        guard play.waitForExistence(timeout: 10) else { XCTFail("Mix deck missing"); return }
        capture("02 Mixes", app)
        play.tap()
        let open = app.buttons["Open player"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        capture("03 Mini player", app)
        open.tap()
        let transport = app.buttons["rebuild-player-transport"]
        guard transport.waitForExistence(timeout: 10) else { XCTFail("Full player missing"); return }
        capture("04 Now playing", app)
        if transport.label == "Pause" { transport.tap() }
        app.buttons["Lyrics"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-lyrics-page"].waitForExistence(timeout: 8))
        capture("05 Lyrics", app)
        app.buttons["Back to cover"].tap()
        app.buttons["Queue"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 8))
        capture("06 Queue", app)
        app.buttons["Done"].tap()
        app.buttons["Close player"].firstMatch.tap()
        tab("Library").tap()
        let grid = app.textFields["velora-grid-search"]
        guard grid.waitForExistence(timeout: 10) else { XCTFail("Collection grid missing"); return }
        capture("07 Library", app)
        let playlists = app.buttons["musicx-grid-playlists"]
        playlists.tap()
        XCTAssertTrue(playlists.isSelected)
        XCTAssertTrue(app.staticTexts["Your playlists"].waitForExistence(timeout: 8))
        capture("08 Playlists", app)
        tab("Search").tap()
        let search = app.textFields["rebuild-search"]
        guard search.waitForExistence(timeout: 10) else { XCTFail("Search missing"); return }
        capture("09 Search", app)
        search.tap()
        search.typeText("Music X")
        XCTAssertEqual(search.value as? String, "Music X")
        capture("10 Search editing", app)
        app.buttons["Close search keyboard"].tap()
        tab("Home").tap()
        let profile = app.buttons["Open profile"].firstMatch
        guard profile.waitForExistence(timeout: 10) else { XCTFail("Profile entry missing"); return }
        // A native controller can briefly report an underlying view as non-hittable
        // after its tab selection animation. Exercise the actual visible touch point.
        if profile.isHittable { profile.tap() }
        else {
            let frame = profile.frame
            XCTAssertTrue(app.frame.contains(CGPoint(x: frame.midX, y: frame.midY)))
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: frame.midX, dy: frame.midY)).tap()
        }
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-profile-screen"].waitForExistence(timeout: 8))
        capture("11 Profile", app)
        app.swipeUp()
        let audio = app.buttons["rebuild-open-audiolab"].firstMatch
        if audio.exists && audio.isHittable {
            audio.tap()
            XCTAssertTrue(app.descendants(matching: .any)["rebuild-audiolab-screen"].waitForExistence(timeout: 8))
            capture("12 Audio Lab", app)
            let rate = app.buttons["musicx-speed-1.5"]
            XCTAssertTrue(rate.waitForExistence(timeout: 8))
            rate.tap()
            XCTAssertEqual(app.staticTexts["musicx-current-playback-speed"].label, "1.5×")
            capture("13 Playback speed", app)
            app.buttons["musicx-speed-1.0"].tap()
        } else { XCTFail("Audio Lab could not be reached") }
    }

    @MainActor
    func testUntagCardScroll() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launch()
        let feature = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard feature.waitForExistence(timeout: 25) else { XCTFail("No featured mix"); return }
        feature.tap()
        let fan = app.descendants(matching: .any).matching(identifier: "velora-fan").firstMatch
        XCTAssertTrue(fan.waitForExistence(timeout: 8))

        func expectPosition(_ position: Int) {
            let settled = NSPredicate(format: "value == %@", "\(position) of 6")
            expectation(for: settled, evaluatedWith: fan)
            waitForExpectations(timeout: 7)
        }
        expectPosition(1)
        app.buttons["Previous cover"].tap()
        expectPosition(6)
        app.buttons["Next cover"].tap()
        expectPosition(1)

        let center = fan.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        // Untag advances a full card for a 140-point drag.
        let left = center.withOffset(CGVector(dx: -140, dy: 0))
        center.press(forDuration: 0.05, thenDragTo: left, withVelocity: .slow, thenHoldForDuration: 0.2)
        expectPosition(2)
        let right = center.withOffset(CGVector(dx: 140, dy: 0))
        center.press(forDuration: 0.05, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.2)
        expectPosition(1)
        XCTAssertTrue(app.buttons["deck-play"].exists)
    }

    @MainActor
    func testVeloraLiveCatalog() {
        let app = XCUIApplication()
        app.launch()
        let live = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier != %@", "velora-feature-", "velora-feature-saved")).firstMatch
        let ready = live.waitForExistence(timeout: 40)
        guard ready else { XCTFail("No online mix returned"); return }
        Thread.sleep(forTimeInterval: 6)
        capture("Live Home artwork", app)
        live.tap()
        let play = app.buttons["deck-play"]
        let opened = play.waitForExistence(timeout: 30)
        XCTAssertTrue(opened, "No tracks in first online mix")
        Thread.sleep(forTimeInterval: 4)
        capture("Live mix artwork", app)
        app.buttons["rebuild-tab-library"].tap()
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "grid-")).firstMatch
        let hasAlbum = tile.waitForExistence(timeout: 30)
        guard hasAlbum else { XCTFail("No live albums"); return }
        Thread.sleep(forTimeInterval: 4)
        capture("Live album grid artwork", app)
        tile.tap()
        XCTAssertTrue(play.waitForExistence(timeout: 30))
    }

    @MainActor
    func testVeloraFlow() {
        let app = XCUIApplication()
        app.launchEnvironment["VELORA_TEST"] = "1"
        app.launch()
        let mix = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "velora-feature-")).firstMatch
        guard mix.waitForExistence(timeout: 25) else { XCTFail("No mix"); return }
        let direct = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Play Home audio")).firstMatch
        XCTAssertTrue(direct.waitForExistence(timeout: 5))
        direct.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        mix.tap()
        let play = app.buttons["deck-play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        app.buttons["Next cover"].tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        app.buttons["rebuild-tab-library"].tap()
        let search = app.textFields["velora-grid-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        app.buttons["rebuild-tab-home"].tap()
        XCTAssertTrue(mix.waitForExistence(timeout: 8))
        app.buttons["rebuild-tab-library"].tap()
        app.buttons["Playlists"].firstMatch.tap()
        app.buttons["Change grid size"].tap()
        search.tap()
        search.typeText("Home audio 2")
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "grid-"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 8))
        XCTAssertEqual(rows.count, 1)
        app.keyboards.buttons["Done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 8))
        let add = app.buttons["Manage library"]
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 8), "Add Music must present the library sheet")
        let importFiles = app.buttons["Import files"]
        if !importFiles.isHittable { app.swipeUp() }
        XCTAssertTrue(importFiles.waitForExistence(timeout: 8))
        done.tap()
    }
    @MainActor
    func testDevifySplashBeforeHome() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launch()
        let home = app.buttons["rebuild-tab-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        XCTAssertFalse(app.images["recording-launch-mark"].exists)
        let hero = app.staticTexts["Release picks"].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 8))
        XCTAssertTrue(home.isHittable)
        capture("Home after the reveal", app)
    }

    @MainActor
    func testHomeScrollPinsTitleAndKeepsNavigation() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_HOME_SCROLL_FIXTURE"] = "1"
        app.launch()
        let home = app.buttons["rebuild-tab-home"]
        let profile = app.buttons["Open profile"]
        XCTAssertTrue(home.waitForExistence(timeout: 8))
        XCTAssertTrue(profile.waitForExistence(timeout: 8))
        XCTAssertEqual(profile.value as? String, "At top of Home")
        capture("Home at top", app)
        app.swipeUp()
        let pinned = expectation(for: NSPredicate(format: "value == %@", "Home title pinned"), evaluatedWith: profile)
        wait(for: [pinned], timeout: 8)
        XCTAssertTrue(home.isHittable, "The selected Home tab must remain actionable")
        XCTAssertTrue(profile.isHittable, "The profile button must remain actionable")
        capture("Home title and rails after swipe", app)
        app.swipeDown()
        app.swipeDown()
        let unpinned = expectation(for: NSPredicate(format: "value == %@", "At top of Home"), evaluatedWith: profile)
        wait(for: [unpinned], timeout: 8)
        capture("Home returned to top", app)
    }

    @MainActor
    func testHomeHeroSpeedDialAndRandomPlayback() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_HOME_ACTIONS_FIXTURE"] = "1"
        app.launch()
        let view = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "View")).firstMatch
        XCTAssertTrue(view.waitForExistence(timeout: 15))
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.20, dy: 0.32))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.87, dy: 0.32))
        right.press(forDuration: 0.05, thenDragTo: left)
        let summon = app.buttons["home-summon-speed-dial"]
        XCTAssertTrue(summon.waitForExistence(timeout: 8))
        summon.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        let dialTrack = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "home-speed-dial-track-", "Home audio 1")).firstMatch
        XCTAssertTrue(dialTrack.waitForExistence(timeout: 5))
        capture("Home Speed Dial open", app)
        XCTAssertTrue(dialTrack.isHittable)
        dialTrack.tap()
        let miniPlayer = app.buttons["Open player"]
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 8))

        let roll = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "roll!!")).firstMatch
        capture("Home after picking a Speed Dial track", app)
        // Selecting the first track inserts a Continue page ahead of Speed Dial.
        func rollOnScreen() -> Bool {
            guard roll.exists else { return false }
            let center = CGPoint(x: roll.frame.midX, y: roll.frame.midY)
            return app.frame.insetBy(dx: 20, dy: 20).contains(center)
        }
        for _ in 0..<3 {
            if rollOnScreen() { break }
            right.press(forDuration: 0.05, thenDragTo: left)
        }
        guard rollOnScreen() else {
            capture("Random plays not in the viewport", app)
            XCTFail("Random plays must enter the viewport after paging through Home")
            return
        }
        capture("Random plays visible before rolling", app)
        roll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let changed = expectation(for: NSPredicate(format: "value MATCHES %@", "Home audio [2-6]"),
                                  evaluatedWith: miniPlayer)
        wait(for: [changed], timeout: 40)
        XCTAssertTrue(rollOnScreen(), "Random plays must stay visible after starting the selected track")
        capture("Home after Random plays selected a track", app)
        miniPlayer.tap()
        let transport = app.buttons["rebuild-player-transport"]
        let playing = expectation(for: NSPredicate(format: "label == %@", "Pause"), evaluatedWith: transport)
        wait(for: [playing], timeout: 8)
        XCTAssertTrue(app.staticTexts["rebuild-track-title"].label.range(of: #"^Home audio [2-6]$"#, options: .regularExpression) != nil)
        capture("Random plays reached the playing track", app)
    }

    @MainActor
    func testMainTabsKeepConsistentNavigationAndReturnToHome() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launch()
        let home = app.buttons["rebuild-tab-home"]
        let search = app.buttons["rebuild-tab-search"]
        let library = app.buttons["rebuild-tab-library"]
        let profile = app.buttons["rebuild-tab-profile"]
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        let navY = home.frame.midY

        search.tap()
        XCTAssertTrue(app.textFields["rebuild-search"].waitForExistence(timeout: 8))
        XCTAssertTrue(search.isSelected)
        XCTAssertEqual(search.frame.midY, navY, accuracy: 2)
        capture("QA Search tab resting state", app)
        let field = app.textFields["rebuild-search"]
        field.tap()
        field.typeText("Mochy QA")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: home)
        wait(for: [gone], timeout: 8)
        capture("QA Search keyboard and hidden tab bar", app)
        app.buttons["Close search keyboard"].tap()
        XCTAssertTrue(library.waitForExistence(timeout: 8))

        library.tap()
        XCTAssertTrue(app.textFields["rebuild-library-search"].waitForExistence(timeout: 8))
        XCTAssertTrue(library.isSelected)
        XCTAssertEqual(library.frame.midY, navY, accuracy: 2)
        app.buttons["All"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["All Songs"].waitForExistence(timeout: 8))
        capture("QA Library All Songs destination", app)

        profile.tap()
        XCTAssertTrue(app.buttons["Edit profile"].waitForExistence(timeout: 8))
        XCTAssertTrue(profile.isSelected)
        XCTAssertEqual(profile.frame.midY, navY, accuracy: 2)
        capture("QA Profile tab", app)

        search.tap()
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        XCTAssertEqual(field.value as? String, "Mochy QA")
        capture("QA Search query retained after tab changes", app)
        home.tap()
        XCTAssertTrue(app.staticTexts["Release picks"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertTrue(home.isSelected)
        capture("QA Home after visiting all tabs", app)
    }

    @MainActor
    func testHomeScrollSurvivesTabSwitch() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_HOME_SCROLL_FIXTURE"] = "1"
        app.launch()
        let home = app.buttons["rebuild-tab-home"]
        let title = app.staticTexts["rebuild-pinned-home-title"]
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Open profile"].waitForExistence(timeout: 8))
        XCTAssertFalse(title.exists)
        app.swipeUp()
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let pinnedY = title.frame.midY
        capture("QA Home before tab switch", app)
        app.buttons["rebuild-tab-search"].tap()
        XCTAssertTrue(app.textFields["rebuild-search"].waitForExistence(timeout: 8))
        XCTAssertTrue(title.waitForNonExistence(timeout: 5), "Inactive Home heading remained exposed in Search")
        home.tap()
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertEqual(title.frame.midY, pinnedY, accuracy: 2)
        capture("QA Home retains scroll across tabs", app)
    }

    @MainActor
    func testLibraryAllSongsIndexAndSearch() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_HOME_ACTIONS_FIXTURE"] = "1"
        app.launch()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "View")).firstMatch.waitForExistence(timeout: 20))
        let library = app.buttons["rebuild-tab-library"]
        library.tap()
        XCTAssertTrue(app.textFields["rebuild-library-search"].waitForExistence(timeout: 8))
        app.buttons["All"].firstMatch.tap()
        let query = app.textFields["library-all-songs-search"]
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        let jump = app.buttons["Jump to H"]
        XCTAssertTrue(jump.waitForExistence(timeout: 5))
        XCTAssertTrue(jump.isEnabled)
        jump.tap()
        capture("QA All Songs alphabet and indexed list", app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "indexed-track-"))
        XCTAssertGreaterThan(rows.count, 1, "Expected multiple unfiltered songs")
        query.tap()
        query.typeText("Home audio 4")
        XCTAssertTrue(app.staticTexts["1 song"].waitForExistence(timeout: 8))
        XCTAssertEqual(rows.count, 1)
        XCTAssertTrue(rows.firstMatch.label.contains("Home audio 4"), rows.firstMatch.label)
        capture("QA All Songs filtered by an in-list query", app)
    }

    @MainActor
    func testHomePlaylistRailOpensLibraryPlaylist() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launch()
        let home = app.buttons["rebuild-tab-home"]
        XCTAssertTrue(home.waitForExistence(timeout: 12))
        app.buttons["rebuild-tab-library"].tap()
        let create = app.buttons["New playlist"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 8))
        create.tap()
        let dialog = app.alerts["New playlist"]
        XCTAssertTrue(dialog.waitForExistence(timeout: 8))
        let name = "Home QA " + String(UUID().uuidString.prefix(6))
        dialog.textFields.firstMatch.tap()
        dialog.textFields.firstMatch.typeText(name)
        dialog.buttons["Create"].tap()
        home.tap()
        let tile = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                                   "home-playlist-", name)).firstMatch
        for _ in 0..<3 {
            if tile.exists, app.frame.insetBy(dx: 10, dy: 105).contains(CGPoint(x: tile.frame.midX, y: tile.frame.midY)) {
                break
            }
            app.swipeUp()
        }
        XCTAssertTrue(tile.waitForExistence(timeout: 8))
        capture("QA Home shows the Library playlist", app)
        let point = CGPoint(x: tile.frame.midX, y: tile.frame.minY + 50)
        guard app.frame.insetBy(dx: 10, dy: 90).contains(point) else {
            return XCTFail("Playlist artwork is outside the usable viewport")
        }
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: point.x, dy: point.y)).tap()
        XCTAssertTrue(app.navigationBars[name].waitForExistence(timeout: 8))
        capture("QA Home playlist opens its actual destination", app)
    }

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
        let profileCode = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "LOCAL PROFILE USR#")).firstMatch
        XCTAssertTrue(profileCode.waitForExistence(timeout: 5))
        let originalCode = profileCode.label
        XCTAssertTrue(originalCode.range(of: #"^LOCAL PROFILE USR#[0-9A-F]{12}$"#, options: .regularExpression) != nil)
        app.terminate()
        app.launch()
        app.buttons["rebuild-tab-profile"].tap()
        XCTAssertTrue(profileCode.waitForExistence(timeout: 5))
        XCTAssertEqual(profileCode.label, originalCode)
        capture("Profile review", app)
        app.buttons["rebuild-open-audiolab"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-audiolab-screen"].waitForExistence(timeout: 15))
        capture("Audio Lab review", app)
    }

    @MainActor
    func testInteractiveBehaviorAndBottomScrollClearance() {
        let app = XCUIApplication()
        app.launchEnvironment["MOCHY_REBUILD_FIXTURE"] = "1"
        app.launchEnvironment["MOCHY_REBUILD_PLAYBACK_FIXTURE"] = "1"
        app.launch()

        let openPlayer = app.buttons["Open player"]
        XCTAssertTrue(openPlayer.waitForExistence(timeout: 15))

        // 1. Verify bottom content on Library scrolls completely above navbar + mini-player and is hittable
        app.buttons["rebuild-tab-library"].tap()
        let newPlaylist = app.buttons["New playlist"].firstMatch
        XCTAssertTrue(newPlaylist.waitForExistence(timeout: 8))
        app.swipeUp()
        XCTAssertTrue(newPlaylist.isHittable, "Bottom Library button must clear navbar + mini-player")

        // 2. Verify bottom content on Profile scrolls completely above navbar + mini-player and is hittable
        app.buttons["rebuild-tab-profile"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-profile-screen"].waitForExistence(timeout: 8))
        app.swipeUp()
        let settingsBtn = app.buttons["rebuild-open-settings"].firstMatch
        XCTAssertTrue(settingsBtn.waitForExistence(timeout: 5))
        XCTAssertTrue(settingsBtn.isHittable, "Bottom Settings card on Profile must clear navbar + mini-player")
        settingsBtn.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // 3. Verify Audio Lab interactive controls
        let audioLabBtn = app.buttons["rebuild-open-audiolab"].firstMatch
        XCTAssertTrue(audioLabBtn.waitForExistence(timeout: 5))
        audioLabBtn.tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-audiolab-screen"].waitForExistence(timeout: 8))
        app.buttons["musicx-speed-1.5"].tap()
        XCTAssertEqual(app.staticTexts["musicx-current-playback-speed"].label, "1.5×")
        app.buttons["musicx-speed-1.0"].tap()
        XCTAssertEqual(app.staticTexts["musicx-current-playback-speed"].label, "1×")
        XCTAssertFalse(app.buttons["Studio"].exists)
        XCTAssertFalse(app.buttons["Equalizer"].exists)

        // 4. Open Flagship player, test timeline scrub, play/pause, and Styles Selector switching
        openPlayer.tap()
        let title = app.staticTexts["rebuild-track-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let transport = app.buttons["rebuild-player-transport"]
        XCTAssertTrue(transport.waitForExistence(timeout: 5))
        if transport.label == "Pause" { transport.tap() }

        let slider = app.descendants(matching: .any)["rebuild-flagship-seek"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        let elapsed = app.staticTexts["rebuild-player-elapsed"]
        let before = elapsed.label
        let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.5))
        let end = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        let sought = expectation(for: NSPredicate(format: "label != %@ AND label MATCHES %@", before, "0:(1[5-9]|2[0-2])"),
                                 evaluatedWith: elapsed)
        wait(for: [sought], timeout: 8)

        // Open Styles Selector via Playback options -> Styles
        app.buttons["Playback options"].tap()
        let stylesOption = app.buttons["Styles"].firstMatch
        XCTAssertTrue(stylesOption.waitForExistence(timeout: 5))
        stylesOption.tap()
        let selector = app.descendants(matching: .any)["rebuild-styles-selector"]
        XCTAssertTrue(selector.waitForExistence(timeout: 8))

        // Select Turntable and tap Set
        app.buttons["rebuild-style-dot-Turntable"].tap()
        XCTAssertEqual(app.staticTexts["rebuild-style-active"].label, "Turntable")
        app.buttons["rebuild-styles-set"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-turntable-page"].waitForExistence(timeout: 8))

        // Switch from Turntable -> Full View and verify tap-to-hide controls
        app.buttons["Styles"].firstMatch.tap()
        XCTAssertTrue(selector.waitForExistence(timeout: 8))
        app.buttons["rebuild-style-dot-Full view"].tap()
        XCTAssertEqual(app.staticTexts["rebuild-style-active"].label, "Full view")
        app.buttons["rebuild-styles-set"].tap()
        let fullView = app.descendants(matching: .any)["rebuild-fullview-page"]
        XCTAssertTrue(fullView.waitForExistence(timeout: 8))
        app.buttons["rebuild-fullview-hide-controls"].tap()
        let reveal = app.buttons["rebuild-fullview-show-controls"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 5))
        reveal.tap()
        XCTAssertTrue(app.buttons["Lyrics"].waitForExistence(timeout: 5))

        // Switch from Full View -> iPod and test MENU -> Styles, then Bedside -> Cover
        app.buttons["Styles"].firstMatch.tap()
        XCTAssertTrue(selector.waitForExistence(timeout: 8))
        app.buttons["rebuild-style-dot-iPod"].tap()
        XCTAssertEqual(app.staticTexts["rebuild-style-active"].label, "iPod")
        app.buttons["rebuild-styles-set"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-ipod-page"].waitForExistence(timeout: 8))
        app.buttons["Styles"].firstMatch.tap()
        XCTAssertTrue(selector.waitForExistence(timeout: 8))
        app.buttons["rebuild-style-dot-Bedside"].tap()
        XCTAssertEqual(app.staticTexts["rebuild-style-active"].label, "Bedside")
        app.buttons["rebuild-styles-set"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-bedside-page"].waitForExistence(timeout: 8))

        // Switch to Cover via Bedside Styles and verify Cover screen + close back to tabs
        app.buttons["Styles"].firstMatch.tap()
        XCTAssertTrue(selector.waitForExistence(timeout: 8))
        app.buttons["rebuild-style-dot-Cover"].tap()
        XCTAssertEqual(app.staticTexts["rebuild-style-active"].label, "Cover")
        app.buttons["rebuild-styles-set"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["rebuild-cover-page"].waitForExistence(timeout: 8))

        // Close player and verify Search tab scroll clearance
        app.buttons["Close player"].firstMatch.tap()
        app.buttons["rebuild-tab-search"].tap()
        XCTAssertTrue(app.textFields["rebuild-search"].waitForExistence(timeout: 8))
        app.swipeUp()
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
