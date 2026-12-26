import SwiftUI
import SwiftData

/// Modal para importar listas masivas de texto (WhatsApp, Notas, Mensajes).
struct TextImporterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let activeList: ShoppingList?
    let allItems: [ShoppingItem]
    let categories: [Category]
    let viewModel: ShoppingListViewModel
    let onFinished: () -> Void

    @State private var rawText: String = ""
    @State private var parsedItems: [ParsedRow] = []
    @State private var isPreviewing: Bool = false
    @State private var errorMessage: String?

    struct ParsedRow: Identifiable {
        enum ExistingMatch {
            case new
            case reactivates(ShoppingItem)
            case quantityChanged(ShoppingItem, previousQuantity: String)
            case alreadyPending
            case repeatedInText

            var isEnabled: Bool {
                switch self {
                case .new, .reactivates, .quantityChanged:
                    return true
                case .alreadyPending, .repeatedInText:
                    return false
                }
            }
        }

        let id = UUID()
        var name: String
        var quantity: String
        var note: String
        var category: Category
        var store: Store
        var isSelected: Bool = true
        var isPurchasedInText: Bool = false
        var match: ExistingMatch = .new

        var isEnabled: Bool { match.isEnabled }

        var statusText: String? {
            switch match {
            case .new:
                return nil
            case .reactivates:
                return "Vuelve a pendiente"
            case .quantityChanged(_, let previousQuantity):
                if previousQuantity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return "Añade la cantidad: \(quantity)"
                }
                return "Cambia la cantidad de \(previousQuantity) a \(quantity)"
            case .alreadyPending:
                return "Ya está en tu lista"
            case .repeatedInText:
                return "Repetido en el texto"
            }
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !isPreviewing {
                    textInputView
                } else {
                    parsedPreviewView
                }
            }
            .background(Color.appBackground)
            // «Importar desde texto» no cabe entre «Cancelar» y «Procesar»: se truncaba.
            .navigationTitle(isPreviewing ? "Confirmar productos" : "Importar texto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(Color.appTextSecondary)
                }

                ToolbarItem(placement: .confirmationAction) {
                    if isPreviewing {
                        Button("Agregar (\(selectedCount))") {
                            importSelectedItems()
                        }
                        .fontWeight(.semibold)
                        .disabled(selectedCount == 0)
                    } else {
                        Button("Procesar") {
                            parseText()
                        }
                        .fontWeight(.semibold)
                        .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .alert(
            "No se pudieron importar los productos",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Inténtalo nuevamente.")
        }
    }

    private var textInputView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pega el texto de WhatsApp, Notas o un mensaje. Cada línea se convertirá en un producto.")
                .font(.caption)
                .foregroundStyle(Color.appTextSecondary)
                .padding(.horizontal, 16)
                .padding(.top, 16)

            // TextEditor no admite placeholder: sin esto el área queda como un
            // rectángulo blanco enorme y vacío, sin indicar qué hacer con él.
            TextEditor(text: $rawText)
                .padding(12)
                .background(Color.appCardBackground)
                .overlay(alignment: .topLeading) {
                    if rawText.isEmpty {
                        Text("Leche\nPan marraqueta 1 kg\nHuevos x12")
                            .font(Theme.bodyDynamic)
                            .foregroundStyle(Color.appTextSecondary.opacity(0.6))
                            .padding(.horizontal, 17)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.smallCornerRadius, style: .continuous))
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity)

            Button {
                if let clipboard = UIPasteboard.general.string {
                    rawText = clipboard
                    HapticFeedback.selection()
                }
            } label: {
                Label("Pegar del portapapeles", systemImage: "doc.on.clipboard")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.accentYellow)
                    .foregroundStyle(Theme.onAccent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
        }
    }

    private var parsedPreviewView: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(SpanishPluralization.count(parsedItems.count, singular: "producto", plural: "productos")) detectados")
                    .font(.caption.bold())
                    .foregroundStyle(Color.appTextSecondary)
                Spacer()
                Button("Volver a editar") {
                    withAnimation { isPreviewing = false }
                }
                .font(.caption.bold())
                .foregroundStyle(Theme.accentInteractive)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            List {
                ForEach($parsedItems) { $item in
                    HStack(spacing: 12) {
                        Toggle(item.name, isOn: $item.isSelected)
                            .labelsHidden()
                            .tint(Theme.accentInteractive)
                            .disabled(!item.isEnabled)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.body.weight(.medium))
                                .foregroundStyle(Color.appTextPrimary)

                            if !item.note.isEmpty {
                                Text(item.note)
                                    .font(.caption)
                                    .foregroundStyle(Color.appTextSecondary)
                                    .lineLimit(2)
                            }

                            HStack(spacing: 6) {
                                if !item.quantity.isEmpty {
                                    Text(item.quantity)
                                        .font(.caption)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.appSeparator)
                                        .clipShape(Capsule())
                                }

                                Label(item.category.name, systemImage: item.category.sfSymbol)
                                    .font(.caption)
                                    .foregroundStyle(Color.appTextSecondary)

                                if item.isPurchasedInText {
                                    Text("Ya comprado")
                                        .font(.caption)
                                        .foregroundStyle(Color.appTextSecondary)
                                }
                            }

                            // En su propio renglón: junto a la categoría partía
                            // «Lácteos y huevos» en dos líneas.
                            if let statusText = item.statusText {
                                Text(statusText)
                                    .font(.caption)
                                    .foregroundStyle(item.isEnabled ? Color.appTextSecondary : Theme.statusSkipped)
                            }
                        }

                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
        }
    }

    private var selectedCount: Int {
        parsedItems.filter(\.isSelected).count
    }

    private func parseText() {
        let rows = PastedListParser.rows(
            from: rawText,
            categoryNames: categories.map(\.name),
            storeNames: Store.allCases.map(\.rawValue)
        )

        var result: [ParsedRow] = []
        var seenInText = Set<String>()

        for row in rows {
            guard !row.name.isEmpty else { continue }

            let textCategory = row.categoryName.flatMap { name in
                categories.first { $0.name == name }
            }
            let category = textCategory
                ?? SuggestedProducts.suggestedCategory(for: row.name, in: categories)
                ?? categories.first { $0.name == "Varios" }
                ?? Category.fallback
            let parsedStore = row.storeRawValue.flatMap(Store.init(rawValue:))
            let isStoreExplicit = parsedStore != nil || viewModel.selectedStore != nil
            let store = parsedStore ?? viewModel.selectedStore ?? SuggestedProducts.suggestedStore(for: row.name)

            let repeatKey = DuplicatePolicy.key(named: row.name, store: store)
            let isRepeatedInText = !seenInText.insert(repeatKey).inserted

            let match: ParsedRow.ExistingMatch
            if isRepeatedInText {
                match = .repeatedInText
            } else if let existing = ReAddPolicy.existing(
                named: row.name,
                store: store,
                isStoreExplicit: isStoreExplicit,
                in: allItems
            ) {
                switch ReAddPolicy.outcome(for: existing, typedQuantity: row.quantity) {
                case .reactivated:
                    match = .reactivates(existing)
                case .quantityChanged:
                    match = .quantityChanged(existing, previousQuantity: existing.quantity)
                case .unchanged:
                    match = .alreadyPending
                }
            } else {
                match = .new
            }

            result.append(ParsedRow(
                name: row.name,
                quantity: row.quantity,
                note: row.note,
                category: category,
                store: store,
                isSelected: match.isEnabled && !row.isPurchased,
                isPurchasedInText: row.isPurchased,
                match: match
            ))
        }

        parsedItems = result
        withAnimation {
            isPreviewing = true
        }
        HapticFeedback.selection()
    }

    private func importSelectedItems() {
        let selected = parsedItems.filter { $0.isSelected && $0.isEnabled }
        var itemsWithNewEntries = allItems
        var existingChanges: [ReAddPolicy.Change] = []
        for item in selected {
            switch item.match {
            case .new:
                let newItem = ShoppingItem(
                    name: item.name,
                    listID: activeList?.id,
                    quantity: item.quantity,
                    category: item.category,
                    note: item.note,
                    sortOrder: viewModel.nextSortOrder(for: item.category, in: itemsWithNewEntries),
                    store: item.store
                )
                modelContext.insert(newItem)
                itemsWithNewEntries.append(newItem)
                // A diferencia del añadido rápido y del sheet completo, este
                // camino no alimentaba el catálogo (CASI-024): lo importado por
                // texto nunca aparecía como sugerencia después.
                CatalogService.recordAddition(name: item.name, category: item.category, store: item.store, context: modelContext)
            case .reactivates(let existing), .quantityChanged(let existing, _):
                let change = ReAddPolicy.apply(to: existing, typedQuantity: item.quantity)
                existingChanges.append(change)
            case .alreadyPending, .repeatedInText:
                continue
            }
        }
        if let activeList {
            ShoppingListLifecycleService.updateActiveListCounters(activeList, items: itemsWithNewEntries)
        }
        do {
            // No `importItems`: con solo reactivaciones o cambios de cantidad
            // el array de altas está vacío y no guardaba nada.
            try ShoppingPersistenceCoordinator(context: modelContext).commit()
            HapticFeedback.success()
            dismiss()
            onFinished()
        } catch {
            // En orden inverso: «leche» y «leche [Líder]» pueden apuntar a la
            // misma fila, y el primer cambio es el que guarda su valor original.
            for change in existingChanges.reversed() {
                change.revert()
            }
            if let activeList {
                ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems)
            }
            errorMessage = error.localizedDescription
        }
    }
}
