import SwiftUI
import SwiftData

/// Modal para seleccionar y aplicar plantillas predefinidas de compras.
struct TemplatesSheet: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let activeList: ShoppingList?
    let allItems: [ShoppingItem]
    let categories: [Category]
    let viewModel: ShoppingListViewModel
    let onFinished: () -> Void
    @State private var errorMessage: String?

    struct PresetTemplate: Identifiable {
        let id: String
        let title: String
        /// SF Symbol + color de la paleta de listas: un solo lenguaje de
        /// íconos en toda la app (antes eran emoji 3D junto a SF Symbols).
        let symbol: String
        let colorHex: String
        let description: String
        let items: [(name: String, quantity: String)]
        /// Las plantillas grandes muestran un resumen en vez de listar cada producto.
        var isSummarized: Bool = false
    }

    /// Plantilla generada con todo el catálogo de productos habituales,
    /// para partir con la lista completa desde un arranque vacío.
    private var fullCatalogTemplate: PresetTemplate {
        var seen = Set<String>()
        let uniqueNames = DefaultCategory.allCases
            .flatMap { SuggestedProducts.byCategory[$0] ?? [] }
            .filter { seen.insert(ProductNameNormalizer.normalize($0)).inserted }
        return PresetTemplate(
            id: "catalogo-completo",
            title: "Catálogo completo",
            symbol: "cart.fill",
            colorHex: "F5C518",
            description: "Todos los productos habituales, organizados en \(DefaultCategory.allCases.count) categorías.",
            items: uniqueNames.map { (name: $0, quantity: "") },
            isSummarized: true
        )
    }

    private let templates: [PresetTemplate] = [
        PresetTemplate(
            id: "asado",
            title: "Asado familiar",
            symbol: "flame.fill",
            colorHex: "FF5722",
            description: "Carnes, carbón, choripanes y bebidas para el fin de semana.",
            items: [
                ("Lomo liso", "1.5 kg"),
                ("Chorizo cocinar", "1 pack"),
                ("Carbón", "1 saco"),
                ("Pan marraqueta", "1 kg"),
                ("Tomates", "1 kg"),
                ("Cerveza", "6 pack")
            ]
        ),
        PresetTemplate(
            id: "desayuno",
            title: "Desayuno semanal",
            symbol: "sun.horizon.fill",
            colorHex: "FF9800",
            description: "Esenciales para comenzar cada mañana.",
            items: [
                ("Leche semi", "2 lt"),
                ("Huevos", "12 un"),
                ("Pan marraqueta", "1 kg"),
                ("Mantequilla", "1 un"),
                ("Queso laminado", "200 g"),
                ("Jamón de pavo", "200 g"),
                ("Café grano", "1 frasco")
            ]
        ),
        PresetTemplate(
            id: "limpieza",
            title: "Limpieza del hogar",
            symbol: "sparkles",
            colorHex: "00BCD4",
            description: "Detergente, lavaloza y artículos de aseo.",
            items: [
                ("Detergente", "3 lt"),
                ("Lavavajillas", "750 ml"),
                ("Papel higiénico", "12 rollos"),
                ("Papel de cocina", "3 rollos"),
                ("Limpiasuelo", "1 lt"),
                ("Toallas desinfectante", "1 pack")
            ]
        ),
        PresetTemplate(
            id: "despensa",
            title: "Despensa básica",
            symbol: "shippingbox.fill",
            colorHex: "795548",
            description: "Arroz, fideos, aceite y conservas esenciales.",
            items: [
                ("Arroz", "2 kg"),
                ("Fideo", "3 paquetes"),
                ("Aceite girasol", "1 lt"),
                ("Salsa de tomate", "3 cajitas"),
                ("Atún en aceite", "4 latas"),
                ("Sal fina", "1 kg")
            ]
        )
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    templateCard(fullCatalogTemplate)
                    ForEach(templates) { template in
                        templateCard(template)
                    }
                }
                .padding(16)
            }
            .background(Color.appBackground)
            .navigationTitle("Plantillas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(Color.appTextSecondary)
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .alert(
            "No se pudo aplicar la plantilla",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Los productos que ya estaban en la lista se omitieron.")
        }
    }

    private func templateCard(_ template: PresetTemplate) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // `ViewThatFits` medía la descripción en una sola línea y caía al
            // apilado en dos de cada tres tarjetas: la insignia quedaba arriba
            // en unas y al lado en otras. Se decide por tamaño de texto.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) { templateHeaderContent(template) }
            } else {
                HStack(alignment: .top, spacing: 12) { templateHeaderContent(template) }
            }

            Divider()

            if template.isSummarized {
                Label(
                    summarizedTemplateLabel(for: template),
                    systemImage: "square.stack.3d.up.fill"
                )
                .font(.caption)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(template.items, id: \.name) { item in
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(item.quantity)
                                    .font(.caption)
                                    .foregroundStyle(Color.appTextSecondary)
                            }
                            .padding(.leading, 24)
                        } else {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(Theme.accentInteractive)
                                    .font(.caption)
                                Text(item.name)
                                    .font(.subheadline)
                                Spacer()
                                Text(item.quantity)
                                    .font(.caption)
                                    .foregroundStyle(Color.appTextSecondary)
                            }
                        }
                    }
                }
            }

            Button {
                applyTemplate(template)
            } label: {
                Label(
                    "Añadir estos \(SpanishPluralization.count(template.items.count, singular: "producto", plural: "productos"))",
                    systemImage: "plus.app.fill"
                )
                    .font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.accentYellow)
                    .foregroundStyle(Theme.onAccent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(16)
        .background(Color.appCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
        .compositingGroup()
        .shadow(color: .black.opacity(0.04), radius: 6, x: 0, y: 3)
    }

    @ViewBuilder
    private func templateHeaderContent(_ template: PresetTemplate) -> some View {
        ListBadgeView(
            symbol: template.symbol,
            color: Color(hex: template.colorHex),
            size: 48,
            iconSize: 22,
            cornerRadius: 14
        )

        VStack(alignment: .leading, spacing: 2) {
            Text(template.title)
                .font(Theme.headlineDynamic)
                .foregroundStyle(Color.appTextPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(template.description)
                .font(Theme.captionDynamic)
                .foregroundStyle(Color.appTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .layoutPriority(1)
    }

    private func summarizedTemplateLabel(for template: PresetTemplate) -> String {
        "\(SpanishPluralization.count(template.items.count, singular: "producto", plural: "productos")) — los que ya tengas pendientes se omiten."
    }

    private func applyTemplate(_ template: PresetTemplate) {
        var itemsWithNewEntries = allItems
        var addedCount = 0
        var reactivatedCount = 0
        var existingChanges: [ReAddPolicy.Change] = []

        // Índice por nombre normalizado armado una sola vez: recorrer la lista
        // completa por cada producto hacía la plantilla de 355 productos O(n·m).
        var existingByName: [String: [ShoppingItem]] = [:]
        for existingItem in allItems {
            existingByName[ProductNameNormalizer.normalize(existingItem.name), default: []].append(existingItem)
        }
        // Se calcula en línea y no en una func anidada: el compilador de
        // Xcode 26.2 (Swift 6.2) no infiere MainActor para la func local y el
        // archive de release murió con «sending 'category' risks causing
        // data races» al pasar el @Model al ViewModel.
        var nextOrders: [String: Int] = [:]
        let explicitStore = viewModel.selectedStore

        for item in template.items {
            let normalizedName = ProductNameNormalizer.normalize(item.name)
            let store = explicitStore ?? SuggestedProducts.suggestedStore(for: item.name)

            if let existing = ReAddPolicy.existing(
                named: item.name,
                store: store,
                isStoreExplicit: explicitStore != nil,
                in: existingByName[normalizedName] ?? []
            ) {
                // Pendiente: la persona no escribió esta cantidad, así que se
                // omite sin tocar la suya.
                guard existing.status != .pending else { continue }
                let typedQuantity = existing.quantity
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty ? item.quantity : ""
                let change = ReAddPolicy.apply(to: existing, typedQuantity: typedQuantity)
                existingChanges.append(change)
                reactivatedCount += 1
                continue
            }

            let category = SuggestedProducts.suggestedCategory(for: item.name, in: categories)
                ?? categories.first { $0.name == "Varios" }
                ?? Category.fallback
            let sortOrder = nextOrders[category.name] ?? viewModel.nextSortOrder(for: category, in: allItems)
            nextOrders[category.name] = sortOrder + 1

            let newItem = ShoppingItem(
                name: item.name,
                listID: activeList?.id,
                quantity: item.quantity,
                category: category,
                sortOrder: sortOrder,
                store: store
            )
            modelContext.insert(newItem)
            itemsWithNewEntries.append(newItem)
            existingByName[normalizedName, default: []].append(newItem)
            addedCount += 1
        }
        guard addedCount + reactivatedCount > 0 else {
            errorMessage = "Todos los productos de esta plantilla ya están pendientes en tu lista."
            return
        }
        if let activeList {
            ShoppingListLifecycleService.updateActiveListCounters(activeList, items: itemsWithNewEntries)
        }
        do {
            // No `importItems`: si la plantilla solo reactiva productos el
            // array de altas está vacío y no guardaba nada.
            try ShoppingPersistenceCoordinator(context: modelContext).commit()
            HapticFeedback.success()
            dismiss()
            onFinished()
        } catch {
            for change in existingChanges {
                change.revert()
            }
            if let activeList {
                ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems)
            }
            errorMessage = error.localizedDescription
        }
    }
}
