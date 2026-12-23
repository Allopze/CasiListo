import Foundation

/// Limpieza de las líneas que llegan pegadas desde WhatsApp, Notas o Mensajes.
///
/// Vivía como una expresión suelta dentro de `TextImporterSheet.parseText`, así
/// que no había forma de probarla: una lista numerada («1. Leche») perdía el
/// dígito pero conservaba el punto y el producto entraba llamándose «. Leche».
nonisolated enum PastedListParser {
    nonisolated struct PastedListRow: Equatable, Sendable {
        var name: String
        var quantity: String
        var note: String
        var isPurchased: Bool
        /// Raw value de `Store` si el texto lo dice; `nil` si no.
        var storeRawValue: String?
        /// Nombre real de la categoría (uno de `categoryNames`) si el texto lo dice; `nil` si no.
        var categoryName: String?
    }

    /// Alternancia, no clase de caracteres: `[-*•\d+\.]` borraba **un** carácter,
    /// así que «1. Leche» conservaba el punto y «10. Pan» perdía solo el «1».
    /// El punto solo es numeración si no lo sigue un dígito: «1.5 kg» y
    /// «1.500 g» no son una lista numerada. El guion exige espacio detrás:
    /// «1-2 kg» es una medida, no el ítem 1.
    private static let bulletPattern =
        #"^\s*(?:[-*•–—·▪◦‣●]\s*|\d{1,3}\.\-?(?!\d)\s*|\d{1,3}\)\s*|\d{1,3}-\s+)"#

    private static let checkboxPattern =
        #"^(⬜|☐|◻|◽|□|✅|☑|✔|✓|\[ \]|\[\]|\[x\]|\[X\])\uFE0F?\s*"#

    private static let purchasedMarkers: Set<String> = ["✅", "☑", "✔", "✓", "[x]", "[X]"]

    private static let titlePattern =
        #"^[^\p{L}]*?Lista:\s*(.+)\(([^()]+)\)\s*\*?\s*$"#

    private struct TitleMatch {
        let store: String?
    }

    /// Quita la viñeta o numeración inicial de una línea pegada.
    static func stripBullet(_ line: String) -> String {
        line.replacingOccurrences(of: bulletPattern, with: "", options: .regularExpression)
    }

    /// Convierte el texto pegado en filas. Ante la duda, una línea es un
    /// producto: la vista previa deja quitar una fila de más, pero una línea
    /// omitida no se ve nunca.
    static func rows(
        from text: String,
        categoryNames: [String],
        storeNames: [String]
    ) -> [PastedListRow] {
        let hasAnyCheckbox = containsCheckbox(in: text)
        var result: [PastedListRow] = []
        var currentCategory: String?
        var currentStore: String?
        var ownFormat = false

        for rawLine in text.components(separatedBy: .newlines) {
            let line = cleanLine(rawLine)
            if line.isEmpty {
                currentCategory = nil
                continue
            }

            let withoutBullet = stripBullet(line)

            // 2. Título propio de CasiListo: fija tienda y formato literal.
            if consumeCheckbox(withoutBullet) == nil,
               let title = parseTitle(line, storeNames: storeNames) {
                currentCategory = nil
                currentStore = title.store
                ownFormat = true
                continue
            }

            // 3. Encabezados de categoría.
            if let interior = singleAsteriskInterior(line) {
                if let category = matchCategory(interior, in: categoryNames) {
                    currentCategory = category
                    continue
                }
                if isAllUppercase(interior) {
                    currentCategory = nil
                    continue
                }
                // «*Leche*» no es encabezado: se quitan los asteriscos y sigue
                // como producto.
                if let row = makeRow(
                    from: interior,
                    ownFormat: ownFormat,
                    currentStore: currentStore,
                    currentCategory: currentCategory,
                    storeNames: storeNames
                ) {
                    result.append(row)
                }
                continue
            }

            if consumeCheckbox(withoutBullet) == nil,
               let label = colonHeaderLabel(withoutBullet) {
                currentCategory = matchCategory(label, in: categoryNames)
                continue
            }

            if hasAnyCheckbox,
               consumeCheckbox(withoutBullet) == nil,
               let category = matchCategory(withoutBullet, in: categoryNames) {
                currentCategory = category
                continue
            }

            // 4. Producto.
            if let row = makeRow(
                from: withoutBullet,
                ownFormat: ownFormat,
                currentStore: currentStore,
                currentCategory: currentCategory,
                storeNames: storeNames
            ) {
                result.append(row)
            }
        }

        return result
    }

    // MARK: - Fila

    private static func makeRow(
        from line: String,
        ownFormat: Bool,
        currentStore: String?,
        currentCategory: String?,
        storeNames: [String]
    ) -> PastedListRow? {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var isPurchased = false
        var hasCheckbox = false

        if let checkbox = consumeCheckbox(text) {
            isPurchased = checkbox.isPurchased
            hasCheckbox = true
            text = checkbox.rest
        }
        guard !text.isEmpty else { return nil }

        var note = ""
        let noteMarker = text.range(of: " [Nota: ")
            ?? (text.hasPrefix("[Nota: ") ? text.range(of: "[Nota: ") : nil)
        if text.hasSuffix("]"), let noteStart = noteMarker {
            let after = text[noteStart.upperBound...]
            if let close = after.lastIndex(of: "]") {
                note = String(after[..<close]).trimmingCharacters(in: .whitespacesAndNewlines)
                text = String(text[..<noteStart.lowerBound])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        var lineStore: String?
        if let store = stripTrailingStore(&text, storeNames: storeNames) {
            lineStore = store
        }
        guard !text.isEmpty else { return nil }

        let name: String
        let quantity: String
        if ownFormat && hasCheckbox {
            // El texto que comparte la app se vuelve a leer literal: «Queso
            // laminado 250 Gr.» no puede quedar partido en nombre y cantidad.
            if let split = QuickAddParser.splitTrailingParenthetical(text) {
                name = split.name
                quantity = split.quantity
            } else {
                name = text
                quantity = ""
            }
        } else {
            let draft = QuickAddParser.parse(text)
            name = draft.name
            quantity = draft.quantity
        }
        guard !name.isEmpty else { return nil }

        return PastedListRow(
            name: name,
            quantity: quantity,
            note: note,
            isPurchased: isPurchased,
            storeRawValue: lineStore ?? currentStore,
            categoryName: currentCategory
        )
    }

    // MARK: - Encabezados y título

    private static func parseTitle(_ line: String, storeNames: [String]) -> TitleMatch? {
        guard let captured = match(titlePattern, in: line), captured.count > 2 else { return nil }
        let storeName = captured[2].trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = ProductNameNormalizer.normalize(storeName)
        if normalized == "todos" { return TitleMatch(store: nil) }
        guard let matched = storeNames.first(where: {
            ProductNameNormalizer.normalize($0) == normalized
        }) else { return nil }
        return TitleMatch(store: matched)
    }

    private static func singleAsteriskInterior(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2, trimmed.hasPrefix("*"), trimmed.hasSuffix("*") else { return nil }
        let interior = String(trimmed.dropFirst().dropLast())
        guard !interior.isEmpty, !interior.contains("*") else { return nil }
        return interior.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isAllUppercase(_ text: String) -> Bool {
        guard text.rangeOfCharacter(from: .letters) != nil else { return false }
        return text == text.uppercased()
    }

    private static func colonHeaderLabel(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix(":"), trimmed.count > 1 else { return nil }
        let label = String(trimmed.dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? nil : label
    }

    private static func matchCategory(_ text: String, in categoryNames: [String]) -> String? {
        let normalized = ProductNameNormalizer.normalize(text)
        guard !normalized.isEmpty else { return nil }
        return categoryNames.first { ProductNameNormalizer.normalize($0) == normalized }
    }

    // MARK: - Casilla, nota y tienda

    private static func consumeCheckbox(_ text: String) -> (isPurchased: Bool, rest: String)? {
        guard let regex = try? NSRegularExpression(pattern: checkboxPattern) else { return nil }
        let ns = text as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        guard let result = regex.firstMatch(in: text, range: fullRange) else { return nil }
        let marker = ns.substring(with: result.range(at: 1))
        let consumed = result.range.location + result.range.length
        let rest = ns.substring(from: consumed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (purchasedMarkers.contains(marker), rest)
    }

    private static func containsCheckbox(in text: String) -> Bool {
        let pattern = "(⬜|☐|◻|◽|□|✅|☑|✔|✓|\\[ \\]|\\[\\]|\\[x\\]|\\[X\\])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return false }
        let ns = text as NSString
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) != nil
    }

    private static func stripTrailingStore(_ text: inout String, storeNames: [String]) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix("]"), let open = trimmed.lastIndex(of: "[") else { return nil }
        let close = trimmed.index(before: trimmed.endIndex)
        guard open < close else { return nil }
        let inside = String(trimmed[trimmed.index(after: open)..<close])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = ProductNameNormalizer.normalize(inside)
        guard let matched = storeNames.first(where: {
            ProductNameNormalizer.normalize($0) == normalized
        }) else { return nil }
        text = String(trimmed[..<open]).trimmingCharacters(in: .whitespacesAndNewlines)
        return matched
    }

    private static func cleanLine(_ line: String) -> String {
        let cleaning = CharacterSet.whitespacesAndNewlines.union(.controlCharacters)
        return line.trimmingCharacters(in: cleaning)
    }

    private static func match(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        guard let result = regex.firstMatch(in: text, range: fullRange) else { return nil }
        return (0..<result.numberOfRanges).map { index in
            let range = result.range(at: index)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }
}
