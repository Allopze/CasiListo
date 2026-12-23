import Foundation

/// Interpreta lo que la persona escribe en la barra rápida: «2kg arroz»,
/// «1/2 kilo pan» o «docena de huevos». Antes la barra solo reconocía un
/// número pegado a una unidad corta, así que «2kg arroz» se guardaba como un
/// producto con ese nombre y «1 litro de aceite» quedaba llamado «litro de
/// aceite».
nonisolated enum QuickAddParser {
    struct Draft: Equatable, Sendable {
        let name: String
        let quantity: String
    }

    private static let unicodeFractions: Set<Character> = ["½", "¼", "¾", "⅓", "⅔"]
    /// «docena», «kilo» y «litro» sin número valen 1: «kilo de pan».
    private static let bareOneUnits: Set<String> = ["docena", "kilo", "litro"]
    private static let quantityLeadingWords: Set<String> = [
        "docena", "docenas", "kilo", "kilos", "litro", "litros",
        "par", "varios", "varias"
    ]
    private static let numberWords: [String: (display: String, integer: Int?)] = [
        "un": ("1", 1),
        "una": ("1", 1),
        "dos": ("2", 2),
        "tres": ("3", 3),
        "cuatro": ("4", 4),
        "cinco": ("5", 5),
        "seis": ("6", 6),
        "siete": ("7", 7),
        "ocho": ("8", 8),
        "nueve": ("9", 9),
        "diez": ("10", 10),
        "medio": ("1/2", nil),
        "media": ("1/2", nil)
    ]

    private struct ParsedNumber {
        let display: String
        let consumed: Int
        let isInteger: Bool
        let integerValue: Int?
        let usesWords: Bool
    }

    static func parse(_ text: String) -> Draft {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let words = splitWords(trimmed)
        guard !words.isEmpty else { return Draft(name: "", quantity: "") }
        let fullText = words.joined(separator: " ")

        // 1. «Leche (2)»: el paréntesis final guarda la cantidad tal cual.
        if let parenthetical = splitTrailingParenthetical(trimmed) {
            return parenthetical
        }

        // 2. «pan x3», «yogur 3x», «pan x 3».
        if let trailing = trailingMultiplier(words: words, fullText: fullText) {
            return trailing
        }

        // 3. «2kg arroz», «docena de huevos», «12 huevos».
        if let leading = leadingQuantity(words: words) {
            let name = collapsed(leading.name)
            if name.isEmpty { return Draft(name: fullText, quantity: "") }
            return Draft(name: name, quantity: leading.quantity)
        }

        // 4. «papas 2 kilos», «huevos media docena».
        if let trailing = trailingMeasure(words: words) {
            return trailing
        }

        // 5. «Leche: 2», «Leche - 2»: el número final solo cuenta con signo.
        if let trailing = trailingSignedInteger(words: words) {
            return trailing
        }

        return Draft(name: fullText, quantity: "")
    }

    /// ¿Este texto entre paréntesis es una cantidad («2», «1 kg», «docena»,
    /// «un poco») o parte del nombre («nata»)?
    static func looksLikeQuantity(_ text: String) -> Bool {
        let words = splitWords(text)
        guard let first = words.first else { return false }
        let normalized = ProductNameNormalizer.normalize(first)
        if quantityLeadingWords.contains(normalized) { return true }
        if QuantitySemantics.isNumberWithUnit(first) { return true }
        return parseNumber(words, at: 0) != nil
    }

    /// Separa «Leche (2)» en nombre y cantidad; `nil` si el paréntesis final no
    /// es una cantidad. Equilibra desde el final para que «Palta (2 (grandes))»
    /// devuelva «2 (grandes)» entero.
    static func splitTrailingParenthetical(_ text: String) -> Draft? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasSuffix(")") else { return nil }

        var depth = 0
        var openIndex: String.Index?
        var index = trimmed.endIndex
        while index > trimmed.startIndex {
            index = trimmed.index(before: index)
            let character = trimmed[index]
            if character == ")" {
                depth += 1
            } else if character == "(" {
                depth -= 1
                if depth == 0 {
                    openIndex = index
                    break
                }
            }
        }
        guard let open = openIndex, depth == 0 else { return nil }

        let insideStart = trimmed.index(after: open)
        let insideEnd = trimmed.index(before: trimmed.endIndex)
        let inside = String(trimmed[insideStart..<insideEnd])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let before = collapsed(String(trimmed[..<open]))
        guard !before.isEmpty, !inside.isEmpty, looksLikeQuantity(inside) else { return nil }

        return Draft(name: before, quantity: inside)
    }

    // MARK: - Reglas de cantidad

    private static func trailingMultiplier(words: [String], fullText: String) -> Draft? {
        guard words.count >= 2, let last = words.last else { return nil }
        var amount: String?
        var nameWords: [String] = []

        if let captured = match("^[xX](\\d+(?:[.,]\\d+)?)$", in: last) {
            amount = captured[1]
            nameWords = Array(words.dropLast())
        } else if let captured = match("^(\\d+(?:[.,]\\d+)?)[xX]$", in: last) {
            amount = captured[1]
            nameWords = Array(words.dropLast())
        } else if words.count >= 3,
                  words[words.count - 2].lowercased() == "x",
                  let captured = match("^(\\d+(?:[.,]\\d+)?)$", in: last) {
            amount = captured[1]
            nameWords = Array(words.dropLast(2))
        }

        guard let amount else { return nil }
        let name = cleanTrailingName(nameWords)
        guard !name.isEmpty else { return Draft(name: fullText, quantity: "") }
        return Draft(
            name: name,
            quantity: amount.replacingOccurrences(of: ",", with: ".")
        )
    }

    private static func leadingQuantity(words: [String]) -> (name: String, quantity: String)? {
        if let multiplier = leadingMultiplier(words: words) {
            return stripLeadingDe(words: words, consumed: multiplier.consumed, quantity: multiplier.value)
        }
        if let measure = leadingMeasure(words: words) {
            return stripLeadingDe(words: words, consumed: measure.consumed, quantity: measure.quantity)
        }
        if let bare = leadingBareUnit(words: words) {
            return stripLeadingDe(words: words, consumed: bare.consumed, quantity: bare.quantity)
        }
        if let plain = leadingPlainNumber(words: words) {
            return stripLeadingDe(words: words, consumed: plain.consumed, quantity: plain.value)
        }
        return nil
    }

    private static func leadingMultiplier(words: [String]) -> (consumed: Int, value: String)? {
        guard let first = words.first else { return nil }
        if let captured = match("^[xX](\\d+(?:[.,]\\d+)?)$", in: first) {
            return (1, decimalText(captured[1]))
        }
        if let captured = match("^(\\d+(?:[.,]\\d+)?)[xX]$", in: first) {
            return (1, decimalText(captured[1]))
        }
        guard words.count >= 2 else { return nil }
        let second = words[1]
        if first.lowercased() == "x",
           let captured = match("^(\\d+(?:[.,]\\d+)?)$", in: second) {
            return (2, decimalText(captured[1]))
        }
        if second.lowercased() == "x",
           let captured = match("^(\\d+(?:[.,]\\d+)?)$", in: first) {
            return (2, decimalText(captured[1]))
        }
        return nil
    }

    private static func leadingMeasure(words: [String]) -> (consumed: Int, quantity: String)? {
        guard let first = words.first else { return nil }
        if QuantitySemantics.isNumberWithUnit(first),
           let parts = QuantitySemantics.numberAndUnitParts(of: first) {
            return (1, decimalText(parts.number) + parts.unit)
        }
        guard let number = parseNumber(words, at: 0) else { return nil }
        let unitIndex = number.consumed
        guard unitIndex < words.count, isUnitToken(words[unitIndex]) else { return nil }

        let unit = words[unitIndex]
        var consumed = unitIndex + 1
        var display = number.display
        if let extraQuarters = trailingModifier(in: words, at: consumed) {
            guard number.isInteger, let value = number.integerValue else { return nil }
            display = formatWithQuarters(integer: value, extraQuarters: extraQuarters)
            consumed += 2
        }
        return (consumed, display + " " + unit)
    }

    private static func leadingBareUnit(words: [String]) -> (consumed: Int, quantity: String)? {
        guard let first = words.first,
              bareOneUnits.contains(ProductNameNormalizer.normalize(first))
        else { return nil }
        var consumed = 1
        var display = "1"
        if let extraQuarters = trailingModifier(in: words, at: consumed) {
            display = formatWithQuarters(integer: 1, extraQuarters: extraQuarters)
            consumed += 2
        }
        return (consumed, display + " " + first)
    }

    private static func leadingPlainNumber(words: [String]) -> (consumed: Int, value: String)? {
        guard let number = parseNumber(words, at: 0), !number.usesWords else { return nil }
        return (number.consumed, number.display)
    }

    private static func stripLeadingDe(
        words: [String],
        consumed: Int,
        quantity: String
    ) -> (name: String, quantity: String) {
        var start = consumed
        if start < words.count,
           ProductNameNormalizer.normalize(words[start]) == "de",
           start + 1 < words.count {
            start += 1
        }
        return (words.dropFirst(start).joined(separator: " "), quantity)
    }

    private static func trailingMeasure(words: [String]) -> Draft? {
        guard words.count >= 2, let last = words.last else { return nil }

        if QuantitySemantics.isNumberWithUnit(last),
           let parts = QuantitySemantics.numberAndUnitParts(of: last) {
            let name = cleanTrailingName(Array(words.dropLast()))
            guard !name.isEmpty else { return nil }
            return Draft(name: name, quantity: decimalText(parts.number) + parts.unit)
        }

        var end = words.count
        var extraQuarters: Int?
        if end >= 2, let modifier = trailingModifier(in: words, at: end - 2) {
            extraQuarters = modifier
            end -= 2
        }
        guard end >= 2 else { return nil }

        let unitIndex = end - 1
        let unit = words[unitIndex]
        guard isUnitToken(unit) else { return nil }

        let lowerBound = max(0, unitIndex - 2)
        var foundNumber: ParsedNumber?
        var numberStart: Int?
        for start in lowerBound..<unitIndex {
            if let number = parseNumber(words, at: start), start + number.consumed == unitIndex {
                foundNumber = number
                numberStart = start
                break
            }
        }
        guard let number = foundNumber, let start = numberStart else { return nil }

        var display = number.display
        if let extraQuarters {
            guard number.isInteger, let value = number.integerValue else { return nil }
            display = formatWithQuarters(integer: value, extraQuarters: extraQuarters)
        }
        let name = cleanTrailingName(Array(words[0..<start]))
        guard !name.isEmpty else { return nil }
        return Draft(name: name, quantity: display + " " + unit)
    }

    private static func trailingSignedInteger(words: [String]) -> Draft? {
        guard words.count >= 2, let last = words.last else { return nil }
        guard let captured = match("^(\\d+)$", in: last),
              let value = Int(captured[1]),
              (1...99).contains(value)
        else { return nil }
        guard hasTrailingSign(words[words.count - 2]) else { return nil }

        let name = cleanTrailingName(Array(words.dropLast()))
        guard !name.isEmpty else { return nil }
        return Draft(name: name, quantity: String(value))
    }

    // MARK: - Números

    private static func parseNumber(_ words: [String], at index: Int) -> ParsedNumber? {
        guard index < words.count else { return nil }
        let word = words[index]

        if match("^(\\d+)([½¼¾⅓⅔])$", in: word) != nil {
            return ParsedNumber(display: word, consumed: 1, isInteger: false, integerValue: nil, usesWords: false)
        }
        if isUnicodeFraction(word) {
            return ParsedNumber(display: word, consumed: 1, isInteger: false, integerValue: nil, usesWords: false)
        }
        if let captured = match("^(\\d+)([.,]\\d+)$", in: word) {
            return ParsedNumber(
                display: captured[1] + decimalText(captured[2]),
                consumed: 1,
                isInteger: false,
                integerValue: nil,
                usesWords: false
            )
        }
        if fractionComponents(word) != nil {
            return ParsedNumber(display: word, consumed: 1, isInteger: false, integerValue: nil, usesWords: false)
        }
        if let captured = match("^(\\d+)$", in: word), let value = Int(captured[1]) {
            if index + 1 < words.count {
                let next = words[index + 1]
                if fractionComponents(next) != nil || isUnicodeFraction(next) {
                    return ParsedNumber(
                        display: "\(word) \(next)",
                        consumed: 2,
                        isInteger: false,
                        integerValue: nil,
                        usesWords: false
                    )
                }
            }
            return ParsedNumber(
                display: word,
                consumed: 1,
                isInteger: true,
                integerValue: value,
                usesWords: false
            )
        }
        let normalized = ProductNameNormalizer.normalize(word)
        if let entry = numberWords[normalized] {
            return ParsedNumber(
                display: entry.display,
                consumed: 1,
                isInteger: entry.integer != nil,
                integerValue: entry.integer,
                usesWords: true
            )
        }
        return nil
    }

    /// Fracción de un dígito por un dígito con numerador menor: «24/12» no es
    /// una fracción válida y se queda dentro del nombre del producto.
    private static func fractionComponents(_ word: String) -> (Int, Int)? {
        guard let captured = match("^(\\d)/(\\d)$", in: word),
              let numerator = Int(captured[1]),
              let denominator = Int(captured[2]),
              denominator > 0,
              numerator < denominator
        else { return nil }
        return (numerator, denominator)
    }

    private static func isUnicodeFraction(_ word: String) -> Bool {
        guard word.count == 1, let character = word.first else { return false }
        return unicodeFractions.contains(character)
    }

    private static func decimalText(_ value: String) -> String {
        value.replacingOccurrences(of: ",", with: ".")
    }

    /// «y medio», «y media», «y cuarto» → mitad o cuarto de entero. Devuelve
    /// el índice donde está la «y» para no confundir «2 kilos y medio» con un
    /// producto llamado «y medio».
    private static func trailingModifier(in words: [String], at index: Int) -> Int? {
        guard index >= 0, index + 1 < words.count else { return nil }
        guard ProductNameNormalizer.normalize(words[index]) == "y" else { return nil }
        switch ProductNameNormalizer.normalize(words[index + 1]) {
        case "medio", "media":
            return 2
        case "cuarto":
            return 1
        default:
            return nil
        }
    }

    private static func formatWithQuarters(integer: Int, extraQuarters: Int) -> String {
        let totalQuarters = integer * 4 + extraQuarters
        let whole = totalQuarters / 4
        switch totalQuarters % 4 {
        case 1: return "\(whole).25"
        case 2: return "\(whole).5"
        case 3: return "\(whole).75"
        default: return "\(whole)"
        }
    }

    // MARK: - Unidades y limpieza

    private static func isUnitToken(_ token: String) -> Bool {
        let normalized = ProductNameNormalizer.normalize(token)
        guard !normalized.isEmpty else { return false }
        return QuantitySemantics.isUnitWord(token) || QuantitySemantics.dozenWords.contains(normalized)
    }

    private static func hasTrailingSign(_ token: String) -> Bool {
        guard let last = token.last else { return false }
        return ":;-–—=".contains(last)
    }

    private static func cleanTrailingName(_ words: [String]) -> String {
        var result = words
        while let last = result.last {
            var candidate = last
            while let character = candidate.last, ":;,-".contains(character) {
                candidate.removeLast()
            }
            if candidate.isEmpty {
                result.removeLast()
                continue
            }
            let lowered = candidate.lowercased()
            let isLooseToken = lowered == "x" || lowered == "de"
                || candidate == "–" || candidate == "—" || candidate == "="
            if isLooseToken {
                result.removeLast()
                continue
            }
            if candidate != last {
                result[result.count - 1] = candidate
            }
            break
        }
        return result.joined(separator: " ")
    }

    private static func splitWords(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    private static func collapsed(_ text: String) -> String {
        splitWords(text).joined(separator: " ")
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
