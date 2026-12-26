import Foundation
import SwiftData

enum CatalogError: LocalizedError {
    case noActiveList

    var errorDescription: String? {
        switch self {
        case .noActiveList:
            return "Crea una lista de compra antes de añadir productos del catálogo."
        }
    }
}

/// Operaciones entre el catálogo de productos y la lista de compra activa.
@MainActor
enum CatalogService {

    /// Añade un producto del catálogo a la lista activa. Si ya existe pendiente,
    /// no hace nada: la fila del catálogo ya comunica el estado. Si existe
    /// comprado, pospuesto o no encontrado, lo reactiva en vez de crear otra
    /// fila (mismo problema que la barra rápida: la leche comprada quedaba
    /// fuera de los pendientes).
    @discardableResult
    static func addToActiveList(
        _ catalogItem: ProductCatalogItem,
        activeList: ShoppingList?,
        activeItems: [ShoppingItem],
        context: ModelContext
    ) throws -> ShoppingItem? {
        // Sin lista destino el producto quedaba con `listID == nil`: invisible
        // en todas las pantallas y en el widget, y fuera de `activeItems`, así
        // que el control de duplicados tampoco lo veía y cada toque del «+»
        // creaba otra copia fantasma. Un servicio no debe poder hacer eso.
        guard let activeList else { throw CatalogError.noActiveList }

        // La tienda del catálogo es adivinada: con «leche» de Líder comprada,
        // añadir «Leche» del catálogo (Jumbo) debe reactivar la de Líder en
        // vez de crear una segunda leche.
        if let existing = ReAddPolicy.existing(
            named: catalogItem.name,
            store: catalogItem.store,
            isStoreExplicit: false,
            in: activeItems
        ) {
            let change = ReAddPolicy.apply(to: existing, typedQuantity: "")
            guard change.outcome == .reactivated else { return nil }

            let previousTimesAdded = catalogItem.timesAdded
            let previousLastAddedAt = catalogItem.lastAddedAt
            catalogItem.timesAdded += 1
            catalogItem.lastAddedAt = .now
            ShoppingListLifecycleService.updateActiveListCounters(activeList, items: activeItems)
            do {
                try ShoppingPersistenceCoordinator(context: context).commit()
            } catch {
                change.revert()
                catalogItem.timesAdded = previousTimesAdded
                catalogItem.lastAddedAt = previousLastAddedAt
                ShoppingListLifecycleService.updateActiveListCounters(activeList, items: activeItems)
                throw error
            }
            return existing
        }

        let item = ShoppingItem(
            name: catalogItem.name,
            listID: activeList.id,
            category: catalogItem.category,
            sortOrder: nextSortOrder(for: catalogItem.category, in: activeItems),
            store: catalogItem.store
        )
        context.insert(item)
        catalogItem.timesAdded += 1
        catalogItem.lastAddedAt = .now

        ShoppingListLifecycleService.updateActiveListCounters(activeList, items: activeItems + [item])
        try ShoppingPersistenceCoordinator(context: context).commit()
        return item
    }

    /// Quita de la lista activa el ítem pendiente equivalente a un producto del
    /// catálogo (toggle simétrico estilo Recordatorios).
    static func removeFromActiveList(
        _ catalogItem: ProductCatalogItem,
        activeList: ShoppingList?,
        activeItems: [ShoppingItem],
        context: ModelContext
    ) throws {
        let normalized = ProductNameNormalizer.normalize(catalogItem.name)
        guard let match = activeItems.first(where: {
            $0.status == .pending && ProductNameNormalizer.normalize($0.name) == normalized
        }) else { return }

        context.delete(match)
        let remaining = activeItems.filter { $0.id != match.id }
        if let activeList {
            ShoppingListLifecycleService.updateActiveListCounters(activeList, items: remaining)
        }
        try ShoppingPersistenceCoordinator(context: context).commit()
    }

    /// Registra en el catálogo un producto añadido manualmente para que el
    /// catálogo aprenda los productos propios del usuario. No guarda por sí
    /// mismo: el flujo que llama es responsable del commit.
    static func recordAddition(
        name: String,
        category: Category?,
        store: Store,
        context: ModelContext
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = ProductNameNormalizer.normalize(trimmed)
        guard !normalized.isEmpty else { return }

        // Reusar match() en vez de un fetch completo redundante.
        if let existing = match(named: trimmed, context: context) {
            existing.timesAdded += 1
            existing.lastAddedAt = .now
        } else {
            let entry = ProductCatalogItem(
                name: trimmed,
                category: category,
                store: store,
                timesAdded: 1,
                lastAddedAt: .now
            )
            context.insert(entry)
        }
    }

    /// Siguiente sortOrder disponible dentro de una categoría.
    nonisolated static func nextSortOrder(for category: Category, in items: [ShoppingItem]) -> Int {
        let categoryItems = items.filter { $0.category.name == category.name }
        return (categoryItems.map(\.sortOrder).max() ?? -1) + 1
    }

    /// Sugerencias de autocompletado desde el catálogo, ordenadas por uso
    /// (los productos que más agregas aparecen primero).
    nonisolated static func suggestions(for text: String, in catalogItems: [ProductCatalogItem]) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        return catalogItems
            .filter { ProductNameNormalizer.contains($0.name, query: text) }
            .sorted {
                if $0.timesAdded != $1.timesAdded { return $0.timesAdded > $1.timesAdded }
                return $0.name.localizedCompare($1.name) == .orderedAscending
            }
            .map(\.name)
    }

    /// Entrada del catálogo cuyo nombre normalizado coincide exactamente.
    static func match(named name: String, context: ModelContext) -> ProductCatalogItem? {
        let normalized = ProductNameNormalizer.normalize(name)
        guard !normalized.isEmpty else { return nil }
        let items = (try? context.fetch(FetchDescriptor<ProductCatalogItem>())) ?? []
        return items.first { ProductNameNormalizer.normalize($0.name) == normalized }
    }
}
