import Foundation

/// Regla única para volver a anotar un producto que ya está en la lista activa.
///
/// Antes, marcar «Leche» como comprada y escribir «leche» en la barra rápida
/// encontraba el duplicado, no hacía nada visible y la leche seguía comprada:
/// quedaba fuera de los pendientes sin aviso. Además, con «leche» de Líder ya
/// comprada, escribir «leche» creaba otra leche de Jumbo.
@MainActor
enum ReAddPolicy {

    /// Resultado de aplicar la regla sobre un producto existente.
    enum Outcome: Equatable {
        /// El producto no estaba pendiente (comprado, pospuesto o no encontrado)
        /// y vuelve a estarlo.
        case reactivated
        /// Seguía pendiente y la cantidad nueva, no vacía y distinta, la reemplaza.
        case quantityChanged
        /// Seguía pendiente y no había cantidad nueva (o era la misma).
        case unchanged
    }

    /// Cambios aplicados a un ítem, con lo necesario para deshacerlos si
    /// `commit()` falla: el `rollback()` de SwiftData restaura la base, pero
    /// las instancias `@Model` ya leídas conservan los valores mutados (mismo
    /// motivo que el comentario de `applyPendingWidgetPurchases`).
    @MainActor
    struct Change {
        let outcome: Outcome
        let previousStatus: ShoppingItemStatus
        let previousQuantity: String
        private let item: ShoppingItem

        fileprivate init(
            outcome: Outcome,
            item: ShoppingItem,
            previousStatus: ShoppingItemStatus,
            previousQuantity: String
        ) {
            self.outcome = outcome
            self.item = item
            self.previousStatus = previousStatus
            self.previousQuantity = previousQuantity
        }

        func revert() {
            item.status = previousStatus
            item.quantity = previousQuantity
        }
    }

    /// Busca el producto equivalente en la lista activa.
    ///
    /// Con tienda explícita (filtro de supermercado, tienda escrita en el texto
    /// pegado o elegida en el formulario) solo cuenta el mismo nombre en la
    /// misma tienda; con tienda adivinada (catálogo o `SuggestedProducts`) el
    /// nombre basta para no duplicar «leche» de Líder como otra de Jumbo.
    /// Si hay varios candidatos: pendiente antes que no pendiente; a igualdad,
    /// la tienda pedida antes que otra; a igualdad, el primero del array.
    static func existing(
        named name: String,
        store: Store,
        isStoreExplicit: Bool,
        in items: [ShoppingItem]
    ) -> ShoppingItem? {
        let normalized = ProductNameNormalizer.normalize(name)
        guard !normalized.isEmpty else { return nil }

        var best: ShoppingItem?
        var bestIsPending = false
        var bestMatchesStore = false
        for item in items {
            guard ProductNameNormalizer.normalize(item.name) == normalized else { continue }
            if isStoreExplicit && item.store != store { continue }

            let isPending = item.status == .pending
            let matchesStore = item.store == store
            let isBetter: Bool
            if best == nil {
                isBetter = true
            } else if isPending != bestIsPending {
                isBetter = isPending
            } else if matchesStore != bestMatchesStore {
                isBetter = matchesStore
            } else {
                isBetter = false
            }
            if isBetter {
                best = item
                bestIsPending = isPending
                bestMatchesStore = matchesStore
            }
        }
        return best
    }

    /// Decide qué pasará al volver a anotar el producto, sin mutarlo. La usa
    /// la vista previa del importador de texto.
    static func outcome(for item: ShoppingItem, typedQuantity: String) -> Outcome {
        if item.status != .pending { return .reactivated }
        let typed = typedQuantity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return .unchanged }
        let current = item.quantity.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed == current ? .unchanged : .quantityChanged
    }

    /// Aplica la regla sobre un ítem existente: reactiva si no estaba pendiente
    /// (reemplazando la cantidad solo si se escribió una) o actualiza la
    /// cantidad si seguía pendiente. No crea filas nuevas.
    static func apply(to item: ShoppingItem, typedQuantity: String) -> Change {
        let outcome = outcome(for: item, typedQuantity: typedQuantity)
        let change = Change(
            outcome: outcome,
            item: item,
            previousStatus: item.status,
            previousQuantity: item.quantity
        )
        let typed = typedQuantity.trimmingCharacters(in: .whitespacesAndNewlines)
        switch outcome {
        case .reactivated:
            item.status = .pending
            if !typed.isEmpty {
                item.quantity = typed
            }
        case .quantityChanged:
            item.quantity = typed
        case .unchanged:
            break
        }
        return change
    }
}
