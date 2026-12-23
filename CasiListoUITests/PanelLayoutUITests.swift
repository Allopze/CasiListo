import XCTest

/// Comprueba que el panel de progreso deja ver productos en los casos que
/// antes quedaban tapados: buscando con el teclado abierto, con 4 productos en
/// una lista corta y con tamaños de texto de accesibilidad.
///
/// Un producto cuenta como visible solo si el marco de su botón de marcar
/// queda entero entre la barra superior y la barra rápida o el teclado. No se
/// usa `isHittable`: un botón tapado a medias también responde como hittable.
final class PanelLayoutUITests: XCTestCase {

    // MARK: - Utilidades

    @MainActor
    private func launch(arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private struct VisibleArea {
        let top: CGFloat
        let bottom: CGFloat

        var description: String { "\(top)…\(bottom)" }
    }

    @MainActor
    private func visibleArea(in app: XCUIApplication) -> VisibleArea {
        let top = app.navigationBars.firstMatch.frame.maxY
        let keyboard = app.keyboards.firstMatch
        let bottom: CGFloat
        if keyboard.exists {
            // `keyboards.frame` no incluye la barra de sugerencias (44 pt),
            // que también tapa la lista.
            bottom = keyboard.frame.minY - 44
        } else {
            let field = app.textFields["quick-add-field"]
            // El campo es solo el texto: la cápsula de la barra empieza ~20 pt
            // más arriba (margen y relleno).
            bottom = field.exists ? field.frame.minY - 20 : app.windows.firstMatch.frame.maxY
        }
        return VisibleArea(top: top, bottom: bottom)
    }

    private func isFullyVisible(_ frame: CGRect, in area: VisibleArea) -> Bool {
        frame.width > 0 && frame.height > 0
            && frame.minY >= area.top
            && frame.maxY <= area.bottom
    }

    @MainActor
    private func sortedToggles(in app: XCUIApplication) -> [XCUIElement] {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "item-toggle-"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
    }

    @MainActor
    private func sortedCategoryHeaders(in app: XCUIApplication) -> [XCUIElement] {
        app.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "category-section-"))
            .allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
    }

    @MainActor
    private func visibleToggleFrames(in app: XCUIApplication) -> (frames: [CGRect], area: VisibleArea) {
        let area = visibleArea(in: app)
        let frames = sortedToggles(in: app).map(\.frame).filter { isFullyVisible($0, in: area) }
        return (frames, area)
    }

    @MainActor
    private func revealSearchField(in app: XCUIApplication) -> XCUIElement {
        let field = app.searchFields.firstMatch
        for _ in 0..<4 where !field.exists {
            app.swipeDown()
            sleep(1)
        }
        if !field.exists {
            let searchButton = app.buttons.matching(
                NSPredicate(format: "label IN %@", ["Buscar", "Search"])
            ).firstMatch
            if searchButton.exists {
                searchButton.tap()
                sleep(1)
            }
        }
        return field
    }

    @MainActor
    private func dismissKeyboardIfNeeded(in app: XCUIApplication) {
        let keyboard = app.keyboards.firstMatch
        for _ in 0..<3 where keyboard.exists {
            app.swipeDown()
            sleep(1)
        }
    }

    // MARK: - Pruebas

    /// Buscando «queso» con el teclado abierto el panel completo, el filtro y
    /// la barra rápida llenaban el hueco: no se veía ningún resultado.
    @MainActor
    func testSearchShowsResultsAboveTheKeyboard() throws {
        continueAfterFailure = false
        let app = launch(arguments: ["-ui-testing-reset"])

        let card = app.buttons["list-card-Compra actual"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "No apareció la lista sembrada")
        card.tap()

        let searchField = revealSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "No apareció el buscador al deslizar")
        searchField.tap()
        searchField.typeText("queso")

        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "El teclado no se abrió al buscar")
        sleep(1)
        XCTAssertTrue(keyboard.exists, "El teclado se cerró al escribir la búsqueda")

        let quickAddField = app.textFields["quick-add-field"]
        XCTAssertTrue(
            quickAddField.waitForNonExistence(timeout: 3),
            "La barra rápida seguía visible mientras se busca"
        )

        let toggleQuery = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "item-toggle-"))
        XCTAssertTrue(toggleQuery.firstMatch.waitForExistence(timeout: 5), "La búsqueda no mostró productos")

        let visible = visibleToggleFrames(in: app)
        XCTAssertGreaterThanOrEqual(
            visible.frames.count,
            2,
            "Buscando «queso» solo se ven \(visible.frames.count) productos: "
                + "\(visible.frames) entre \(visible.area.description)"
        )

        let cancel = app.navigationBars.buttons.matching(
            NSPredicate(format: "label IN %@", ["Cancelar", "Cancel", "Cerrar", "Close"])
        ).firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 3), "No apareció el botón para cerrar la búsqueda")
        cancel.tap()

        XCTAssertTrue(
            quickAddField.waitForExistence(timeout: 5),
            "La barra rápida no volvió al cerrar la búsqueda"
        )
    }

    /// Con 4 productos en 4 categorías, la tercera tarjeta debe caber entera y
    /// marcar el primero no puede mover las cabeceras de abajo.
    @MainActor
    func testShortListShowsThreeOfFourProducts() throws {
        continueAfterFailure = false
        let app = launch(arguments: [
            "-ui-testing-reset-empty",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryL"
        ])

        let starter = app.buttons["list-starter-Supermercado"]
        XCTAssertTrue(starter.waitForExistence(timeout: 10), "No apareció el atajo «Supermercado»")
        starter.tap()

        let firstStaple = app.buttons["Añadir Leche"]
        XCTAssertTrue(firstStaple.waitForExistence(timeout: 10), "No apareció el básico «Leche»")
        firstStaple.tap()

        for name in ["Pan", "Tomates", "Arroz"] {
            let field = app.textFields["quick-add-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 5), "No apareció la barra rápida para «\(name)»")
            field.tap()
            field.typeText("\(name)\n")
            sleep(1)
        }

        dismissKeyboardIfNeeded(in: app)
        app.navigationBars.buttons.firstMatch.tap()

        let reopenedCard = app.buttons["list-card-Supermercado"]
        XCTAssertTrue(reopenedCard.waitForExistence(timeout: 10), "No se volvió a «Mis listas»")
        reopenedCard.tap()

        let toggleQuery = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "item-toggle-"))
        XCTAssertTrue(toggleQuery.firstMatch.waitForExistence(timeout: 5), "La lista no mostró productos")
        sleep(1)

        let visible = visibleToggleFrames(in: app)
        XCTAssertGreaterThanOrEqual(
            visible.frames.count,
            3,
            "Con 4 productos solo se ven \(visible.frames.count): "
                + "\(visible.frames) entre \(visible.area.description)"
        )

        let headers = sortedCategoryHeaders(in: app)
        XCTAssertGreaterThanOrEqual(headers.count, 2, "No hay dos cabeceras de categoría a la vista")
        let secondHeaderID = headers[1].identifier
        let secondHeaderBefore = headers[1].frame.minY

        let firstVisible = sortedToggles(in: app).first { isFullyVisible($0.frame, in: visible.area) }
        guard let firstToggle = firstVisible else {
            XCTFail("No quedó ningún producto entero a la vista entre \(visible.area.description)")
            return
        }
        firstToggle.tap()
        sleep(1)

        let secondHeaderAfter = app.buttons[secondHeaderID].frame.minY
        XCTAssertEqual(
            secondHeaderBefore,
            secondHeaderAfter,
            accuracy: 1,
            "La segunda cabecera se movió al marcar el primer producto: "
                + "\(secondHeaderBefore) → \(secondHeaderAfter)"
        )
    }

    /// En tamaños de accesibilidad el panel se vuelve franja y el primer
    /// producto completo (marcar y menú) queda entero a la vista.
    @MainActor
    func testFirstProductFitsAtAccessibilitySizes() throws {
        continueAfterFailure = false
        let sizes = [
            "UICTContentSizeCategoryAccessibilityM",
            "UICTContentSizeCategoryAccessibilityXL",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]

        for size in sizes {
            let app = launch(arguments: [
                "-ui-testing-reset",
                "-UIPreferredContentSizeCategoryName",
                size
            ])

            let card = app.buttons["list-card-Compra actual"]
            XCTAssertTrue(card.waitForExistence(timeout: 10), "\(size): no apareció la tarjeta inicial")
            card.tap()

            let headerQuery = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "category-section-")
            )
            XCTAssertTrue(
                headerQuery.firstMatch.waitForExistence(timeout: 10),
                "\(size): no apareció ninguna cabecera de categoría"
            )
            let firstHeader = sortedCategoryHeaders(in: app)[0]
            XCTAssertEqual(
                firstHeader.value as? String,
                "Colapsada",
                "\(size): la primera categoría no nació plegada"
            )
            firstHeader.tap()

            let toggleQuery = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "item-toggle-")
            )
            XCTAssertTrue(
                toggleQuery.firstMatch.waitForExistence(timeout: 5),
                "\(size): no aparecieron productos al expandir la categoría"
            )

            let toggle = sortedToggles(in: app)[0]
            let suffix = toggle.identifier.replacingOccurrences(of: "item-toggle-", with: "")
            let menu = app.buttons["item-menu-\(suffix)"]
            XCTAssertTrue(menu.waitForExistence(timeout: 5), "\(size): no apareció el menú del primer producto")
            sleep(1)

            let area = visibleArea(in: app)
            let toggleFrame = toggle.frame
            let menuFrame = menu.frame
            XCTAssertTrue(
                isFullyVisible(toggleFrame, in: area),
                "\(size): el botón de marcar quedó fuera de \(area.description): \(toggleFrame)"
            )
            XCTAssertTrue(
                isFullyVisible(menuFrame, in: area),
                "\(size): el menú quedó fuera de \(area.description): \(menuFrame)"
            )
            app.terminate()
        }
    }

    /// Regresión de foco con texto de accesibilidad: el campo cambia de fila
    /// horizontal a vertical al escribir la primera letra sin perder identidad.
    @MainActor
    func testQuickAddBarKeepsFocusWhileTypingAtAccessibilitySize() throws {
        continueAfterFailure = false
        let app = launch(arguments: [
            "-ui-testing-reset",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXL"
        ])

        let card = app.buttons["list-card-Compra actual"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "No apareció la lista sembrada")
        card.tap()

        if app.buttons["onboarding-dismiss"].waitForExistence(timeout: 2) {
            app.buttons["onboarding-dismiss"].tap()
        }

        let field = app.textFields["quick-add-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "No apareció la barra rápida")
        field.tap()
        field.typeText("Arroz")

        XCTAssertEqual(field.value as? String, "Arroz")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "El teclado se cerró al escribir")

        field.typeText("\n")
        XCTAssertTrue(app.buttons["Marcar Arroz como comprado"].waitForExistence(timeout: 5))
    }

    /// Con 355 pendientes, marcar el primero no puede desplazar la lista: el
    /// panel mide lo mismo con cualquier cantidad de cifras y con o sin los
    /// botones redondos.
    @MainActor
    func testFirstTickDoesNotMoveALongList() throws {
        continueAfterFailure = false
        let sizes = [
            "UICTContentSizeCategoryL",
            "UICTContentSizeCategoryXXXL"
        ]

        for size in sizes {
            let app = launch(arguments: [
                "-ui-testing-reset",
                "-UIPreferredContentSizeCategoryName",
                size
            ])

            let card = app.buttons["list-card-Compra actual"]
            XCTAssertTrue(card.waitForExistence(timeout: 10), "\(size): no apareció la lista sembrada")
            card.tap()

            let headerQuery = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "category-section-")
            )
            XCTAssertTrue(
                headerQuery.firstMatch.waitForExistence(timeout: 10),
                "\(size): no apareció ninguna cabecera de categoría"
            )
            let firstHeader = sortedCategoryHeaders(in: app)[0]
            let firstHeaderID = firstHeader.identifier
            firstHeader.tap()

            let toggleQuery = app.buttons.matching(
                NSPredicate(format: "identifier BEGINSWITH %@", "item-toggle-")
            )
            XCTAssertTrue(
                toggleQuery.firstMatch.waitForExistence(timeout: 5),
                "\(size): no aparecieron productos al expandir la categoría"
            )

            let firstToggle = sortedToggles(in: app)[0]
            sleep(1)
            let headerBefore = app.buttons[firstHeaderID].frame.minY
            firstToggle.tap()
            sleep(1)
            let headerAfter = app.buttons[firstHeaderID].frame.minY
            XCTAssertEqual(
                headerBefore,
                headerAfter,
                accuracy: 1,
                "\(size): la primera cabecera se movió al marcar el primer producto: "
                    + "\(headerBefore) → \(headerAfter)"
            )
            app.terminate()
        }
    }

    /// En tamaños de accesibilidad el centro del círculo de marcar debe
    /// responder, y en una categoría de nombre largo el botón y el menú
    /// quedan enteros a la vista.
    @MainActor
    func testProductCanBeMarkedAtAccessibilitySizes() throws {
        continueAfterFailure = false
        let sizes = [
            "UICTContentSizeCategoryAccessibilityM",
            "UICTContentSizeCategoryAccessibilityXL",
            "UICTContentSizeCategoryAccessibilityXXXL"
        ]

        for size in sizes {
            let app = launch(arguments: [
                "-ui-testing-reset-empty",
                "-UIPreferredContentSizeCategoryName",
                size
            ])

            let starter = app.buttons["list-starter-Supermercado"]
            XCTAssertTrue(starter.waitForExistence(timeout: 10), "\(size): no apareció el atajo «Supermercado»")
            starter.tap()

            let addMilk = app.buttons["Añadir Leche"]
            XCTAssertTrue(addMilk.waitForExistence(timeout: 10), "\(size): no apareció el básico «Leche»")
            for _ in 0..<4 where !addMilk.isHittable {
                app.swipeUp(velocity: .slow)
                sleep(1)
            }
            addMilk.tap()
            sleep(1)

            let toggle = app.buttons["Marcar Leche como comprado"]
            let menu = app.buttons["Más acciones para Leche"]
            XCTAssertTrue(toggle.waitForExistence(timeout: 10), "\(size): no apareció el botón para marcar Leche")
            XCTAssertTrue(menu.waitForExistence(timeout: 5), "\(size): no apareció el menú de Leche")
            sleep(1)

            let area = visibleArea(in: app)
            XCTAssertTrue(
                isFullyVisible(toggle.frame, in: area),
                "\(size): el botón de marcar quedó fuera de \(area.description): \(toggle.frame)"
            )
            XCTAssertTrue(
                isFullyVisible(menu.frame, in: area),
                "\(size): el menú quedó fuera de \(area.description): \(menu.frame)"
            )

            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(
                app.buttons["Marcar Leche como pendiente"].waitForExistence(timeout: 5),
                "\(size): tocar el centro del círculo no marcó Leche"
            )
            XCTAssertTrue(
                app.buttons["Archivar 1 producto comprado"].waitForExistence(timeout: 5),
                "\(size): no apareció «Archivar 1 producto comprado»"
            )
            app.terminate()
        }
    }

    /// Buscar «zapallito» con el teclado abierto: la barra rápida se esconde y
    /// el botón para añadirlo desde la búsqueda debe quedar entero encima del
    /// teclado.
    @MainActor
    func testEmptySearchOffersAddAboveTheKeyboard() throws {
        continueAfterFailure = false
        let app = launch(arguments: ["-ui-testing-reset"])

        let card = app.buttons["list-card-Compra actual"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "No apareció la lista sembrada")
        card.tap()

        let searchField = revealSearchField(in: app)
        XCTAssertTrue(searchField.waitForExistence(timeout: 5), "No apareció el buscador al deslizar")
        searchField.tap()
        searchField.typeText("zapallito")

        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5), "El teclado no se abrió al buscar")
        sleep(1)
        XCTAssertTrue(keyboard.exists, "El teclado se cerró al escribir la búsqueda")

        let addButton = app.buttons["Añadir zapallito a la compra"]
        XCTAssertTrue(addButton.waitForExistence(timeout: 5), "No apareció el botón para añadir «zapallito»")

        let area = visibleArea(in: app)
        XCTAssertTrue(
            isFullyVisible(addButton.frame, in: area),
            "El botón para añadir «zapallito» quedó fuera de \(area.description): \(addButton.frame)"
        )
    }
}
