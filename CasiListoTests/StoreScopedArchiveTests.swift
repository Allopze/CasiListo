import SwiftData
import UIKit
import XCTest
@testable import CasiListo

/// Cerrar la compra con el filtro de supermercado puesto: lo comprado en el otro
/// supermercado se quedaba archivado a ciegas. Solo debe archivar la tienda
/// filtrada, tanto sin boleta como con boleta.
@MainActor
final class StoreScopedArchiveTests: XCTestCase {

    func testArchivingWithStoreKeepsOtherStorePurchasedInActiveList() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let activeList = ShoppingList(title: "Mi compra")
        let jumboItem = ShoppingItem(name: "Leche", listID: activeList.id, status: .purchased, price: 1_490, store: .jumbo)
        let liderItem = ShoppingItem(name: "Pan", listID: activeList.id, status: .purchased, price: 1_200, store: .lider)
        let pendingItem = ShoppingItem(name: "Huevos", listID: activeList.id, status: .pending, store: .jumbo)
        context.insert(activeList)
        [jumboItem, liderItem, pendingItem].forEach { context.insert($0) }

        try ShoppingPersistenceCoordinator(context: context).archivePurchased(
            from: [jumboItem, liderItem, pendingItem],
            activeList: activeList,
            store: .jumbo
        )

        // Se crea una sola compra, la de Jumbo.
        let completedLists = try context.fetch(FetchDescriptor<ShoppingList>())
            .filter { $0.status == .completed }
        XCTAssertEqual(completedLists.count, 1)
        let jumboPurchase = try XCTUnwrap(completedLists.first)
        XCTAssertEqual(jumboPurchase.storeScope, .jumbo)
        XCTAssertEqual(jumboPurchase.purchasedCount, 1)
        XCTAssertEqual(jumboPurchase.totalSpent, 1_490)
        XCTAssertEqual(jumboItem.listID, jumboPurchase.id)

        // Lo comprado en Líder sigue en la lista activa y conserva su estado.
        XCTAssertEqual(liderItem.listID, activeList.id)
        XCTAssertEqual(liderItem.status, .purchased)
        XCTAssertEqual(pendingItem.listID, activeList.id)

        // Los contadores de la lista activa reflejan lo que quedó.
        XCTAssertEqual(activeList.purchasedCount, 1)
        XCTAssertEqual(activeList.pendingCount, 1)
        XCTAssertEqual(activeList.totalSpent, 1_200)
    }

    func testArchivingWithoutStoreStillCreatesOnePurchasePerStore() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let activeList = ShoppingList(title: "Mi compra")
        let jumboItem = ShoppingItem(name: "Leche", listID: activeList.id, status: .purchased, price: 1_490, store: .jumbo)
        let liderItem = ShoppingItem(name: "Pan", listID: activeList.id, status: .purchased, price: 1_200, store: .lider)
        context.insert(activeList)
        [jumboItem, liderItem].forEach { context.insert($0) }

        try ShoppingPersistenceCoordinator(context: context).archivePurchased(
            from: [jumboItem, liderItem],
            activeList: activeList
        )

        let completedLists = try context.fetch(FetchDescriptor<ShoppingList>())
            .filter { $0.status == .completed }
        XCTAssertEqual(completedLists.count, 2)
        let jumboPurchase = completedLists.first { $0.storeScope == .jumbo }
        let liderPurchase = completedLists.first { $0.storeScope == .lider }
        XCTAssertEqual(jumboItem.listID, jumboPurchase?.id)
        XCTAssertEqual(liderItem.listID, liderPurchase?.id)
        XCTAssertEqual(activeList.purchasedCount, 0)
    }

    func testReceiptClosingWithOnlyReceiptStoreKeepsOtherStorePurchased() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let activeList = ShoppingList(title: "Mi compra")
        let scannedItem = ShoppingItem(name: "Leche", listID: activeList.id, status: .purchased, store: .jumbo)
        let unscannedSameStore = ShoppingItem(name: "Pan", listID: activeList.id, status: .purchased, price: 1_200, store: .jumbo)
        let otherStorePurchased = ShoppingItem(name: "Queso", listID: activeList.id, status: .purchased, price: 3_500, store: .lider)
        let pendingItem = ShoppingItem(name: "Huevos", listID: activeList.id, status: .pending, store: .jumbo)
        context.insert(activeList)
        [scannedItem, unscannedSameStore, otherStorePurchased, pendingItem].forEach { context.insert($0) }

        let summary = try ReceiptPurchaseService.register(
            entries: [
                ReceiptPurchaseEntry(name: "Leche", price: 1_490, associatedItemID: scannedItem.id),
                ReceiptPurchaseEntry(name: "Galletas", price: 890, quantity: 2)
            ],
            receiptImage: receiptImage(),
            store: .jumbo,
            activeList: activeList,
            allItems: [scannedItem, unscannedSameStore, otherStorePurchased, pendingItem],
            categories: [],
            context: context,
            archivingPurchased: true,
            onlyReceiptStore: true
        )
        defer {
            if let filename = summary.list.receiptImageFilename {
                ReceiptImageStore.delete(named: filename)
            }
        }

        // La boleta de Jumbo archiva lo suyo, incluso lo comprado que no sale en ella.
        XCTAssertEqual(summary.receiptProductCount, 2)
        XCTAssertEqual(summary.mergedPurchasedCount, 1)
        XCTAssertEqual(summary.list.purchasedCount, 3)
        XCTAssertEqual(summary.list.totalSpent, 1_490 + 1_780 + 1_200)
        XCTAssertEqual(scannedItem.listID, summary.list.id)
        XCTAssertEqual(unscannedSameStore.listID, summary.list.id)

        // Lo comprado en Líder no se toca ni genera una compra de Líder.
        XCTAssertEqual(summary.otherStoreArchivedCount, 0)
        XCTAssertEqual(otherStorePurchased.listID, activeList.id)
        XCTAssertEqual(otherStorePurchased.status, .purchased)
        let completedLists = try context.fetch(FetchDescriptor<ShoppingList>())
            .filter { $0.status == .completed }
        XCTAssertEqual(completedLists.count, 1)
        XCTAssertEqual(completedLists.first?.storeScope, .jumbo)
        XCTAssertEqual(activeList.purchasedCount, 1)
        XCTAssertEqual(pendingItem.listID, activeList.id)
        XCTAssertEqual(pendingItem.status, .pending)
    }

    func testReceiptClosingWithoutOnlyReceiptStoreArchivesOtherStoresAsBefore() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let activeList = ShoppingList(title: "Mi compra")
        let scannedItem = ShoppingItem(name: "Leche", listID: activeList.id, status: .purchased, store: .jumbo)
        let unscannedSameStore = ShoppingItem(name: "Pan", listID: activeList.id, status: .purchased, price: 1_200, store: .jumbo)
        let otherStorePurchased = ShoppingItem(name: "Queso", listID: activeList.id, status: .purchased, price: 3_500, store: .lider)
        context.insert(activeList)
        [scannedItem, unscannedSameStore, otherStorePurchased].forEach { context.insert($0) }

        let summary = try ReceiptPurchaseService.register(
            entries: [
                ReceiptPurchaseEntry(name: "Leche", price: 1_490, associatedItemID: scannedItem.id),
                ReceiptPurchaseEntry(name: "Galletas", price: 890, quantity: 2)
            ],
            receiptImage: receiptImage(),
            store: .jumbo,
            activeList: activeList,
            allItems: [scannedItem, unscannedSameStore, otherStorePurchased],
            categories: [],
            context: context,
            archivingPurchased: true,
            onlyReceiptStore: false
        )
        defer {
            if let filename = summary.list.receiptImageFilename {
                ReceiptImageStore.delete(named: filename)
            }
        }

        // Sin la restricción por tienda, Líder se archiva en su propia compra.
        XCTAssertEqual(summary.mergedPurchasedCount, 1)
        XCTAssertEqual(summary.otherStoreArchivedCount, 1)
        let completedLists = try context.fetch(FetchDescriptor<ShoppingList>())
            .filter { $0.status == .completed }
        XCTAssertEqual(completedLists.count, 2)
        let liderPurchase = completedLists.first { $0.storeScope == .lider }
        XCTAssertEqual(otherStorePurchased.listID, liderPurchase?.id)
        XCTAssertEqual(liderPurchase?.totalSpent, 3_500)
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: ShoppingItem.self, ShoppingList.self, ProductCatalogItem.self, Category.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func receiptImage() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20)).image { context in
            UIColor.white.setFill()
            context.cgContext.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
        }
    }
}
