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
        capture("01-home")
        app.buttons["artwork-caption"].tap()
        XCTAssertTrue(app.buttons["View the museum record"].waitForExistence(timeout: 5))
        capture("01a-artwork")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["View the museum record"].waitForNonExistence(timeout: 5))
        let addFirst = app.buttons["Add your first discovery"]
        reveal(addFirst, in: app)
        addFirst.tap()
        let homeSearch = app.textFields["add-search"]
        XCTAssertTrue(homeSearch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Home"].isSelected)
        capture("01b-add-from-home")
        app.buttons["close-add"].tap()
        XCTAssertTrue(homeSearch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Home"].isSelected)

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
        XCTAssertTrue(app.navigationBars["New Discovery"].waitForExistence(timeout: 5))
        let closeAdd = app.buttons["close-add"]
        XCTAssertTrue(closeAdd.exists)
        XCTAssertEqual(app.buttons["discovery-date"].label, "Today")
        app.buttons["Masterpiece"].tap()
        expect(app.buttons["Masterpiece"], value: "Selected")
        app.buttons["Enjoyed it"].tap()
        app.buttons["Enjoyed it"].tap()
        expect(app.buttons["Enjoyed it"], value: "")
        app.buttons["Masterpiece"].tap()
        app.switches["Heard in concert"].switches.firstMatch.tap()
        XCTAssertEqual(app.switches["Heard in concert"].value as? String, "1")
        let romanze = app.buttons["Movement II, Romanze"]
        reveal(romanze, in: app)
        romanze.tap()
        expect(romanze, value: "Favorite")
        let note = app.descendants(matching: .any)["discovery-note"]
        reveal(note, in: app)
        note.tap()
        note.typeText("Stormy and operatic.")
        capture("07-new-discovery")
        app.buttons["Save"].tap()
        XCTAssertTrue(closeAdd.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Discovered"].waitForExistence(timeout: 5))
        reveal(app.staticTexts["Heard in concert"], in: app)
        let rating = NSPredicate(format: "label CONTAINS 'Masterpiece' OR value CONTAINS 'Masterpiece'")
        XCTAssertTrue(app.descendants(matching: .any).matching(rating).firstMatch.exists)
        capture("08-work-discovered")
        let toListen = app.switches["To Listen"]
        reveal(toListen, in: app)
        toListen.switches.firstMatch.tap()
        reveal(app.images["Favourite"], in: app)
        capture("09-work-movements")
        let edit = app.buttons["Edit discovery"]
        reveal(edit, in: app)
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit Discovery"].waitForExistence(timeout: 5))
        expect(app.buttons["Masterpiece"], value: "Selected")
        expect(app.buttons["Movement II, Romanze"], value: "Favorite")
        let remove = app.buttons["Remove from discoveries"]
        reveal(remove, in: app)
        remove.tap()
        let warning = app.staticTexts["Its date, rating, note and “Heard in concert” will be erased."]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        capture("09b-remove-confirmation")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 5))
        closeAdd.tap()
        XCTAssertTrue(closeAdd.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Discovered"].exists)

        app.tabBars.buttons["Add"].tap()
        let addSearch = app.textFields["add-search"]
        XCTAssertTrue(addSearch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Catalogue"].isSelected)
        addSearch.tap()
        addSearch.typeText("boléro ravel")
        let bolero = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Boléro'")).firstMatch
        XCTAssertTrue(bolero.waitForExistence(timeout: 5))
        capture("10-add-search")
        bolero.tap()
        XCTAssertTrue(app.navigationBars["New Discovery"].waitForExistence(timeout: 5))
        app.navigationBars["New Discovery"].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(addSearch.waitForExistence(timeout: 5))
        XCTAssertEqual(addSearch.value as? String, "boléro ravel")
        XCTAssertTrue(bolero.exists)
        bolero.tap()
        XCTAssertTrue(app.buttons["Remove date"].waitForExistence(timeout: 5))
        app.buttons["Remove date"].tap()
        XCTAssertTrue(app.buttons["Add date"].exists)
        capture("10a-new-discovery-undated")
        app.buttons["Save"].tap()
        XCTAssertTrue(addSearch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Catalogue"].isSelected)
        XCTAssertFalse(app.tabBars.buttons["Add"].isSelected)
        XCTAssertTrue(app.staticTexts["Discovered"].exists)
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
        let concertoRow = row(app, "Piano Concerto No. 20")
        let boleroRow = row(app, "Boléro")
        XCTAssertTrue(concertoRow.waitForExistence(timeout: 5))
        XCTAssertTrue(boleroRow.exists)
        XCTAssertLessThan(boleroRow.frame.minY, concertoRow.frame.minY)
        XCTAssertEqual(daily.label, dailyLabel)

        app.tabBars.buttons["Add"].tap()
        XCTAssertTrue(addSearch.waitForExistence(timeout: 5))
        addSearch.tap()
        addSearch.typeText("elgar cello concerto")
        let elgar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cello Concerto in E minor'")).firstMatch
        XCTAssertTrue(elgar.waitForExistence(timeout: 5))
        elgar.tap()
        XCTAssertTrue(app.navigationBars["New Discovery"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(addSearch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Home"].isSelected)
        let elgarRow = row(app, "Cello Concerto")
        XCTAssertTrue(elgarRow.waitForExistence(timeout: 5))
        XCTAssertLessThan(elgarRow.frame.minY, boleroRow.frame.minY)
        app.swipeUp(velocity: .slow)
        capture("14-home-after")
    }

    @MainActor
    private func row(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title + ",")).firstMatch
    }

    @MainActor
    private func expect(_ element: XCUIElement, value: String) {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter.wait(for: [expectation], timeout: 5)
        XCTAssertEqual(result, .completed, "\(element) value")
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
