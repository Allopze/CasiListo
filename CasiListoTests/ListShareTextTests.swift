import XCTest
@testable import CasiListo

final class ListShareTextTests: XCTestCase {
    private let categoryNames = ["Lácteos y huevos", "Panadería y dulces", "Feria", "Vinos"]
    private let storeNames = ["Jumbo", "Líder"]

    func testRoundTripSingleStorePreservesEveryRow() {
        let lines: [ListShareText.Line] = [
            .init(name: "Crema de leche (nata)", quantity: "", note: "", isPurchased: false, storeRawValue: "Líder"),
            .init(name: "Palitos de mar (cangrejo)", quantity: "2", note: "", isPurchased: false, storeRawValue: "Líder"),
            .init(
                name: "Queso laminado 250 Gr.",
                quantity: "",
                note: "traer [la grande]",
                isPurchased: false,
                storeRawValue: "Líder"
            ),
            .init(name: "Huevos", quantity: "1 docena", note: "", isPurchased: true, storeRawValue: "Líder"),
            .init(name: "Perejil", quantity: "un poco", note: "", isPurchased: false, storeRawValue: "Líder"),
            // La nota de dos líneas vuelve en una sola: el formato no admite
            // saltos dentro de la línea.
            .init(name: "Leche", quantity: "2", note: "línea uno\nlínea dos", isPurchased: false, storeRawValue: "Líder")
        ]
        let sections: [ListShareText.Section] = [
            .init(title: "Lácteos y huevos", lines: lines),
            .init(title: "Feria", lines: [
                .init(name: "Palta", quantity: "2", note: "madura", isPurchased: false, storeRawValue: "Líder")
            ])
        ]

        let text = ListShareText.make(listTitle: "Compra", storeFilter: nil, sections: sections)
        XCTAssertTrue(text.hasPrefix("📝 *Lista: Compra (Líder)*"))

        let rows = PastedListParser.rows(from: text, categoryNames: categoryNames, storeNames: storeNames)
        XCTAssertEqual(rows.count, 7)

        let expected: [(name: String, quantity: String, note: String, purchased: Bool, category: String)] = [
            ("Crema de leche (nata)", "", "", false, "Lácteos y huevos"),
            ("Palitos de mar (cangrejo)", "2", "", false, "Lácteos y huevos"),
            ("Queso laminado 250 Gr.", "", "traer [la grande]", false, "Lácteos y huevos"),
            ("Huevos", "1 docena", "", true, "Lácteos y huevos"),
            ("Perejil", "un poco", "", false, "Lácteos y huevos"),
            ("Leche", "2", "línea uno línea dos", false, "Lácteos y huevos"),
            ("Palta", "2", "madura", false, "Feria")
        ]

        for (row, reference) in zip(rows, expected) {
            XCTAssertEqual(row.name, reference.name)
            XCTAssertEqual(row.quantity, reference.quantity)
            XCTAssertEqual(row.note, reference.note)
            XCTAssertEqual(row.isPurchased, reference.purchased)
            XCTAssertEqual(row.storeRawValue, "Líder")
            XCTAssertEqual(row.categoryName, reference.category)
        }
    }

    func testRoundTripMixedStoresKeepsStoreOnEveryLine() {
        let sections: [ListShareText.Section] = [
            .init(title: "Vinos", lines: [
                .init(
                    name: "Leche",
                    quantity: "2",
                    note: "sin lactosa",
                    isPurchased: false,
                    storeRawValue: "Líder"
                ),
                .init(name: "Pan", quantity: "", note: "", isPurchased: true, storeRawValue: "Jumbo")
            ])
        ]

        let text = ListShareText.make(listTitle: "Mezcla", storeFilter: nil, sections: sections)
        XCTAssertTrue(text.contains("*Lista: Mezcla (Todos)*"))
        XCTAssertTrue(text.contains("⬜ Leche (2) [Líder] [Nota: sin lactosa]"))
        XCTAssertTrue(text.contains("✅ Pan [Jumbo]"))

        let rows = PastedListParser.rows(from: text, categoryNames: categoryNames, storeNames: storeNames)
        XCTAssertEqual(rows.count, 2)

        XCTAssertEqual(rows[0].name, "Leche")
        XCTAssertEqual(rows[0].quantity, "2")
        XCTAssertEqual(rows[0].note, "sin lactosa")
        XCTAssertEqual(rows[0].storeRawValue, "Líder")
        XCTAssertEqual(rows[0].categoryName, "Vinos")
        XCTAssertFalse(rows[0].isPurchased)

        XCTAssertEqual(rows[1].name, "Pan")
        XCTAssertEqual(rows[1].storeRawValue, "Jumbo")
        XCTAssertEqual(rows[1].categoryName, "Vinos")
        XCTAssertTrue(rows[1].isPurchased)
    }

    func testShortListProducesTheExactSharedFormat() {
        let sections: [ListShareText.Section] = [
            .init(title: "Lácteos y huevos", lines: [
                .init(name: "Leche", quantity: "2", note: "", isPurchased: false, storeRawValue: "Jumbo"),
                .init(name: "Pan", quantity: "", note: "", isPurchased: true, storeRawValue: "Jumbo")
            ])
        ]

        let expected = "📝 *Lista: Compra (Jumbo)*\n\n"
            + "*LÁCTEOS Y HUEVOS*\n"
            + "⬜ Leche (2)\n"
            + "✅ Pan\n"
            + "\n"
        XCTAssertEqual(ListShareText.make(listTitle: "Compra", storeFilter: nil, sections: sections), expected)
    }

    func testEmptyListMessage() {
        XCTAssertEqual(
            ListShareText.make(listTitle: "Asado", storeFilter: nil, sections: []),
            "Mi lista \"Asado\" en CasiListo (Todos) está vacía."
        )
        XCTAssertEqual(
            ListShareText.make(listTitle: "Asado", storeFilter: "Líder", sections: []),
            "Mi lista \"Asado\" en CasiListo (Líder) está vacía."
        )
    }
}
