import SwiftData
import XCTest
@testable import CasiListo

/// Regla única para volver a anotar un producto que ya está en la lista activa.
@MainActor
final class ReAddPolicyTests: XCTestCase {

    private func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: ShoppingItem.self, ShoppingList.self, ProductCatalogItem.self, CasiListo.Category.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    // MARK: - La regla

    func testPendingWithoutQuantityIsUnchanged() {
        let item = ShoppingItem(name: "Leche", quantity: "2", status: .pending)

        XCTAssertEqual(ReAddPolicy.outcome(for: item, typedQuantity: ""), .unchanged)
        let change = ReAddPolicy.apply(to: item, typedQuantity: "")
        XCTAssertEqual(change.outcome, .unchanged)
        XCTAssertEqual(item.status, .pending)
        XCTAssertEqual(item.quantity, "2")
    }

    func testPendingWithSameQuantityIsUnchanged() {
        let item = ShoppingItem(name: "Leche", quantity: "2", status: .pending)

        XCTAssertEqual(ReAddPolicy.outcome(for: item, typedQuantity: " 2 "), .unchanged)
        let change = ReAddPolicy.apply(to: item, typedQuantity: " 2 ")
        XCTAssertEqual(change.outcome, .unchanged)
        XCTAssertEqual(item.quantity, "2")
    }

    func testPendingWithDifferentQuantityReplacesIt() {
        let item = ShoppingItem(name: "Leche", quantity: "2", status: .pending)

        XCTAssertEqual(ReAddPolicy.outcome(for: item, typedQuantity: "3"), .quantityChanged)
        let change = ReAddPolicy.apply(to: item, typedQuantity: "3")
        XCTAssertEqual(change.outcome, .quantityChanged)
        XCTAssertEqual(item.status, .pending)
        XCTAssertEqual(item.quantity, "3")
    }

    func testNonPendingStatusesReactivateAndPreserveEverythingWithoutNewQuantity() {
        let category = Category(name: "Lácteos y huevos", sfSymbol: "oval.portrait.fill", sortIndex: 9)

        for status in [ShoppingItemStatus.purchased, .skipped, .unavailable] {
            let item = ShoppingItem(
                name: "Leche",
                quantity: "2 lt",
                category: category,
                note: "Deslactosada",
                status: status,
                sortOrder: 7,
                price: 1490,
                store: .lider,
                voiceNoteFilename: "voice-1.m4a"
            )

            XCTAssertEqual(ReAddPolicy.outcome(for: item, typedQuantity: ""), .reactivated)
            let change = ReAddPolicy.apply(to: item, typedQuantity: "")

            XCTAssertEqual(change.outcome, .reactivated)
            XCTAssertEqual(item.status, .pending)
            XCTAssertEqual(item.quantity, "2 lt")
            XCTAssertEqual(item.note, "Deslactosada")
            XCTAssertEqual(item.price, 1490)
            XCTAssertEqual(item.category.name, "Lácteos y huevos")
            XCTAssertEqual(item.store, .lider)
            XCTAssertEqual(item.sortOrder, 7)
            XCTAssertEqual(item.voiceNoteFilename, "voice-1.m4a")
        }
    }

    func testNonPendingWithTypedQuantityReactivatesAndReplacesIt() {
        let item = ShoppingItem(name: "Leche", quantity: "1", status: .purchased)

        let change = ReAddPolicy.apply(to: item, typedQuantity: "3")

        XCTAssertEqual(change.outcome, .reactivated)
        XCTAssertEqual(item.status, .pending)
        XCTAssertEqual(item.quantity, "3")
        XCTAssertEqual(change.previousStatus, .purchased)
        XCTAssertEqual(change.previousQuantity, "1")
    }

    func testRevertRestoresPreviousStatusAndQuantity() {
        let purchased = ShoppingItem(name: "Leche", quantity: "2", status: .purchased)
        let reactiveChange = ReAddPolicy.apply(to: purchased, typedQuantity: "3")
        XCTAssertEqual(purchased.status, .pending)
        XCTAssertEqual(purchased.quantity, "3")

        reactiveChange.revert()
        XCTAssertEqual(purchased.status, .purchased)
        XCTAssertEqual(purchased.quantity, "2")

        let pending = ShoppingItem(name: "Pan", quantity: "1", status: .pending)
        let quantityChange = ReAddPolicy.apply(to: pending, typedQuantity: "4")
        XCTAssertEqual(pending.quantity, "4")

        quantityChange.revert()
        XCTAssertEqual(pending.status, .pending)
        XCTAssertEqual(pending.quantity, "1")
    }

    // MARK: - Cómo se encuentra el existente

    func testExistingWithExplicitStoreRequiresSameStore() {
        let lider = ShoppingItem(name: "Leche", status: .purchased, store: .lider)

        XCTAssertNil(ReAddPolicy.existing(named: "leche", store: .jumbo, isStoreExplicit: true, in: [lider]))
        XCTAssertTrue(ReAddPolicy.existing(named: " LECHE ", store: .lider, isStoreExplicit: true, in: [lider]) === lider)
    }

    func testExistingWithGuessedStoreMatchesProductInAnyStore() {
        let lider = ShoppingItem(name: "Leche", status: .purchased, store: .lider)

        XCTAssertTrue(ReAddPolicy.existing(named: "leche", store: .jumbo, isStoreExplicit: false, in: [lider]) === lider)
    }

    func testExistingPrefersPendingThenRequestedStoreThenFirst() {
        let purchasedJumbo = ShoppingItem(name: "Leche", status: .purchased, store: .jumbo)
        let pendingLider = ShoppingItem(name: "Leche", status: .pending, store: .lider)
        let pendingLiderSecond = ShoppingItem(name: "Leche", status: .pending, store: .lider)

        XCTAssertTrue(
            ReAddPolicy.existing(
                named: "leche",
                store: .jumbo,
                isStoreExplicit: false,
                in: [purchasedJumbo, pendingLider, pendingLiderSecond]
            ) === pendingLider
        )

        let pendingJumbo = ShoppingItem(name: "Leche", status: .pending, store: .jumbo)
        XCTAssertTrue(
            ReAddPolicy.existing(
                named: "leche",
                store: .jumbo,
                isStoreExplicit: false,
                in: [pendingLider, pendingJumbo]
            ) === pendingJumbo
        )

        XCTAssertTrue(
            ReAddPolicy.existing(
                named: "leche",
                store: .lider,
                isStoreExplicit: true,
                in: [pendingLider, pendingLiderSecond]
            ) === pendingLider
        )

        let purchasedLider = ShoppingItem(name: "Leche", status: .purchased, store: .lider)
        XCTAssertTrue(
            ReAddPolicy.existing(
                named: "leche",
                store: .jumbo,
                isStoreExplicit: false,
                in: [purchasedLider, purchasedJumbo]
            ) === purchasedJumbo
        )
    }

    // MARK: - Barra rápida

    func testQuickAddReactivatesHiddenPurchasedItemAndUpdatesDerivedState() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let category = Category(name: "Lácteos y huevos", sfSymbol: "oval.portrait.fill", sortIndex: 0)
        let activeList = ShoppingList(title: "Compra actual")
        let item = ShoppingItem(
            name: "Leche",
            listID: activeList.id,
            quantity: "2",
            category: category,
            status: .purchased,
            store: .lider
        )
        context.insert(category)
        context.insert(activeList)
        context.insert(item)
        try context.save()

        let viewModel = ShoppingListViewModel()
        viewModel.bind(listID: activeList.id)
        viewModel.showPurchased = false
        viewModel.updateDerivedState(items: [item], categories: [category])
        XCTAssertTrue(viewModel.derivedGroups.isEmpty)
        XCTAssertEqual(viewModel.derivedSummary.pendingCount, 0)
        XCTAssertEqual(viewModel.derivedSummary.purchasedCount, 1)

        viewModel.quickAddText = "leche"
        viewModel.addQuickItem(
            to: activeList,
            from: [item],
            categories: [category],
            context: context
        )

        XCTAssertEqual(item.status, .pending)
        XCTAssertEqual(item.quantity, "2")
        XCTAssertEqual(item.store, .lider)
        XCTAssertEqual(viewModel.quickAddText, "")
        XCTAssertEqual(viewModel.derivedSummary.pendingCount, 1)
        XCTAssertEqual(viewModel.derivedSummary.purchasedCount, 0)
        XCTAssertTrue(viewModel.derivedGroups.flatMap(\.items).contains { $0.id == item.id })
        XCTAssertEqual(try context.fetch(FetchDescriptor<ShoppingItem>()).count, 1)
        XCTAssertEqual(activeList.pendingCount, 1)
        XCTAssertEqual(activeList.purchasedCount, 0)
    }

    func testQuickAddWithJumboFilterCreatesJumboItemWhenLiderOneIsPurchased() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let category = Category(name: "Lácteos y huevos", sfSymbol: "oval.portrait.fill", sortIndex: 0)
        let activeList = ShoppingList(title: "Compra actual")
        let liderItem = ShoppingItem(
            name: "Leche",
            listID: activeList.id,
            quantity: "2",
            category: category,
            status: .purchased,
            store: .lider
        )
        context.insert(category)
        context.insert(activeList)
        context.insert(liderItem)
        try context.save()

        let viewModel = ShoppingListViewModel()
        viewModel.bind(listID: activeList.id)
        viewModel.selectedStore = .jumbo
        viewModel.updateDerivedState(items: [liderItem], categories: [category])

        viewModel.quickAddText = "leche"
        viewModel.addQuickItem(
            to: activeList,
            from: [liderItem],
            categories: [category],
            context: context
        )

        let stored = try context.fetch(FetchDescriptor<ShoppingItem>())
        XCTAssertEqual(stored.count, 2)
        XCTAssertEqual(liderItem.status, .purchased)
        let created = stored.first { $0.id != liderItem.id }
        XCTAssertEqual(created?.store, .jumbo)
        XCTAssertEqual(created?.status, .pending)
        XCTAssertEqual(created?.quantity, "")
    }

    // MARK: - Catálogo

    func testCatalogAddReactivatesPurchasedItemWithoutCreatingSecondRow() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let category = Category(name: "Lácteos y huevos", sfSymbol: "oval.portrait.fill", sortIndex: 0)
        let activeList = ShoppingList(title: "Compra actual")
        let existing = ShoppingItem(
            name: "Leche",
            listID: activeList.id,
            quantity: "2",
            category: category,
            status: .purchased,
            store: .lider
        )
        let catalogItem = ProductCatalogItem(name: "Leche", category: category, store: .jumbo)
        context.insert(category)
        context.insert(activeList)
        context.insert(existing)
        context.insert(catalogItem)
        try context.save()

        let reactivated = try CatalogService.addToActiveList(
            catalogItem,
            activeList: activeList,
            activeItems: [existing],
            context: context
        )

        XCTAssertTrue(reactivated === existing)
        XCTAssertEqual(existing.status, .pending)
        XCTAssertEqual(existing.store, .lider)
        XCTAssertEqual(existing.quantity, "2")
        XCTAssertEqual(try context.fetch(FetchDescriptor<ShoppingItem>()).count, 1)
        XCTAssertEqual(catalogItem.timesAdded, 1)
        XCTAssertNotNil(catalogItem.lastAddedAt)
        XCTAssertEqual(activeList.pendingCount, 1)
        XCTAssertEqual(activeList.purchasedCount, 0)
    }
}
