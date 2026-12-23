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
        let adams = button(app, containing: "Adams")
        XCTAssertTrue(adams.waitForExistence(timeout: 5))
        capture("02-composers")
        app.buttons["Era, All Eras"].tap()
        app.buttons["Baroque"].tap()
        XCTAssertTrue(app.buttons["Era, Baroque"].waitForExistence(timeout: 5))
        XCTAssertTrue(button(app, containing: "Albinoni").waitForExistence(timeout: 5))
        XCTAssertFalse(adams.exists)
        app.buttons["composers-mode"].tap()
        XCTAssertTrue(button(app, containing: "Tomaso Albinoni").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Era, Baroque"].exists)
        capture("02b-composers-list-baroque")
        app.buttons["Era, Baroque"].tap()
        app.buttons["All Eras"].tap()
        XCTAssertTrue(button(app, containing: "John Adams").waitForExistence(timeout: 5))
        let composerSearch = app.textFields["composer-search"]
        composerSearch.tap()
        composerSearch.typeText("chostakovitch\n")
        let shostakovich = button(app, containing: "Dmitri Shostakovich")
        XCTAssertTrue(shostakovich.waitForExistence(timeout: 5))
        app.buttons["composers-mode"].tap()
        XCTAssertTrue(button(app, containing: "Shostakovich").waitForExistence(timeout: 5))
        XCTAssertEqual(composerSearch.value as? String, "chostakovitch")
        XCTAssertFalse(adams.exists)
        capture("03-composers-search-gallery")
        button(app, containing: "Shostakovich").tap()
        let progress = app.descendants(matching: .any)["composer-progress"]
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertTrue(app.links["biography-source"].exists || app.buttons["biography-source"].exists)
        capture("04-composer")
        app.buttons["all-works"].tap()
        let orchestral = button(app, containing: "Orchestral")
        XCTAssertTrue(orchestral.waitForExistence(timeout: 5))
        capture("04a-all-works")
        app.buttons["A–Z"].tap()
        XCTAssertFalse(orchestral.exists)
        capture("04b-all-works-a-z")
        app.buttons["By Genre"].tap()
        orchestral.tap()
        XCTAssertTrue(app.staticTexts["Orchestral"].waitForExistence(timeout: 5))
        capture("04c-genre")
        swipeBack(app)
        XCTAssertTrue(orchestral.waitForExistence(timeout: 5))
        swipeBack(app)
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        let fifth = row(app, "Symphony No. 5")
        reveal(fifth, in: app)
        fifth.tap()
        XCTAssertTrue(app.buttons["mark-as-discovered"].waitForExistence(timeout: 5))
        expect(app.buttons["work-to-listen"], value: "Off")
        XCTAssertFalse(app.buttons["edit-discovery"].exists)
        capture("05-work-undiscovered")
        app.buttons["Dmitri Shostakovich"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        swipeBack(app)
        XCTAssertTrue(app.buttons["mark-as-discovered"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Catalogue"].tap()
        search(app, "kv 466")
        let concerto = app.staticTexts["Piano Concerto no. 20 in D minor, K.466"]
        XCTAssertTrue(concerto.waitForExistence(timeout: 5))
        capture("05-catalogue-search")
        concerto.tap()
        XCTAssertTrue(app.buttons["mark-as-discovered"].waitForExistence(timeout: 5))
        capture("06-work")
        app.buttons["mark-as-discovered"].tap()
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
        let discoveredBlock = app.descendants(matching: .any)["work-discovered"]
        XCTAssertTrue(discoveredBlock.waitForExistence(timeout: 5))
        XCTAssertTrue(discoveredBlock.label.contains("Heard in concert"))
        let rating = NSPredicate(format: "label CONTAINS 'Masterpiece' OR value CONTAINS 'Masterpiece'")
        XCTAssertTrue(app.descendants(matching: .any).matching(rating).firstMatch.exists)
        expect(app.descendants(matching: .any)["Movement II, Romanze"], value: "Favorite")
        capture("08-work-discovered")
        app.buttons["work-to-listen"].tap()
        expect(app.buttons["work-to-listen"], value: "On")
        reveal(app.staticTexts["Stormy and operatic."], in: app)
        capture("09-work-note")
        let edit = app.buttons["edit-discovery"]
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
        XCTAssertTrue(discoveredBlock.exists)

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
        XCTAssertTrue(app.descendants(matching: .any)["work-discovered"].exists)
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
        let export = app.buttons["Prepare JSON export"]
        reveal(export, in: app)
        export.tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Share phony-export-'"))
                .firstMatch.waitForExistence(timeout: 5)
        )
        capture("12-library")
        app.swipeDown(velocity: .slow)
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
        elgarRow.tap()
        XCTAssertTrue(app.buttons["edit-discovery"].waitForExistence(timeout: 5))
        app.buttons["work-to-listen"].tap()
        expect(app.buttons["work-to-listen"], value: "On")
        capture("15-work-elgar")
        app.buttons["Edward Elgar"].tap()
        XCTAssertTrue(progress.waitForExistence(timeout: 5))
        XCTAssertTrue(progress.label.hasPrefix("1,"))
        progress.tap()
        XCTAssertTrue(row(app, "Cello Concerto").waitForExistence(timeout: 5))
        capture("16-my-discoveries")
        app.buttons["A–Z"].tap()
        XCTAssertTrue(row(app, "Cello Concerto").waitForExistence(timeout: 5))
    }

    @MainActor
    private func button(_ app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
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
