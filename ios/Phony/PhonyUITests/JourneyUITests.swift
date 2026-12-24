import XCTest

nonisolated final class JourneyUITests: XCTestCase {
    @MainActor
    func testHomeAndComposersLeadToAWork() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store"]
        app.launch()

        let daily = app.descendants(matching: .any)["daily-discovery"]
        XCTAssertTrue(daily.waitForExistence(timeout: 10))
        XCTAssertFalse(daily.label.isEmpty)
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
        let bartok = button(app, containing: "Bartók")
        XCTAssertTrue(bartok.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Main Composers"].exists)
        capture("02-composers")
        app.buttons["Era, All Eras"].tap()
        app.buttons["Baroque"].tap()
        XCTAssertTrue(app.buttons["Era, Baroque"].waitForExistence(timeout: 5))
        XCTAssertTrue(button(app, containing: "Albinoni").waitForExistence(timeout: 5))
        XCTAssertFalse(bartok.exists)
        app.buttons["composers-mode"].tap()
        XCTAssertTrue(button(app, containing: "Tomaso Albinoni").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Era, Baroque"].exists)
        capture("02b-composers-list-baroque")
        app.buttons["Era, Baroque"].tap()
        app.buttons["All Eras"].tap()
        XCTAssertTrue(button(app, containing: "Béla Bartók").waitForExistence(timeout: 5))
        let composerSearch = app.textFields["composer-search"]
        composerSearch.tap()
        composerSearch.typeText("chostakovitch\n")
        let shostakovich = button(app, containing: "Dmitri Shostakovich")
        XCTAssertTrue(shostakovich.waitForExistence(timeout: 5))
        app.buttons["composers-mode"].tap()
        XCTAssertTrue(button(app, containing: "Shostakovich").waitForExistence(timeout: 5))
        XCTAssertEqual(composerSearch.value as? String, "chostakovitch")
        XCTAssertFalse(bartok.exists)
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

    }

    @MainActor
    func testHomeWithoutDiscoveryKeepsThePaintingAndTheFirstAction() throws {
        continueAfterFailure = false
        for (index, daily) in [("16901", "cma-122351"), ("22279", "cma-131338"), ("5044", "cma-83462")].enumerated() {
            let app = XCUIApplication()
            app.launchArguments = [
                "-phony-memory-store", "-phony-daily-work", daily.0, "-phony-artwork", daily.1,
            ]
            app.launch()
            let painting = app.images["daily-painting"]
            XCTAssertTrue(painting.waitForExistence(timeout: 10))
            let addFirst = app.buttons["Add your first discovery"]
            XCTAssertTrue(addFirst.waitForExistence(timeout: 5))
            sleep(1)
            capture("02-home-long-title-\(index + 1)")
            XCTAssertGreaterThanOrEqual(painting.frame.height, 119)
            if app.frame.width >= 402 && addFirst.frame.height < 60 {
                XCTAssertLessThanOrEqual(addFirst.frame.maxY, app.tabBars.firstMatch.frame.minY)
            }
        }
    }

    @MainActor
    func testADiscoveryIsKeptFromTheCatalogueToTheLibrary() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store"]
        app.launch()

        let daily = app.descendants(matching: .any)["daily-discovery"]
        XCTAssertTrue(daily.waitForExistence(timeout: 10))
        let dailyLabel = daily.label
        let progress = app.descendants(matching: .any)["composer-progress"]
        app.tabBars.buttons["Catalogue"].tap()
        let catalogueSearch = app.textFields["catalogue-search"]
        XCTAssertTrue(catalogueSearch.waitForExistence(timeout: 5))
        catalogueSearch.tap()
        catalogueSearch.typeText("kv 466\n")
        let concerto = row(app, "Piano Concerto No. 20")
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
        let saved = app.descendants(matching: .any)["saved-confirmation"]
        XCTAssertTrue(saved.exists)
        capture("07a-saved")
        XCTAssertTrue(saved.waitForNonExistence(timeout: 5))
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
        let counts = app.descendants(matching: .any)["library-counts"]
        XCTAssertTrue(counts.waitForExistence(timeout: 5))
        XCTAssertTrue(counts.label.contains("2") && counts.label.contains("composers"))
        app.buttons["library-title"].tap()
        let givenName = app.textFields["given-name"]
        XCTAssertTrue(givenName.waitForExistence(timeout: 5))
        givenName.typeText("Elie")
        app.buttons["sheet-save"].tap()
        XCTAssertTrue(givenName.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Elie’s Library"].waitForExistence(timeout: 5))
        app.buttons["edit-favorite-composers"].tap()
        addFavorite(app, search: "albeniz", name: "Isaac Albéniz")
        addFavorite(app, search: "chostakovitch", name: "Dmitri Shostakovich")
        capture("11-top-4-editor")
        app.buttons["sheet-save"].tap()
        XCTAssertTrue(app.buttons["favorite-2"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["favorite-1"].label, "Isaac Albéniz")
        XCTAssertEqual(app.buttons["favorite-2"].label, "Dmitri Shostakovich")
        XCTAssertTrue(app.buttons["spine-23310"].exists)
        capture("12-library")
        app.buttons["library-masterpieces"].tap()
        XCTAssertTrue(app.buttons["cover-23310"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'cover-'")).count, 1)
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
    func testLeavingAModifiedDiscoveryAsksFirst() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["spine-24527"].waitForExistence(timeout: 10))
        seek(app.buttons["spine-24527"], in: app)
        app.buttons["spine-24527"].tap()
        let edit = app.buttons["edit-discovery"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5))
        let editing = app.navigationBars["Edit Discovery"]
        let question = app.alerts["Discard your changes?"]
        edit.tap()
        XCTAssertTrue(editing.waitForExistence(timeout: 5))
        dragDown(editing, in: app)
        XCTAssertTrue(editing.waitForNonExistence(timeout: 5))
        XCTAssertFalse(question.exists)

        edit.tap()
        XCTAssertTrue(editing.waitForExistence(timeout: 5))
        app.buttons["Enjoyed it"].tap()
        dragDown(editing, in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        capture("09c-discard-question")
        question.buttons["Keep Editing"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5))
        expect(app.buttons["Enjoyed it"], value: "Selected")
        app.buttons["close-add"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Discard"].tap()
        XCTAssertTrue(editing.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["saved-confirmation"].exists)

        edit.tap()
        XCTAssertTrue(editing.waitForExistence(timeout: 5))
        expect(app.buttons["Enjoyed it"], value: "")
        app.buttons["Enjoyed it"].tap()
        dragDown(editing, in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Discard"].tap()
        XCTAssertTrue(editing.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Add"].tap()
        let search = app.textFields["add-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("boléro ravel")
        let bolero = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Boléro'")).firstMatch
        XCTAssertTrue(bolero.waitForExistence(timeout: 5))
        bolero.tap()
        let adding = app.navigationBars["New Discovery"]
        XCTAssertTrue(adding.waitForExistence(timeout: 5))
        app.buttons["Loved it"].tap()
        adding.buttons["Back"].tap()
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.buttons["Discard"].tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "boléro ravel")
        app.buttons["close-add"].tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    @MainActor
    private func dragDown(_ bar: XCUIElement, in app: XCUIApplication) {
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)),
            withVelocity: .fast, thenHoldForDuration: 0)
    }

    @MainActor
    private func expectAddSearch(_ app: XCUIApplication, from identifier: String) {
        app.buttons[identifier].tap()
        let search = app.textFields["add-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        app.buttons["close-add"].tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
    }

    @MainActor
    func testCatalogueFiltersFindTheControlCases() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store"]
        app.launch()

        app.tabBars.buttons["Add"].tap()
        let addSearch = app.textFields["add-search"]
        XCTAssertTrue(addSearch.waitForExistence(timeout: 10))
        addSearch.tap()
        addSearch.typeText("elgar cello concerto")
        let elgar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cello Concerto in E minor'")).firstMatch
        XCTAssertTrue(elgar.waitForExistence(timeout: 5))
        elgar.tap()
        XCTAssertTrue(app.navigationBars["New Discovery"].waitForExistence(timeout: 5))
        app.buttons["Masterpiece"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(addSearch.waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Catalogue"].tap()
        let formRow = app.buttons["filter-form"]
        XCTAssertTrue(formRow.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["catalogue-reset"].exists)
        let openCatalogue = app.buttons["open-catalogue"]
        XCTAssertTrue(openCatalogue.isHittable)
        XCTAssertLessThanOrEqual(openCatalogue.frame.maxY, app.tabBars.firstMatch.frame.minY)
        capture("20-catalogue")
        choose(app, family: "form", values: ["Concerto"])
        choose(app, family: "instrument", values: ["Cello"])
        expect(formRow, value: "Concerto")
        expect(app.buttons["filter-instrument"], value: "Cello")
        XCTAssertTrue(app.buttons["catalogue-reset"].exists)
        XCTAssertTrue(app.buttons["clear-form"].exists)
        capture("21-catalogue-filters")
        open(app)
        let title = app.staticTexts["results-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Cello Concertos")
        XCTAssertTrue(app.staticTexts["results-summary"].label.hasPrefix("160 works"))
        XCTAssertTrue(app.buttons["results-filters"].label.hasSuffix("Filters (2)"))
        XCTAssertTrue(app.staticTexts["Tomaso Albinoni"].exists)
        capture("22-cello-concertos")
        app.buttons["Discovered"].tap()
        XCTAssertTrue(app.staticTexts["results-summary"].label.hasPrefix("1 work"))
        let elgarRow = row(app, "Cello Concerto")
        XCTAssertTrue(elgarRow.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Edward Elgar"].exists)
        capture("22a-cello-concertos-discovered")
        app.buttons["Undiscovered"].tap()
        XCTAssertTrue(app.staticTexts["results-summary"].label.hasPrefix("159 works"))
        app.buttons["All"].tap()
        app.buttons["results-order"].tap()
        app.buttons["By Title"].tap()
        XCTAssertTrue(app.buttons["Order, By Title"].waitForExistence(timeout: 5))
        capture("22b-cello-concertos-by-title")
        app.buttons["results-filters"].tap()
        XCTAssertTrue(formRow.waitForExistence(timeout: 5))
        expect(formRow, value: "Concerto")
        open(app)
        XCTAssertTrue(app.buttons["Order, By Title"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        app.buttons["catalogue-reset"].tap()
        XCTAssertFalse(app.buttons["catalogue-reset"].waitForExistence(timeout: 2))
        expect(formRow, value: "Any")
        expect(app.buttons["filter-instrument"], value: "Any")
        choose(app, family: "form", values: ["Symphony"])
        choose(app, family: "era", values: ["Romantic"])
        app.buttons["Undiscovered"].tap()
        open(app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Romantic Symphonies")
        XCTAssertTrue(app.staticTexts["results-summary"].label.hasPrefix("113 works"))
        capture("23-romantic-symphonies-undiscovered")
        let top = title.frame.minY
        app.swipeUp(velocity: .slow)
        app.swipeUp(velocity: .slow)
        var scrolled = title.frame.minY
        for _ in 0..<10 {
            sleep(1)
            let now = title.frame.minY
            if now == scrolled { break }
            scrolled = now
        }
        XCTAssertLessThan(scrolled, top - 200)
        let symphonies = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'symphon'"))
        let visible = try XCTUnwrap(
            symphonies.allElementsBoundByIndex.first {
                $0.isHittable && $0.frame.midY > app.frame.height * 0.25 && $0.frame.midY < app.frame.height * 0.8
            })
        visible.tap()
        XCTAssertTrue(app.buttons["mark-as-discovered"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["results-filters"].waitForExistence(timeout: 5))
        XCTAssertEqual(title.frame.minY, scrolled, accuracy: 2)
        capture("23a-position-kept")
        app.buttons["results-filters"].tap()

        app.buttons["clear-form"].tap()
        let search = app.textFields["catalogue-search"]
        search.tap()
        search.typeText("zzzz qqqq\n")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "Catalogue")
        let review = app.buttons["results-review"]
        XCTAssertTrue(review.waitForExistence(timeout: 5))
        capture("24-catalogue-empty")
        review.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "zzzz qqqq")
    }

    @MainActor
    func testAnEmptyLibraryKeepsItsEntriesAndOffersToAdd() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store"]
        app.launch()

        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.buttons["library-add"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["library-masterpieces"].exists)
        XCTAssertEqual(app.buttons["library-title"].label, "Library")
        capture("30-library-empty")
        app.buttons["library-journal"].tap()
        XCTAssertTrue(app.staticTexts["No dated discovery yet"].waitForExistence(timeout: 5))
        capture("30a-journal-empty")
        expectAddSearch(app, from: "journal-add")
        back(app)
        app.buttons["library-all-discoveries"].tap()
        XCTAssertTrue(app.staticTexts["Nothing discovered yet"].waitForExistence(timeout: 5))
        capture("30b-all-discoveries-empty")
        expectAddSearch(app, from: "discoveries-add")
        back(app)
        app.buttons["library-to-listen"].tap()
        let openCatalogue = app.buttons["to-listen-open-catalogue"]
        XCTAssertTrue(openCatalogue.waitForExistence(timeout: 5))
        capture("30c-to-listen-empty")
        openCatalogue.tap()
        XCTAssertTrue(app.textFields["catalogue-search"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.tabBars.buttons["Catalogue"].isSelected)
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(openCatalogue.waitForExistence(timeout: 5))
        back(app)
        app.buttons["library-add"].tap()
        XCTAssertTrue(app.textFields["add-search"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTheLibraryShowsAndEditsTheFavoriteComposers() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["Elie’s Library"].waitForExistence(timeout: 10))
        XCTAssertEqual(
            app.descendants(matching: .any)["library-counts"].label.filter { $0.isNumber || $0.isLetter },
            "15worksby9composers")
        XCTAssertTrue(app.buttons["spine-24527"].waitForExistence(timeout: 5))
        XCTAssertLessThan(app.buttons["spine-24527"].frame.minY, app.buttons["spine-9231"].frame.minY)
        XCTAssertLessThan(app.buttons["spine-9231"].frame.minY, app.buttons["spine-16143"].frame.minY)
        XCTAssertFalse(app.buttons["spine-2797"].exists)
        capture("31-library")
        app.buttons["edit-favorite-composers"].tap()
        XCTAssertTrue(app.buttons["top-4"].waitForExistence(timeout: 5))
        capture("32-favorite-composers")
        app.buttons["top-4"].tap()
        let remove = app.buttons["top-remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        capture("32a-replace-composer")
        remove.tap()
        XCTAssertTrue(app.buttons["top-add"].waitForExistence(timeout: 5))
        let first = app.buttons["top-1"]
        XCTAssertEqual(first.label, "Edward Elgar")
        let handle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'")).firstMatch
        let start =
            handle.exists
            ? handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            : first.coordinate(withNormalizedOffset: CGVector(dx: 1.05, dy: 0.5))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 0, dy: 95)))
        expectLabel(first, "Johann Sebastian Bach")
        app.buttons["sheet-save"].tap()
        expectLabel(app.buttons["favorite-1"], "Johann Sebastian Bach")
        XCTAssertFalse(app.buttons["favorite-4"].exists)

        app.buttons["spine-24527"].tap()
        XCTAssertTrue(app.buttons["edit-discovery"].waitForExistence(timeout: 5))
        back(app)
        seek(app.buttons["library-masterpieces"], in: app)
        app.buttons["library-masterpieces"].tap()
        XCTAssertTrue(app.buttons["cover-24527"].waitForExistence(timeout: 5))
        seek(app.buttons["cover-2797"], in: app)
        capture("33-masterpieces")
        seek(app.buttons["cover-16143"], in: app)
        app.buttons["cover-16143"].tap()
        let nickname = app.staticTexts["work-nickname"]
        XCTAssertTrue(nickname.waitForExistence(timeout: 5))
        XCTAssertEqual(nickname.label, "“Eroica”")
        XCTAssertEqual(app.staticTexts["work-title"].label, "Symphony No. 3")
        capture("33a-work-nickname")
    }

    @MainActor
    func testToListenSortsAndRemoves() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-to-listen"].waitForExistence(timeout: 10))
        reveal(app.buttons["library-to-listen"], in: app)
        app.buttons["library-to-listen"].tap()
        let serenade = row(app, "Serenade for Strings")
        let britten = row(app, "Cello Sonata, Benjamin Britten")
        XCTAssertTrue(serenade.waitForExistence(timeout: 5))
        expect(serenade, value: "Position I")
        capture("34-to-listen")
        choose(app, order: "Composer")
        seek(britten, in: app)
        expect(britten, value: "Position I")
        seek(serenade, in: app)
        expect(serenade, value: "Position II")
        capture("34a-to-listen-composer")
        choose(app, order: "Title")
        seek(serenade, in: app)
        expect(serenade, value: "Position IV")
        capture("34b-to-listen-title")
        seek(britten, in: app)
        britten.swipeLeft(velocity: .slow)
        let removeWork = app.buttons["Remove"]
        if removeWork.waitForExistence(timeout: 2) {
            capture("34c-to-listen-swipe")
            removeWork.tap()
        }
        XCTAssertTrue(britten.waitForNonExistence(timeout: 5))
        seek(serenade, in: app)
        expect(serenade, value: "Position III")
    }

    @MainActor
    func testStatisticsStartEmptyAndCountTheFirstDiscovery() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store", "-phony-tab", "library"]
        app.launch()

        openStatistics(app)
        let total = app.descendants(matching: .any)["statistics-total"]
        XCTAssertEqual(total.label, "0 works discovered")
        XCTAssertTrue(app.staticTexts["No discoveries yet"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["statistics-activity"].exists)
        capture("40-statistics-empty")
        seek(app.buttons["statistics-add"], in: app)
        app.buttons["statistics-add"].tap()
        let search = app.textFields["add-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("elgar cello concerto")
        let elgar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cello Concerto in E minor'")).firstMatch
        XCTAssertTrue(elgar.waitForExistence(timeout: 5))
        elgar.tap()
        XCTAssertTrue(app.navigationBars["New Discovery"].waitForExistence(timeout: 5))
        app.buttons["Save"].tap()
        XCTAssertTrue(search.waitForNonExistence(timeout: 5))
        expectLabel(total, "1 work discovered")
        let activity = app.descendants(matching: .any)["statistics-activity"]
        XCTAssertTrue(activity.waitForExistence(timeout: 5))
        XCTAssertTrue((activity.value as? String ?? "").hasSuffix("1 work"))
        XCTAssertFalse(app.staticTexts["statistics-undated"].exists)
        capture("41-statistics-sparse")
        seek(app.descendants(matching: .any)["bar-Unrated"], in: app)
        XCTAssertEqual(app.descendants(matching: .any)["bar-Unrated"].value as? String, "1 work")
        XCTAssertFalse(app.descendants(matching: .any)["statistics-in-concert"].exists)
        XCTAssertFalse(app.staticTexts["Solo instruments"].exists)
        XCTAssertFalse(app.staticTexts["Most common key"].exists)
        capture("41a-statistics-sparse-end")
    }

    @MainActor
    func testStatisticsDescribeTheCollection() throws {
        continueAfterFailure = false
        let app = launchSample()

        openStatistics(app)
        XCTAssertEqual(app.descendants(matching: .any)["statistics-total"].label, "15 works discovered")
        XCTAssertEqual(app.staticTexts["statistics-undated"].label, "5 undated")
        let elgar = app.buttons["statistics-composer-198"]
        seek(elgar, in: app)
        XCTAssertTrue(elgar.label.hasPrefix("Edward Elgar, "))
        XCTAssertTrue(elgar.label.hasSuffix("essential works discovered"))
        var rated = 0
        for label in ["Not for me", "Enjoyed it", "Loved it", "Masterpiece", "Unrated"] {
            let bar = app.descendants(matching: .any)["bar-\(label)"]
            seek(bar, in: app)
            rated += Int((bar.value as? String ?? "").prefix(while: \.isNumber)) ?? 0
        }
        XCTAssertEqual(rated, 15)
        let concerts = app.descendants(matching: .any)["statistics-in-concert"]
        seek(concerts, in: app)
        XCTAssertTrue(concerts.label.contains("3"))
        capture("42-statistics-sample-end")
        seek(elgar, in: app)
        elgar.tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer-progress"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testStatisticsOfAWideCollectionShowEverySection() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store", "-phony-sample-wide-collection", "-phony-tab", "library"]
        app.launch()

        openStatistics(app)
        XCTAssertTrue(app.staticTexts["Top 5 Composers"].waitForExistence(timeout: 5))
        capture("43-statistics-top")
        seek(app.descendants(matching: .any)["bar-Baroque"], in: app)
        capture("43a-statistics-eras")
        seek(app.descendants(matching: .any)["bar-Unrated"], in: app)
        capture("43b-statistics-ratings")
        seek(app.descendants(matching: .any)["solo-Cello"], in: app)
        seek(app.descendants(matching: .any)["statistics-common-key"], in: app)
        capture("43c-statistics-end")
    }

    @MainActor
    func testAllDiscoveriesSearchesTitlesAndComposers() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-all-discoveries"].waitForExistence(timeout: 10))
        reveal(app.buttons["library-all-discoveries"], in: app)
        app.buttons["library-all-discoveries"].tap()
        XCTAssertTrue(row(app, "Brandenburg Concerto No. 3").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Johann Sebastian Bach"].exists)
        capture("35-all-discoveries")
        app.buttons["discoveries-search-open"].tap()
        let search = app.textFields["discoveries-search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("opening")
        XCTAssertTrue(app.staticTexts["No discovery found for “opening”."].waitForExistence(timeout: 5))
        app.buttons["Clear search"].tap()
        search.typeText("cello\n")
        XCTAssertTrue(row(app, "Cello Suite No. 1").waitForExistence(timeout: 5))
        XCTAssertFalse(row(app, "Goldberg Variations").exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'String Quartet'")).firstMatch.exists)
        capture("35a-all-discoveries-search")
        row(app, "Cello Suite No. 1").tap()
        XCTAssertTrue(app.buttons["edit-discovery"].waitForExistence(timeout: 5))
        back(app)
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        XCTAssertEqual(search.value as? String, "cello")
        app.buttons["discoveries-search-done"].tap()
        XCTAssertTrue(row(app, "Goldberg Variations").waitForExistence(timeout: 5))
        choose(app, order: "Date added")
        let laMer = app.buttons.matching(NSPredicate(format: "label CONTAINS 'La Mer'")).firstMatch
        XCTAssertTrue(laMer.waitForExistence(timeout: 5))
        XCTAssertLessThan(laMer.frame.minY, row(app, "Cello Concerto").frame.minY)
        capture("35b-all-discoveries-date-added")
    }

    @MainActor
    func testTheJournalKeepsItsMonthAndPosition() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-journal"].waitForExistence(timeout: 10))
        reveal(app.buttons["library-journal"], in: app)
        app.buttons["library-journal"].tap()
        let month = app.buttons["journal-month"]
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        choose(app, month: "December 2026")
        XCTAssertTrue(app.buttons["journal-day-2026-12-21"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["journal-work-9688"].exists)
        capture("36-journal-december")
        let concert = app.buttons["journal-day-2026-12-12"]
        app.swipeUp(velocity: .slow)
        let position = settled(concert)
        concert.tap()
        XCTAssertTrue(app.descendants(matching: .any)["concert-banner"].waitForExistence(timeout: 5))
        XCTAssertEqual(
            app.descendants(matching: .any)["concert-banner"].label, "In concert: Elgar, Ravel")
        XCTAssertTrue(app.staticTexts["Saturday, 12 December 2026"].exists)
        XCTAssertTrue(app.buttons["programme-5112"].exists)
        capture("37-day-programme")
        back(app)
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        XCTAssertEqual(month.label, "Month, December 2026")
        XCTAssertEqual(settled(concert), position, accuracy: 2)
        app.swipeDown()
        month.tap()
        XCTAssertTrue(app.buttons["October 2026"].waitForExistence(timeout: 5))
        capture("38-journal-months")
        app.buttons["October 2026"].tap()
        XCTAssertTrue(app.buttons["journal-day-2026-10-30"].waitForExistence(timeout: 5))
        capture("39-journal-october")
        choose(app, month: "June 2025")
        XCTAssertTrue(app.buttons["journal-day-2025-06-15"].waitForExistence(timeout: 5))
        app.buttons["journal-day-2025-06-15"].tap()
        XCTAssertTrue(app.buttons["programme-16167"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.descendants(matching: .any)["concert-banner"].exists)
    }

    @MainActor
    func testTheWelcomeKeepsTheAnswersOfAFirstLaunch() throws {
        continueAfterFailure = false
        let app = launchWelcome([])

        let name = app.textFields["welcome-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["welcome-continue"].isEnabled)
        capture("60-welcome-name")
        name.tap()
        name.typeText("Clara")
        capture("60a-welcome-name-typed")
        app.buttons["welcome-continue"].tap()
        XCTAssertTrue(app.staticTexts["Your four favorite composers"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["welcome-continue"].isEnabled)
        capture("61-welcome-composers")
        addFavorite(app, search: "albeniz", name: "Isaac Albéniz")
        addFavorite(app, search: "chostakovitch", name: "Dmitri Shostakovich")
        capture("61a-welcome-composers-chosen")
        app.buttons["welcome-continue"].tap()
        XCTAssertTrue(app.buttons["Clara’s Library"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["favorite-1"].label, "Isaac Albéniz")
        XCTAssertEqual(app.buttons["favorite-2"].label, "Dmitri Shostakovich")
        XCTAssertFalse(app.buttons["favorite-3"].exists)
    }

    @MainActor
    func testTheWelcomeCanBeSkippedWithoutTouchingTheCollection() throws {
        continueAfterFailure = false
        let app = launchWelcome(["-phony-sample-collection"])

        let name = app.textFields["welcome-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Clara")
        app.buttons["welcome-skip"].tap()
        XCTAssertTrue(app.buttons["top-1"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["top-1"].label, "Edward Elgar")
        capture("62-welcome-composers-prefilled")
        seek(app.buttons["top-4"], in: app)
        app.buttons["top-4"].tap()
        XCTAssertTrue(app.buttons["top-remove"].waitForExistence(timeout: 5))
        app.buttons["top-remove"].tap()
        XCTAssertTrue(app.buttons["top-add"].waitForExistence(timeout: 5))
        app.buttons["welcome-skip"].tap()
        XCTAssertTrue(app.buttons["favorite-4"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["library-title"].label, "Library")
        XCTAssertTrue(app.descendants(matching: .any)["library-counts"].label.contains("15"))
    }

    @MainActor
    func testTheWelcomeClosesWhenASyncedProfileArrives() throws {
        continueAfterFailure = false
        let app = launchWelcome(["-phony-sample-collection", "-phony-welcome-synced-profile"])

        let name = app.textFields["welcome-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Clara")
        XCTAssertTrue(app.buttons["Elie’s Library"].waitForExistence(timeout: 15))
        XCTAssertFalse(name.exists)
        XCTAssertTrue(app.buttons["favorite-4"].exists)
    }

    @MainActor
    func testAboutHoldsTheNameTheDataAndTheCredits() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-title"].waitForExistence(timeout: 10))
        seek(app.buttons["library-about"], in: app)
        app.buttons["library-about"].tap()
        let name = app.buttons["about-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertTrue(name.label.contains("Elie"))
        capture("70-about")
        name.tap()
        let field = app.textFields["given-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("nor")
        app.buttons["sheet-save"].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(name.label.contains("Elienor"))
        XCTAssertEqual(app.staticTexts["about-icloud"].label, "Waiting for the first confirmation from iCloud.")
        seek(app.buttons["about-export"], in: app)
        app.buttons["about-export"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Share phony-export-'"))
                .firstMatch.waitForExistence(timeout: 5)
        )
        seek(app.buttons["about-credits"], in: app)
        app.buttons["about-credits"].tap()
        XCTAssertTrue(app.staticTexts["Open Opus"].waitForExistence(timeout: 5))
        capture("71-credits")
        for font in ["Lora", "Cormorant Garamond", "Inter", "Caveat", "Bravura"] {
            seek(app.buttons["font-\(font)"], in: app)
        }
        capture("71a-credits-end")
        app.buttons["font-Bravura"].tap()
        let text = app.staticTexts["license-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 5))
        XCTAssertTrue(text.label.contains("Steinberg"))
        capture("72-license")
        back(app)
        back(app)
        back(app)
        XCTAssertTrue(app.buttons["Elienor’s Library"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launchWelcome(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store", "-phony-welcome", "-phony-tab", "library"] + arguments
        app.launch()
        return app
    }

    @MainActor
    func testScrolledLibraryPagesStayClearOfTheirButtons() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-title"].waitForExistence(timeout: 10))
        let pages = [
            "library-masterpieces", "library-to-listen", "library-all-discoveries", "library-journal",
            "library-statistics", "library-about",
        ]
        for page in pages {
            seek(app.buttons[page], in: app)
            app.buttons[page].tap()
            expectClearBar(app, name: page)
            back(app)
            XCTAssertTrue(app.buttons["library-title"].waitForExistence(timeout: 5))
        }
    }

    @MainActor
    func testScrolledWorkComposerAndCataloguePagesStayClearOfTheirButtons() throws {
        continueAfterFailure = false
        let app = launchSample()

        XCTAssertTrue(app.buttons["library-title"].waitForExistence(timeout: 10))
        seek(app.buttons["spine-24527"], in: app)
        app.buttons["spine-24527"].tap()
        XCTAssertTrue(app.buttons["edit-discovery"].waitForExistence(timeout: 5))
        expectClearBar(app, name: "work")
        seek(app.buttons["Edward Elgar"], in: app)
        app.buttons["Edward Elgar"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["composer-progress"].waitForExistence(timeout: 5))
        expectClearBar(app, name: "composer")
        seek(app.buttons["all-works"], in: app)
        app.buttons["all-works"].tap()
        XCTAssertTrue(app.buttons["A–Z"].waitForExistence(timeout: 5))
        app.buttons["A–Z"].tap()
        expectClearBar(app, name: "all-works", at: 0.87)
        app.tabBars.buttons["Catalogue"].tap()
        XCTAssertTrue(app.buttons["filter-form"].waitForExistence(timeout: 5))
        app.buttons["filter-form"].tap()
        XCTAssertTrue(app.buttons["option-Anthem"].waitForExistence(timeout: 5))
        expectClearBar(app, name: "options")
        back(app)
        open(app)
        XCTAssertTrue(app.staticTexts["results-title"].waitForExistence(timeout: 5))
        expectClearBar(app, name: "results")
    }

    @MainActor
    private func expectClearBar(_ app: XCUIApplication, name: String, at start: CGFloat = 0.3) {
        for offset in 1...3 {
            drag(app, from: 0.7, to: 0.5)
            usleep(500_000)
            let bar = app.navigationBars.firstMatch.frame
            let screenshot = XCUIScreen.main.screenshot()
            if offset == 2 {
                capture("50-scrolled-\(name)")
            }
            guard let image = screenshot.image.cgImage else { return XCTFail("No screenshot") }
            let scale = CGFloat(image.width) / app.frame.width
            let strip = CGRect(x: bar.width * start, y: bar.minY + 4, width: bar.width * 0.12, height: bar.height - 8)
                .applying(CGAffineTransform(scaleX: scale, y: scale))
            guard let pixels = image.cropping(to: strip) else { return XCTFail("No bar in \(name)") }
            XCTAssertLessThan(contrast(of: pixels), 12, "\(name) shows through its bar")
        }
    }

    private func contrast(of image: CGImage) -> Int {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard drawn, let darkest = bytes.min(), let lightest = bytes.max() else { return 255 }
        return Int(lightest) - Int(darkest)
    }

    @MainActor
    private func openStatistics(_ app: XCUIApplication) {
        let entry = app.buttons["library-statistics"]
        XCTAssertTrue(app.buttons["library-title"].waitForExistence(timeout: 10))
        seek(entry, in: app)
        entry.tap()
        XCTAssertTrue(app.descendants(matching: .any)["statistics-total"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func launchSample() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-phony-memory-store", "-phony-sample-collection", "-phony-tab", "library"]
        app.launch()
        return app
    }

    @MainActor
    private func back(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    @MainActor
    private func addFavorite(_ app: XCUIApplication, search: String, name: String) {
        let add = app.buttons["top-add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let field = app.textFields["top-composer-search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(search)
        XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5))
        app.buttons[name].tap()
        XCTAssertTrue(field.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 5))
    }

    @MainActor
    private func choose(_ app: XCUIApplication, order: String) {
        app.buttons["list-order"].tap()
        app.buttons[order].tap()
        XCTAssertTrue(app.buttons["Order, \(order)"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func choose(_ app: XCUIApplication, month: String) {
        app.buttons["journal-month"].tap()
        XCTAssertTrue(app.staticTexts["journal-year"].waitForExistence(timeout: 5))
        for _ in 0..<5 where !app.buttons[month].exists {
            app.buttons["Previous year"].tap()
        }
        app.buttons[month].tap()
        XCTAssertTrue(app.buttons["Month, \(month)"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func settled(_ element: XCUIElement) -> CGFloat {
        var last = element.frame.minY
        for _ in 0..<10 {
            usleep(400_000)
            let now = element.frame.minY
            if now == last { break }
            last = now
        }
        return last
    }

    @MainActor
    private func expectLabel(_ element: XCUIElement, _ label: String) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", label), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed, "\(element) label")
    }

    @MainActor
    private func choose(_ app: XCUIApplication, family: String, values: [String]) {
        seek(app.buttons["filter-\(family)"], in: app)
        app.buttons["filter-\(family)"].tap()
        let optionsSearch = app.textFields["options-search"]
        for value in values {
            let option = app.buttons["option-\(value)"]
            if optionsSearch.waitForExistence(timeout: 2) {
                optionsSearch.tap()
                optionsSearch.typeText(value)
            }
            XCTAssertTrue(option.waitForExistence(timeout: 5))
            option.tap()
            XCTAssertTrue((option.value as? String ?? "").hasPrefix("Selected"))
        }
        capture("options-\(family)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["filter-\(family)"].waitForExistence(timeout: 5))
    }

    @MainActor
    private func open(_ app: XCUIApplication) {
        let open = app.buttons["open-catalogue"]
        reveal(open, in: app)
        open.tap()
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
    private func swipeBack(_ app: XCUIApplication) {
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.5))
        edge.press(
            forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
            withVelocity: .slow, thenHoldForDuration: 0.05)
    }

    @MainActor
    private func seek(_ element: XCUIElement, in app: XCUIApplication) {
        let isShown = {
            guard element.exists, element.isHittable else { return false }
            let bar = app.tabBars.firstMatch
            let next = app.buttons["welcome-continue"]
            let pinned = app.buttons["open-catalogue"]
            let bottom =
                pinned.exists
                ? pinned.frame.minY : bar.exists ? bar.frame.minY : next.exists ? next.frame.minY : app.frame.maxY
            return element.frame.midY > app.frame.height * 0.16 && element.frame.midY < bottom
        }
        for _ in 0..<10 where !isShown() {
            drag(app, from: 0.7, to: 0.35)
        }
        for _ in 0..<20 where !isShown() {
            drag(app, from: 0.35, to: 0.7)
        }
        for _ in 0..<15 where !isShown() {
            drag(app, from: 0.5, to: 0.42)
        }
        XCTAssertTrue(isShown(), "\(element) is not reachable by scrolling")
    }

    @MainActor
    private func drag(_ app: XCUIApplication, from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: start)).press(
            forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: end)),
            withVelocity: .fast, thenHoldForDuration: 0.05)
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
