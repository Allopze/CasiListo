import XCTest

/// Con el filtro de supermercado activo, «Archivar comprados» debe archivar solo
/// la tienda filtrada: lo comprado en la otra se queda en la lista y la hoja lo
/// avisa antes de confirmar.
final class StoreScopedArchiveUITests: XCTestCase {

    @MainActor
    func testArchivingWithStoreFilterKeepsOtherStoreItemsInList() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing-reset-empty"]
        app.launch()

        let starter = app.buttons["list-starter-Supermercado"]
        XCTAssertTrue(starter.waitForExistence(timeout: 10), "No apareció el atajo «Supermercado»")
        starter.tap()

        // Leche nace en Jumbo (básico del estado vacío).
        let addMilk = app.buttons["Añadir Leche"]
        XCTAssertTrue(addMilk.waitForExistence(timeout: 10), "No apareció el básico «Leche»")
        addMilk.tap()

        // Con el filtro en Líder, la barra rápida crea el Pan en Líder.
        let liderFilter = app.buttons["Líder"]
        XCTAssertTrue(liderFilter.waitForExistence(timeout: 5), "No apareció el filtro «Líder»")
        liderFilter.tap()

        let quickAddField = app.textFields["quick-add-field"]
        XCTAssertTrue(quickAddField.waitForExistence(timeout: 5), "No apareció la barra rápida")
        quickAddField.tap()
        quickAddField.typeText("Pan\n")
        sleep(1)

        if app.keyboards.firstMatch.exists {
            app.swipeDown()
            sleep(1)
        }

        // De vuelta a «Todos» se ven las dos tiendas: se marcan ambos.
        let allFilter = app.buttons["Todos"]
        XCTAssertTrue(allFilter.waitForExistence(timeout: 5), "No apareció el filtro «Todos»")
        allFilter.tap()

        let milkToggle = app.buttons["Marcar Leche como comprado"]
        XCTAssertTrue(milkToggle.waitForExistence(timeout: 5), "Leche no quedó en la lista")
        milkToggle.tap()
        let breadToggle = app.buttons["Marcar Pan como comprado"]
        XCTAssertTrue(breadToggle.waitForExistence(timeout: 5), "Pan no quedó en la lista")
        breadToggle.tap()
        sleep(1)

        // Se filtra Jumbo y se abre la hoja de archivar.
        let jumboFilter = app.buttons["Jumbo"]
        XCTAssertTrue(jumboFilter.waitForExistence(timeout: 5), "No apareció el filtro «Jumbo»")
        jumboFilter.tap()

        let optionsMenu = app.buttons["toolbar-options-menu"]
        XCTAssertTrue(optionsMenu.waitForExistence(timeout: 5), "No apareció el menú de opciones")
        optionsMenu.tap()
        let archiveOption = app.buttons["Archivar comprados"]
        XCTAssertTrue(archiveOption.waitForExistence(timeout: 5), "No apareció «Archivar comprados»")
        archiveOption.tap()

        // La hoja nombra Jumbo y avisa que lo de otros supermercados se queda.
        let jumboLine = app.staticTexts["1 producto comprado en Jumbo pasa al historial de «Supermercado»."]
        XCTAssertTrue(jumboLine.waitForExistence(timeout: 5), "La hoja no nombró el supermercado filtrado")
        let otherStoresLine = app.staticTexts["Lo comprado en otros supermercados (1) sigue en la lista."]
        XCTAssertTrue(otherStoresLine.waitForExistence(timeout: 5), "La hoja no avisó que lo de otros supermercados se queda")

        let archiveButton = app.buttons["Archivar 1 comprado"]
        XCTAssertTrue(archiveButton.waitForExistence(timeout: 5), "No apareció el botón de archivar")
        archiveButton.tap()

        // En «Todos», Pan sigue en la lista y Leche ya no.
        let allFilterAgain = app.buttons["Todos"]
        XCTAssertTrue(allFilterAgain.waitForExistence(timeout: 5), "No volvió el filtro «Todos»")
        allFilterAgain.tap()

        XCTAssertTrue(
            app.buttons["Marcar Pan como pendiente"].waitForExistence(timeout: 5),
            "Pan se archivó aunque era de Líder y el filtro era Jumbo"
        )
        XCTAssertFalse(
            app.buttons["Marcar Leche como pendiente"].exists,
            "Leche se quedó en la lista activa pese a archivarse"
        )
        let breadRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pan, en Líder")).firstMatch
        XCTAssertTrue(breadRow.exists, "La fila de Pan no conservó su supermercado")
        let milkRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Leche, en Jumbo")).firstMatch
        XCTAssertFalse(milkRow.exists, "La fila de Leche debió salir de la lista activa")
    }
}
