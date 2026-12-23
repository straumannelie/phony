import XCTest

nonisolated final class JourneyUITests: XCTestCase {
    @MainActor
    func testCatalogueAndPersonalDataWorkEndToEnd() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store"]
        app.launch()

        let daily = app.descendants(matching: .any)["daily-discovery"]
        XCTAssertTrue(daily.waitForExistence(timeout: 10))
        let dailyLabel = daily.label
        XCTAssertFalse(dailyLabel.isEmpty)
        XCTAssertTrue(app.staticTexts["No dated discovery yet."].exists)
        capture("01-home")

        app.tabBars.buttons["Composers"].tap()
        XCTAssertTrue(app.staticTexts["John Adams"].waitForExistence(timeout: 5))
        capture("02-composers")
        search(app, "chostakovitch")
        XCTAssertTrue(app.staticTexts["Dmitri Shostakovich"].waitForExistence(timeout: 5))
        capture("03-composers-search")
        app.staticTexts["Dmitri Shostakovich"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer-progress"].waitForExistence(timeout: 5))
        capture("04-composer")
        let symphony = "Symphony no. 5 in D minor, op. 47"
        XCTAssertTrue(app.staticTexts[symphony].waitForExistence(timeout: 5))
        app.staticTexts[symphony].tap()
        XCTAssertTrue(app.navigationBars[symphony].waitForExistence(timeout: 5))
        let composerLink = app.collectionViews.buttons["Shostakovich"]
        reveal(composerLink, in: app)
        composerLink.tap()
        XCTAssertTrue(app.navigationBars["Shostakovich"].waitForExistence(timeout: 5))
        swipeBack(app)
        XCTAssertTrue(app.navigationBars[symphony].waitForExistence(timeout: 5))
        swipeBack(app)
        XCTAssertTrue(app.navigationBars["Shostakovich"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Catalogue"].tap()
        search(app, "kv 466")
        let concerto = app.staticTexts["Piano Concerto no. 20 in D minor, K.466"]
        XCTAssertTrue(concerto.waitForExistence(timeout: 5))
        capture("05-catalogue-search")
        concerto.tap()
        XCTAssertTrue(app.buttons["Mark as discovered"].waitForExistence(timeout: 5))
        capture("06-work")
        app.buttons["Mark as discovered"].tap()
        XCTAssertTrue(app.switches["Set a date"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Set a date"].value as? String, "1")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Rating'")).firstMatch.tap()
        app.buttons["Masterpiece"].tap()
        app.switches["Heard live"].switches.firstMatch.tap()
        XCTAssertEqual(app.switches["Heard live"].value as? String, "1")
        let note = app.textViews["discovery-note"]
        note.tap()
        note.typeText("Stormy and operatic.")
        capture("07-discovery-form")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Discovered"].waitForExistence(timeout: 5))
        reveal(app.staticTexts["Heard live"], in: app)
        capture("08-work-discovered")
        let toListen = app.switches["To Listen"]
        reveal(toListen, in: app)
        toListen.switches.firstMatch.tap()
        let romanze = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'II. Romanze'")).firstMatch
        reveal(romanze, in: app)
        romanze.tap()
        XCTAssertTrue(app.images["Favourite"].waitForExistence(timeout: 5))
        capture("09-work-movements")
        let remove = app.buttons["Remove discovery"]
        reveal(remove, in: app)
        remove.tap()
        let warning = app.staticTexts["Its date, rating, note and “Heard live” will be erased."]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        capture("09b-remove-confirmation")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.3)).tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Discovered"].exists)

        app.tabBars.buttons["Add"].tap()
        let closeAdd = app.buttons["close-add"]
        XCTAssertTrue(closeAdd.waitForExistence(timeout: 5))
        search(app, "boléro ravel")
        XCTAssertTrue(app.staticTexts["Boléro"].waitForExistence(timeout: 5))
        capture("10-add-search")
        app.staticTexts["Boléro"].tap()
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(app.images["Discovered"].waitForExistence(timeout: 5))
        if !closeAdd.exists {
            app.buttons["Close"].firstMatch.tap()
        }
        XCTAssertTrue(closeAdd.waitForExistence(timeout: 5))
        closeAdd.tap()
        XCTAssertTrue(closeAdd.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Catalogue"].isSelected)
        XCTAssertFalse(app.tabBars.buttons["Add"].isSelected)
        capture("10b-tab-kept")

        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.buttons["Edit Top 4"].waitForExistence(timeout: 5))
        app.buttons["Edit Top 4"].tap()
        XCTAssertTrue(app.buttons["John Adams"].waitForExistence(timeout: 5))
        app.buttons["John Adams"].tap()
        let composerField = app.searchFields.firstMatch
        composerField.tap()
        composerField.typeText("albeniz")
        app.buttons["Isaac Albéniz"].tap()
        XCTAssertTrue(app.buttons["Isaac Albéniz, Selected"].waitForExistence(timeout: 5))
        capture("11-top-4-editor")
        XCTAssertTrue(app.buttons["Save"].isHittable)
        app.buttons["Save"].tap()
        XCTAssertTrue(app.buttons["Isaac Albéniz"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["John Adams"].exists)
        XCTAssertTrue(app.buttons["Prepare JSON export"].waitForExistence(timeout: 5))
        app.buttons["Prepare JSON export"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Share phony-export-'"))
                .firstMatch.waitForExistence(timeout: 5)
        )
        capture("12-library")
        app.staticTexts["Masterpieces"].tap()
        XCTAssertTrue(app.staticTexts["Piano Concerto no. 20 in D minor, K.466"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Boléro"].exists)
        capture("13-masterpieces")

        app.tabBars.buttons["Home"].tap()
        XCTAssertTrue(app.staticTexts["Piano Concerto no. 20 in D minor, K.466"].waitForExistence(timeout: 5))
        XCTAssertEqual(daily.label, dailyLabel)
        capture("14-home-after")
    }

    @MainActor
    private func search(_ app: XCUIApplication, _ text: String) {
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text + "\n")
    }

    @MainActor
    private func swipeBack(_ app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
        edge.press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
            withVelocity: .slow, thenHoldForDuration: 0.05)
    }

    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
