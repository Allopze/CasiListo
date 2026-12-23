import XCTest
@testable import CasiListo

final class QuickAddParserTests: XCTestCase {

    /// Tabla de aceptación completa: cada fila es una entrada real de la barra
    /// rápida y lo que debe quedar en nombre y cantidad.
    func testQuickAddParserMatchesTheAcceptanceTable() {
        let cases: [(input: String, name: String, quantity: String)] = [
            ("2 leche", "leche", "2"),
            ("pan x3", "pan", "3"),
            ("tomates 1 kg", "tomates", "1 kg"),
            ("pan", "pan", ""),
            ("2,5 aceite", "aceite", "2.5"),
            ("aceite 500ml", "aceite", "500ml"),
            ("yogur X4", "yogur", "4"),
            ("1 kg harina", "harina", "1 kg"),
            ("leche sin lactosa", "leche sin lactosa", ""),
            ("3 unidades coca cola", "coca cola", "3 unidades"),
            ("2 u coca cola", "coca cola", "2 u"),
            ("2kg arroz", "arroz", "2kg"),
            ("2 kg de papas", "papas", "2 kg"),
            ("2kg de papas", "papas", "2kg"),
            ("arroz 2kg", "arroz", "2kg"),
            ("1 kilo papas", "papas", "1 kilo"),
            ("2 kilos de papas", "papas", "2 kilos"),
            ("papas 2 kilos", "papas", "2 kilos"),
            ("1 litro de leche", "leche", "1 litro"),
            ("leche 2 litros", "leche", "2 litros"),
            ("12 huevos", "huevos", "12"),
            ("docena de huevos", "huevos", "1 docena"),
            ("1 docena huevos", "huevos", "1 docena"),
            ("media docena de huevos", "huevos", "1/2 docena"),
            ("dos docenas de huevos", "huevos", "2 docenas"),
            ("huevos 1 docena", "huevos", "1 docena"),
            ("huevos media docena", "huevos", "1/2 docena"),
            ("1/2 kilo pan", "pan", "1/2 kilo"),
            ("1/2 kg de pan", "pan", "1/2 kg"),
            ("½ kg queso", "queso", "½ kg"),
            ("medio kilo de pan", "pan", "1/2 kilo"),
            ("pan medio kilo", "pan", "1/2 kilo"),
            ("un kilo de pan", "pan", "1 kilo"),
            ("kilo de pan", "pan", "1 kilo"),
            ("kilo y medio de carne", "carne", "1.5 kilo"),
            ("2 kilos y medio de papas", "papas", "2.5 kilos"),
            ("papas 2 kilos y medio", "papas", "2.5 kilos"),
            ("1 1/2 kg de carne", "carne", "1 1/2 kg"),
            ("carne 1 1/2 kg", "carne", "1 1/2 kg"),
            ("1/4 de jamón", "jamón", "1/4"),
            ("1,5 kg papas", "papas", "1.5 kg"),
            ("1.5 kg arroz", "arroz", "1.5 kg"),
            ("1.500 g harina", "harina", "1.500 g"),
            ("arroz 1,5kg", "arroz", "1.5kg"),
            ("1/2kg pan", "pan", "1/2kg"),
            ("500g queso", "queso", "500g"),
            ("500 gr de jamón", "jamón", "500 gr"),
            ("250 grs. de manteca", "manteca", "250 grs."),
            ("2 de leche", "leche", "2"),
            ("3x yogur", "yogur", "3"),
            ("3 x yogur", "yogur", "3"),
            ("yogur 3x", "yogur", "3"),
            ("papas x 2 kg", "papas", "2 kg"),
            ("Papas: 2 kg", "Papas", "2 kg"),
            ("Papas - 2 kg", "Papas", "2 kg"),
            ("Leche: 2", "Leche", "2"),
            ("Leche - 2", "Leche", "2"),
            ("Leche (2)", "Leche", "2"),
            ("Tomates (1 kg)", "Tomates", "1 kg"),
            ("Huevos (docena)", "Huevos", "docena"),
            ("Perejil (un poco)", "Perejil", "un poco"),
            ("Crema de leche (nata)", "Crema de leche (nata)", ""),
            ("Chocolate (70% cacao)", "Chocolate (70% cacao)", ""),
            ("2 paquetes de fideos", "paquetes de fideos", "2"),
            ("3 latas de atún", "latas de atún", "3"),
            ("3 cocas 2L", "cocas 2L", "3"),
            ("Coca Cola 3L", "Coca Cola", "3L"),
            ("7up", "7up", ""),
            ("2 7up", "7up", "2"),
            ("2 kg", "2 kg", ""),
            ("un kilo", "un kilo", ""),
            ("leche 2", "leche 2", ""),
            ("Botellines 187,5", "Botellines 187,5", ""),
            ("Maquinilla de afeitar BIC 4", "Maquinilla de afeitar BIC 4", ""),
            ("Papel higiénico 25 m.", "Papel higiénico 25 m.", ""),
            ("Tres leches", "Tres leches", ""),
            ("media sandía", "media sandía", ""),
            ("Aceite 3 en 1", "Aceite 3 en 1", ""),
            ("DOS KILOS DE PAPAS", "PAPAS", "2 KILOS"),
            ("2 KG ARROZ", "ARROZ", "2 KG"),
            ("leche 1 litro x2", "leche 1 litro", "2"),
            ("2 bolsas de basura", "bolsas de basura", "2"),
            ("leche entera 1 litro", "leche entera", "1 litro"),
            ("Pan de molde", "Pan de molde", ""),
            ("Palta (2 (grandes))", "Palta", "2 (grandes)"),
            ("1/2 sandía", "sandía", "1/2"),
            ("24/12 cena", "24/12 cena", "")
        ]

        for entry in cases {
            let draft = QuickAddParser.parse(entry.input)
            XCTAssertEqual(
                draft.name,
                entry.name,
                "Entrada «\(entry.input)»: nombre «\(draft.name)» en vez de «\(entry.name)»"
            )
            XCTAssertEqual(
                draft.quantity,
                entry.quantity,
                "Entrada «\(entry.input)»: cantidad «\(draft.quantity)» en vez de «\(entry.quantity)»"
            )
        }
    }

    func testHugeNumberWithHalfDoesNotOverflow() {
        let draft = QuickAddParser.parse("9000000000000000000 kilos y medio de papas")
        XCTAssertEqual(draft, QuickAddParser.Draft(name: "papas", quantity: "9000000000000000000.5 kilos"))
    }

    func testLooksLikeQuantityRecognizesQuantityExpressions() {
        let quantities = [
            "2", "2kg", "1,5kg", "1/2", "½", "1.5", "un poco",
            "docena", "docenas", "kilo", "kilos", "litro", "litros",
            "par", "varios", "varias"
        ]
        for text in quantities {
            XCTAssertTrue(
                QuickAddParser.looksLikeQuantity(text),
                "«\(text)» debería leerse como cantidad"
            )
        }
    }

    func testLooksLikeQuantityRejectsNamesAndBrands() {
        let names = ["70% cacao", "nata", "2x1", "24/12", "7up", "arroz"]
        for text in names {
            XCTAssertFalse(
                QuickAddParser.looksLikeQuantity(text),
                "«\(text)» no es una cantidad"
            )
        }
    }

    func testSplitTrailingParentheticalReturnsDraftOnlyForQuantity() throws {
        XCTAssertEqual(
            QuickAddParser.splitTrailingParenthetical("Leche (2)"),
            QuickAddParser.Draft(name: "Leche", quantity: "2")
        )
        XCTAssertEqual(
            QuickAddParser.splitTrailingParenthetical("Palta (2 (grandes))"),
            QuickAddParser.Draft(name: "Palta", quantity: "2 (grandes)")
        )
        XCTAssertNil(QuickAddParser.splitTrailingParenthetical("Crema de leche (nata)"))
    }
}
