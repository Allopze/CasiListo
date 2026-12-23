import XCTest

final class TextImportUITests: XCTestCase {
    /// Importar texto entiende las cantidades y deja las filas ya compradas
    /// sin marcar: «⬜ Queso (2)» y «1.5 kg arroz» entran seleccionados y
    /// «✅ Pan marraqueta (1 kg)» no.
    @MainActor
    func testImportTextUnderstandsQuantitiesAndPurchasedRows() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing-reset-empty"]
        app.launch()

        let starter = app.buttons["list-starter-Supermercado"]
        XCTAssertTrue(starter.waitForExistence(timeout: 10))
        starter.tap()

        let firstStaple = app.buttons["Añadir Leche"]
        XCTAssertTrue(firstStaple.waitForExistence(timeout: 10))
        firstStaple.tap()

        let optionsMenu = app.buttons["toolbar-options-menu"]
        XCTAssertTrue(optionsMenu.waitForExistence(timeout: 10))
        optionsMenu.tap()

        let importButton = app.buttons["Importar desde texto"]
        XCTAssertTrue(importButton.waitForExistence(timeout: 5))
        importButton.tap()

        let textView = app.textViews.firstMatch
        XCTAssertTrue(textView.waitForExistence(timeout: 10))
        textView.tap()
        textView.typeText("⬜ Queso (2)\n✅ Pan marraqueta (1 kg)\n1.5 kg arroz")

        let processButton = app.buttons["Procesar"]
        XCTAssertTrue(processButton.waitForExistence(timeout: 5))
        processButton.tap()

        let quesoSwitch = app.switches["Queso"]
        XCTAssertTrue(quesoSwitch.waitForExistence(timeout: 10))
        XCTAssertEqual(quesoSwitch.value as? String, "1")

        let purchasedSwitch = app.switches["Pan marraqueta"]
        XCTAssertTrue(purchasedSwitch.waitForExistence(timeout: 5))
        XCTAssertEqual(purchasedSwitch.value as? String, "0")

        let arrozSwitch = app.switches["arroz"]
        XCTAssertTrue(arrozSwitch.exists)
        XCTAssertEqual(arrozSwitch.value as? String, "1")

        XCTAssertTrue(app.staticTexts["1.5 kg"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Agregar (2)"].waitForExistence(timeout: 5))
    }
}
