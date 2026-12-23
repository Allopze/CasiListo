import XCTest
@testable import CasiListo

final class PastedListParserTests: XCTestCase {
    private let categoryNames = ["Lácteos y huevos", "Panadería y dulces", "Vinos", "Feria"]
    private let storeNames = ["Jumbo", "Líder"]

    private func rows(_ text: String, categories: [String]? = nil) -> [PastedListParser.PastedListRow] {
        PastedListParser.rows(
            from: text,
            categoryNames: categories ?? categoryNames,
            storeNames: storeNames
        )
    }

    func testStripBulletHandlesBulletsAndNumberingWithoutEatingDecimals() {
        let cases: [(String, String)] = [
            ("- Leche", "Leche"),
            ("* Pan", "Pan"),
            ("• Huevos", "Huevos"),
            ("– Aceite", "Aceite"),
            ("— Sal", "Sal"),
            ("1. Leche", "Leche"),
            ("1.Leche", "Leche"),
            ("10. Pan", "Pan"),
            ("2) Queso", "Queso"),
            ("1.- Leche", "Leche"),
            ("1- Leche", "Leche"),
            ("1. 5 kg arroz", "5 kg arroz"),
            ("1.5 kg arroz", "1.5 kg arroz"),
            ("1.500 g harina", "1.500 g harina"),
            ("1-2 kg", "1-2 kg"),
            ("Tomates", "Tomates")
        ]

        for (raw, expected) in cases {
            XCTAssertEqual(
                PastedListParser.stripBullet(raw),
                expected,
                "Entrada: «\(raw)»"
            )
        }
    }

    func testRowsReadCheckboxesWithAndWithoutVariationSelector() {
        let text = """
        ⬜ Leche (2)
        ⬜️ Queso
        ✅ Pan
        ☑️ Café
        - [ ] Mantequilla
        - [x] Pan integral
        ✔ Huevos
        [X] Sal
        """

        let result = rows(text)
        XCTAssertEqual(result.count, 8)

        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertEqual(result[0].quantity, "2")
        XCTAssertFalse(result[0].isPurchased)

        XCTAssertEqual(result[1].name, "Queso")
        XCTAssertFalse(result[1].isPurchased)

        XCTAssertEqual(result[2].name, "Pan")
        XCTAssertTrue(result[2].isPurchased)

        XCTAssertEqual(result[3].name, "Café")
        XCTAssertTrue(result[3].isPurchased)

        XCTAssertEqual(result[4].name, "Mantequilla")
        XCTAssertFalse(result[4].isPurchased)

        XCTAssertEqual(result[5].name, "Pan integral")
        XCTAssertTrue(result[5].isPurchased)

        XCTAssertEqual(result[6].name, "Huevos")
        XCTAssertTrue(result[6].isPurchased)

        XCTAssertEqual(result[7].name, "Sal")
        XCTAssertTrue(result[7].isPurchased)
    }

    func testRowsParseQuantitiesAfterStrippingNumbering() {
        let text = """
        1.5 kg arroz
        1.500 g harina
        1.- Leche
        1- Leche
        10. Pan
        """

        let result = rows(text)
        XCTAssertEqual(result.count, 5)

        XCTAssertEqual(result[0].name, "arroz")
        XCTAssertEqual(result[0].quantity, "1.5 kg")

        XCTAssertEqual(result[1].name, "harina")
        XCTAssertEqual(result[1].quantity, "1.500 g")

        XCTAssertEqual(result[2].name, "Leche")
        XCTAssertEqual(result[2].quantity, "")

        XCTAssertEqual(result[3].name, "Leche")
        XCTAssertEqual(result[3].quantity, "")

        XCTAssertEqual(result[4].name, "Pan")
        XCTAssertEqual(result[4].quantity, "")
    }

    func testRowsSeparateNotesFromNameQuantity() {
        let result = rows("⬜ Leche (2) [Nota: sin lactosa]")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertEqual(result[0].quantity, "2")
        XCTAssertEqual(result[0].note, "sin lactosa")
    }

    func testRowsKeepBracketsInsideTheNote() {
        let result = rows("⬜ Queso [Nota: traer [la grande]]")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].name, "Queso")
        XCTAssertEqual(result[0].note, "traer [la grande]")
    }

    func testRowsReadStoreFromLineAndIgnoreUnknownStore() {
        let result = rows("""
        ⬜ Leche [Líder]
        ⬜ Pan [Coto]
        """)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertEqual(result[0].storeRawValue, "Líder")
        XCTAssertEqual(result[1].name, "Pan [Coto]")
        XCTAssertNil(result[1].storeRawValue)
    }

    func testHeaderWithAsterisksAndCategorySetsCategory() {
        let result = rows("""
        *LÁCTEOS Y HUEVOS*
        ⬜ Leche
        *Leche*
        """)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertEqual(result[0].categoryName, "Lácteos y huevos")
        XCTAssertEqual(result[1].name, "Leche")
        XCTAssertEqual(result[1].categoryName, "Lácteos y huevos")
    }

    func testAsteriskHeaderWithoutCategoryClearsCategory() {
        let result = rows("""
        *COSAS RARAS*
        ⬜ Leche
        """)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertNil(result[0].categoryName)
    }

    func testColonHeaderIsOmittedAndMayClearCategory() {
        let result = rows("""
        *Vinos*
        ⬜ Vino
        Verduras:
        ⬜ Lechuga
        """)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].name, "Vino")
        XCTAssertEqual(result[0].categoryName, "Vinos")
        XCTAssertEqual(result[1].name, "Lechuga")
        XCTAssertNil(result[1].categoryName)
    }

    func testCategoryNameLineIsProductWithoutCheckboxesAndHeaderWithThem() {
        let asProduct = rows("Vinos")
        XCTAssertEqual(asProduct.count, 1)
        XCTAssertEqual(asProduct[0].name, "Vinos")
        XCTAssertNil(asProduct[0].categoryName)

        let asHeader = rows("""
        Vinos
        ⬜ Vino
        """)
        XCTAssertEqual(asHeader.count, 1)
        XCTAssertEqual(asHeader[0].name, "Vino")
        XCTAssertEqual(asHeader[0].categoryName, "Vinos")
    }

    func testBlankLineEndsTheCurrentCategory() {
        let result = rows("""
        *Vinos*
        ⬜ Vino

        ⬜ Agua
        """)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].categoryName, "Vinos")
        XCTAssertNil(result[1].categoryName)
    }

    func testTitleSetsStoreAndOwnLiteralFormat() {
        let result = rows("""
        📝 *Lista: Asado (18) (Jumbo)*
        ⬜ Queso laminado 250 Gr.
        ⬜ Palitos de mar (cangrejo) (2)
        ⬜ Leche (2)
        """)
        XCTAssertEqual(result.count, 3)

        XCTAssertEqual(result[0].name, "Queso laminado 250 Gr.")
        XCTAssertEqual(result[0].quantity, "")
        XCTAssertEqual(result[0].storeRawValue, "Jumbo")

        XCTAssertEqual(result[1].name, "Palitos de mar (cangrejo)")
        XCTAssertEqual(result[1].quantity, "2")

        XCTAssertEqual(result[2].name, "Leche")
        XCTAssertEqual(result[2].quantity, "2")
        XCTAssertEqual(result[2].storeRawValue, "Jumbo")
    }

    func testTitleWithTodosLeavesStoreEmpty() {
        let result = rows("""
        📝 *Lista: Asado (Todos)*
        ⬜ Leche (1 litro)
        """)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].name, "Leche")
        XCTAssertEqual(result[0].quantity, "1 litro")
        XCTAssertNil(result[0].storeRawValue)
    }

    func testTwoPastedListsKeepEachTitleStoreAndCategory() {
        let result = rows("""
        📝 *Lista: Uno (Líder)*
        *VINOS*
        ⬜ Vino (2)
        📝 *Lista: Dos (Todos)*
        ⬜ Leche (1 litro)
        ⬜ Pan [Jumbo]
        """)
        XCTAssertEqual(result.count, 3)

        XCTAssertEqual(result[0].name, "Vino")
        XCTAssertEqual(result[0].quantity, "2")
        XCTAssertEqual(result[0].storeRawValue, "Líder")
        XCTAssertEqual(result[0].categoryName, "Vinos")

        XCTAssertEqual(result[1].name, "Leche")
        XCTAssertEqual(result[1].quantity, "1 litro")
        XCTAssertNil(result[1].storeRawValue)
        XCTAssertNil(result[1].categoryName)

        XCTAssertEqual(result[2].name, "Pan")
        XCTAssertEqual(result[2].storeRawValue, "Jumbo")
    }

    func testRowsCleanControlAndFormatCharacters() {
        let result = rows("\u{200E}⬜ Leche\u{200E}")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].name, "Leche")
    }

    func testRowsWithoutNameAreOmitted() {
        let result = rows("""
        ⬜
        - [ ]
        ✅
        """)
        XCTAssertTrue(result.isEmpty)
    }
}
