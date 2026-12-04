import XCTest

final class IBooksUITests: XCTestCase {
    @MainActor
    func testSaveFromDetailAndPersistAfterRelaunch() {
        let app = fixture()
        let book = app.descendants(matching: .any)["discover-torto-arado"].firstMatch
        XCTAssertTrue(book.waitForExistence(timeout: 8))
        book.tap()
        let save = app.buttons["save-book"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 5), .completed)
        XCTAssertEqual(save.label, "Salvo em Quero Ler")

        app.terminate()
        app.launch()
        app.tabBars.buttons["Quero Ler"].tap()
        let savedBook = app.descendants(matching: .any)["saved-torto-arado"].firstMatch
        XCTAssertTrue(savedBook.waitForExistence(timeout: 8))
        savedBook.swipeLeft()
        if app.buttons["Remover"].exists { app.buttons["Remover"].tap() }
        XCTAssertTrue(app.staticTexts["Sua lista está vazia"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDiscoverySwipeAndSearch() {
        let app = fixture()
        let first = app.descendants(matching: .any)["discover-torto-arado"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        first.swipeLeft()
        if app.buttons["Descartar"].exists { app.buttons["Descartar"].tap() }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: first)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed)

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Clarice\n")
        XCTAssertTrue(app.staticTexts["Resultados"].waitForExistence(timeout: 5))
        let result = app.descendants(matching: .any)["discover-hora-estrela"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        XCTAssertFalse(first.exists)
    }

    @MainActor
    func testDetailAccessibilitySnapshot() {
        let app = fixture()
        let first = app.descendants(matching: .any)["discover-torto-arado"].firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        first.tap()
        let title = app.staticTexts["detail-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        let fields = [
            title.label,
            app.staticTexts["Itamar Vieira Junior"].label,
            app.buttons["save-book"].label,
            app.staticTexts["Sinopse"].label,
            app.staticTexts["Duas irmãs crescem no sertão baiano."].label
        ]
        XCTAssertEqual(fields.joined(separator: "\n"), """
        Torto Arado
        Itamar Vieira Junior
        Quero Ler
        Sinopse
        Duas irmãs crescem no sertão baiano.
        """)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Detalhes — Torto Arado"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func fixture() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-fixture", UUID().uuidString, "-AppleLanguages", "(pt-BR)"]
        app.launch()
        return app
    }
}

