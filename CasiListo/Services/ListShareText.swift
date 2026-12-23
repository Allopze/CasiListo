import Foundation

/// Arma el texto que se comparte por WhatsApp o Notas y que el importador
/// vuelve a leer. Antes vivía dentro de la vista y perdía la tienda al pegar
/// una lista mezclada; ahora el título la nombra si es una sola y cada línea
/// la lleva cuando hay mezcla.
nonisolated enum ListShareText {
    struct Line: Equatable, Sendable {
        let name: String
        let quantity: String
        let note: String
        let isPurchased: Bool
        let storeRawValue: String
    }

    struct Section: Equatable, Sendable {
        let title: String
        let lines: [Line]
    }

    static func make(listTitle: String, storeFilter: String?, sections: [Section]) -> String {
        let allLines = sections.flatMap(\.lines)
        let distinctStores = Set(allLines.map(\.storeRawValue))

        let resolvedStore: String
        let useLineStores: Bool
        if let storeFilter {
            resolvedStore = storeFilter
            useLineStores = false
        } else if allLines.isEmpty {
            resolvedStore = "Todos"
            useLineStores = false
        } else if distinctStores.count == 1, let only = allLines.first?.storeRawValue {
            resolvedStore = only
            useLineStores = false
        } else {
            resolvedStore = "Todos"
            useLineStores = true
        }

        let title = singleLine(listTitle)
        if allLines.isEmpty {
            return "Mi lista \"\(title)\" en CasiListo (\(resolvedStore)) está vacía."
        }

        var text = "📝 *Lista: \(title) (\(resolvedStore))*\n\n"
        for section in sections {
            text += "*\(singleLine(section.title).uppercased())*\n"
            for line in section.lines {
                let check = line.isPurchased ? "✅" : "⬜"
                let quantity = singleLine(line.quantity)
                let qty = quantity.isEmpty ? "" : " (\(quantity))"
                let storeText: String
                if useLineStores {
                    let store = singleLine(line.storeRawValue)
                    storeText = store.isEmpty ? "" : " [\(store)]"
                } else {
                    storeText = ""
                }
                let note = singleLine(line.note)
                let noteText = note.isEmpty ? "" : " [Nota: \(note)]"
                text += "\(check) \(singleLine(line.name))\(qty)\(storeText)\(noteText)\n"
            }
            text += "\n"
        }
        return text
    }

    /// Una nota de dos líneas partía cada formato al pegarlo de vuelta: se
    /// cambian los saltos por un espacio en vez de descartar el texto.
    private static func singleLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
