import XCTest

/// Volver a anotar un producto que ya está comprado debe reactivarlo en vez de
/// dejarlo fuera de los pendientes sin aviso.
final class ReAddUITests: XCTestCase {

    @MainActor
    private func makeListWithPurchasedMilk() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing-reset-empty"]
        app.launch()

        let starter = app.buttons["list-starter-Supermercado"]
        XCTAssertTrue(starter.waitForExistence(timeout: 10), "No apareció el atajo «Supermercado»")
        starter.tap()

        let addMilk = app.buttons["Añadir Leche"]
        XCTAssertTrue(addMilk.waitForExistence(timeout: 10), "No apareció el básico «Leche»")
        addMilk.tap()

        let markPurchased = app.buttons["Marcar Leche como comprado"]
        XCTAssertTrue(markPurchased.waitForExistence(timeout: 10), "No apareció la leche en la lista")
        markPurchased.tap()
        XCTAssertTrue(
            app.buttons["Marcar Leche como pendiente"].waitForExistence(timeout: 5),
            "La leche no quedó marcada como comprada"
        )
        return app
    }

    @MainActor
    func testQuickAddReactivatesPurchasedMilk() throws {
        let app = makeListWithPurchasedMilk()

        let field = app.textFields["quick-add-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "No apareció la barra rápida")
        field.tap()
        field.typeText("leche\n")

        XCTAssertTrue(
            app.buttons["Marcar Leche como comprado"].waitForExistence(timeout: 5),
            "Escribir «leche» no devolvió la leche a pendientes"
        )
    }

    @MainActor
    func testCatalogReaddReactivatesPurchasedMilk() throws {
        let app = makeListWithPurchasedMilk()

        app.tabBars.buttons["Catálogo"].tap()
        XCTAssertTrue(app.navigationBars["Catálogo"].waitForExistence(timeout: 10))

        let searchField = app.searchFields.firstMatch
        for _ in 0..<4 where !searchField.exists {
            app.swipeDown()
            sleep(1)
        }
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "No apareció el buscador del catálogo")
        searchField.tap()
        searchField.typeText("Leche")

        let readdButton = app.buttons["Volver a añadir Leche a la compra"]
        XCTAssertTrue(readdButton.waitForExistence(timeout: 10), "No apareció el botón para volver a añadir")
        readdButton.tap()

        let cancelSearch = app.navigationBars.buttons
            .matching(NSPredicate(format: "label IN %@", ["Cancelar", "Cancel", "Cerrar", "Close"]))
            .firstMatch
        if cancelSearch.waitForExistence(timeout: 2) {
            cancelSearch.tap()
        } else {
            for _ in 0..<3 where app.keyboards.firstMatch.exists {
                app.swipeDown()
                sleep(1)
            }
        }
        let purchaseTab = app.tabBars.buttons["Compra"]
        XCTAssertTrue(purchaseTab.waitForExistence(timeout: 5))
        purchaseTab.tap()

        XCTAssertTrue(
            app.buttons["Marcar Leche como comprado"].waitForExistence(timeout: 10),
            "Volver a añadir desde el catálogo no devolvió la leche a pendientes"
        )
    }
}
