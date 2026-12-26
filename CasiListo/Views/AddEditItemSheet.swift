import SwiftUI
import SwiftData

/// Modal para crear o editar un ítem de la lista de compra.
struct AddEditItemSheet: View {
    enum Mode: Identifiable {
        case add
        case edit(ShoppingItem)

        var id: String {
            switch self {
            case .add: return "add"
            case .edit(let item): return item.id.uuidString
            }
        }
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(VoiceNoteService.self) private var voiceNoteService

    let mode: Mode
    let activeList: ShoppingList?
    let allItems: [ShoppingItem]
    let preselectedStore: Store?
    let initialName: String
    let initialQuantity: String
    let onQuickAddConsumed: () -> Void
    let nextSortOrder: (Category) -> Int
    let checkDuplicate: (String, Store, UUID?) -> ShoppingItem?
    /// Notifica un ítem recién creado para que la lista expanda su categoría
    /// y se desplace hasta él.
    var onItemAdded: ((ShoppingItem) -> Void)?

    @Query(sort: \Category.sortIndex) private var categories: [Category]

    @State private var name: String = ""
    @State private var quantity: String = ""
    @State private var selectedCategory: Category = Category.fallback
    @State private var selectedStore: Store = .jumbo
    @State private var note: String = ""
    @State private var priceText: String = ""
    @State private var showSuggestions: Bool = false
    @State private var voiceNoteFilename: String?
    @State private var initialVoiceNoteFilename: String?
    @State private var recordedVoiceNoteFilenames: Set<String> = []
    @State private var didSave: Bool = false
    @State private var hasExplicitCategorySelection = false
    @State private var saveErrorMessage: String?

    @FocusState private var isNameFocused: Bool

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var isValid: Bool {
        guard !trimmedName.isEmpty else { return false }
        if isEditing {
            return duplicateItem == nil
        }
        return true
    }

    @Query(sort: \ProductCatalogItem.name, order: .forward) private var catalogItems: [ProductCatalogItem]

    private var suggestions: [String] {
        CatalogService.suggestions(for: name, in: catalogItems)
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var excludedDuplicateID: UUID? {
        if case .edit(let item) = mode {
            return item.id
        }
        return nil
    }

    private var duplicateItem: ShoppingItem? {
        checkDuplicate(name, selectedStore, excludedDuplicateID)
    }

    /// En modo alta la tienda es explícita porque la persona la ve y la elige
    /// en el selector; un producto con el mismo nombre y tienda no bloquea el
    /// «Añadir», se reactiva o actualiza al guardar.
    private var addExistingItem: ShoppingItem? {
        guard !isEditing else { return nil }
        return ReAddPolicy.existing(
            named: trimmedName,
            store: selectedStore,
            isStoreExplicit: true,
            in: allItems
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                productSection
                detailsSection
                storeSection
                AddEditVoiceNoteSection(
                    voiceNoteFilename: $voiceNoteFilename,
                    onRecorded: handleRecordedVoiceNote,
                    onRemoved: handleRemovedVoiceNote
                )
                categorySection
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color.appBackground)
            .navigationTitle(isEditing ? "Editar producto" : "Nuevo producto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                        .foregroundStyle(Color.appTextSecondary)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button(isEditing ? "Guardar" : "Añadir") {
                        attemptSave()
                    }
                    .fontWeight(.semibold)
                    .disabled(!isValid)
                }
            }
            .onAppear {
                loadExistingData()
                if case .add = mode {
                    if let store = preselectedStore {
                        selectedStore = store
                    }
                    if !initialName.isEmpty {
                        name = initialName
                        quantity = initialQuantity
                        onQuickAddConsumed()
                        if !hasExplicitCategorySelection,
                           let suggested = SuggestedProducts.suggestedCategory(for: name, in: categories) {
                            selectedCategory = suggested
                        }
                    }
                }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                isNameFocused = true
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onDisappear {
            cleanupTemporaryVoiceNotesIfNeeded()
        }
        .alert(
            "No se pudo guardar el producto",
            isPresented: Binding(get: { saveErrorMessage != nil }, set: { if !$0 { saveErrorMessage = nil } })
        ) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text(saveErrorMessage ?? "Inténtalo nuevamente.")
        }
    }

    private var storeSection: some View {
        Section {
            Picker("Supermercado", selection: $selectedStore) {
                ForEach(Store.allCases) { store in
                    Text(store.displayName).tag(store)
                }
            }
            .pickerStyle(.segmented)
            .listRowInsets(.init(top: 8, leading: 12, bottom: 8, trailing: 12))
        } header: {
            Label("Supermercado", systemImage: "storefront")
        }
    }

    private var productSection: some View {
        Section {
            TextField("Nombre del producto", text: $name)
                .focused($isNameFocused)
                .textInputAutocapitalization(.sentences)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .accessibilityIdentifier("item-name-field")
                .onChange(of: name) { _, newValue in
                    let nextSuggestions = CatalogService.suggestions(for: newValue, in: catalogItems)
                    showSuggestions = !newValue.isEmpty && !nextSuggestions.isEmpty

                    if !hasExplicitCategorySelection,
                       let suggested = SuggestedProducts.suggestedCategory(for: newValue, in: categories) {
                        selectedCategory = suggested
                    }
                }

            if showSuggestions && !suggestions.isEmpty {
                SuggestionsListView(suggestions: suggestions) { suggestion in
                    name = suggestion
                    showSuggestions = false
                    if !hasExplicitCategorySelection,
                       let category = SuggestedProducts.suggestedCategory(for: suggestion, in: categories) {
                        selectedCategory = category
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(Theme.quickAnimation, value: showSuggestions)
                .listRowInsets(.init(top: 8, leading: 12, bottom: 12, trailing: 12))
            }
        } header: {
            Label("Producto", systemImage: "cart.badge.plus")
        } footer: {
            if isEditing, let duplicateItem {
                Text("\"\(duplicateItem.name)\" ya existe en \(selectedStore.displayName). Edita el producto existente o cambia el nombre.")
            } else if let addExistingItem {
                if addExistingItem.status == .pending {
                    Text("“\(addExistingItem.name)” ya está en tu lista. Al añadirlo se actualiza con lo que escribas aquí.")
                } else {
                    Text("“\(addExistingItem.name)” ya está en tu lista como \(addExistingItem.status.rawValue.lowercased()). Al añadirlo vuelve a pendiente.")
                }
            } else {
                Text("Las sugerencias ajustan la categoría automáticamente cuando hay una coincidencia exacta.")
            }
        }
    }

    private var detailsSection: some View {
        Section {
            TextField("Cantidad, ej: 2, 1 kg, 500 g", text: $quantity)
                .textInputAutocapitalization(.never)

            TextField("Precio opcional ($)", text: $priceText)
                .keyboardType(.decimalPad)

            TextField("Nota", text: $note, axis: .vertical)
                .lineLimit(2...4)
        } header: {
            Label("Detalles", systemImage: "text.justify.left")
        }
    }

    private var categorySection: some View {
        Section {
            CategoryPickerView(selectedCategory: Binding(
                get: { selectedCategory },
                set: {
                    selectedCategory = $0
                    hasExplicitCategorySelection = true
                }
            ))
                .listRowInsets(.init(top: 12, leading: 12, bottom: 12, trailing: 12))
                .listRowBackground(Color.clear)
        } header: {
            Label("Categoría", systemImage: selectedCategory.sfSymbol)
        }
    }

    private func loadExistingData() {
        if case .edit(let item) = mode {
            name = item.name
            quantity = item.quantity
            selectedCategory = item.category
            selectedStore = item.store
            note = item.note
            priceText = PriceField.text(for: item.price)
            voiceNoteFilename = item.voiceNoteFilename
            initialVoiceNoteFilename = item.voiceNoteFilename
            hasExplicitCategorySelection = true
        }
    }

    private func attemptSave() {
        do {
            try saveItem()
            didSave = true
            HapticFeedback.success()
            dismiss()
        } catch {
            saveErrorMessage = error.localizedDescription
        }
    }

    private func saveItem() throws {
        guard !trimmedName.isEmpty else { return }
        if isEditing {
            guard duplicateItem == nil else { return }
        }

        let promotedFilename = try voiceNoteService.promoteTemporaryVoiceNoteIfNeeded(voiceNoteFilename)
        let promotedDraft = promotedFilename != voiceNoteFilename

        do {
            switch mode {
            case .add:
                if let existing = ReAddPolicy.existing(
                    named: trimmedName,
                    store: selectedStore,
                    isStoreExplicit: true,
                    in: allItems
                ) {
                    try saveOverExistingItem(existing, promotedFilename: promotedFilename)
                } else {
                    let newItem = ShoppingItem(
                        name: trimmedName,
                        listID: activeList?.id,
                        quantity: quantity.trimmingCharacters(in: .whitespaces),
                        category: selectedCategory,
                        note: note.trimmingCharacters(in: .whitespaces),
                        sortOrder: nextSortOrder(selectedCategory),
                        price: PriceField.value(from: priceText),
                        store: selectedStore,
                        voiceNoteFilename: promotedFilename
                    )
                    modelContext.insert(newItem)
                    if let activeList {
                        ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems + [newItem])
                    }
                    CatalogService.recordAddition(
                        name: trimmedName,
                        category: selectedCategory,
                        store: selectedStore,
                        context: modelContext
                    )
                    try ShoppingPersistenceCoordinator(context: modelContext).saveItem(newItem)
                    onItemAdded?(newItem)
                }

            case .edit(let item):
                let oldFilename = item.voiceNoteFilename
                item.name = trimmedName
                item.quantity = quantity.trimmingCharacters(in: .whitespaces)
                item.category = selectedCategory
                item.store = selectedStore
                item.note = note.trimmingCharacters(in: .whitespaces)
                item.price = PriceField.value(from: priceText)
                item.voiceNoteFilename = promotedFilename
                if let activeList {
                    ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems)
                }
                try ShoppingPersistenceCoordinator(context: modelContext).commit()
                if oldFilename != promotedFilename, let oldFilename {
                    voiceNoteService.deleteVoiceNote(filename: oldFilename)
                }
            }
            voiceNoteFilename = promotedFilename
        } catch {
            if promotedDraft, let promotedFilename {
                voiceNoteService.deleteVoiceNote(filename: promotedFilename)
            }
            throw error
        }
    }

    /// Guarda el modo alta sobre un producto que ya existía en la lista: aplica
    /// la regla de volver a anotar y reemplaza solo lo que la persona llenó.
    /// Si el guardado falla, revierte todos los campos tocados porque
    /// `rollback()` no restaura las instancias `@Model` ya leídas.
    private func saveOverExistingItem(_ item: ShoppingItem, promotedFilename: String?) throws {
        let trimmedQuantity = quantity.trimmingCharacters(in: .whitespaces)
        let trimmedNote = note.trimmingCharacters(in: .whitespaces)
        let trimmedPriceText = priceText.trimmingCharacters(in: .whitespacesAndNewlines)

        let previousNote = item.note
        let previousPrice = item.price
        let previousCategoryRelation = item.categoryRelation
        let previousCategoryRawValue = item.categoryRawValue
        let previousVoiceNoteFilename = item.voiceNoteFilename

        let change = ReAddPolicy.apply(to: item, typedQuantity: trimmedQuantity)
        if !trimmedNote.isEmpty {
            item.note = trimmedNote
        }
        if !trimmedPriceText.isEmpty {
            item.price = PriceField.value(from: trimmedPriceText)
        }
        if hasExplicitCategorySelection {
            item.category = selectedCategory
        }
        if let promotedFilename, promotedFilename != previousVoiceNoteFilename {
            item.voiceNoteFilename = promotedFilename
        }
        if let activeList {
            ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems)
        }

        do {
            try ShoppingPersistenceCoordinator(context: modelContext).commit()
        } catch {
            change.revert()
            item.note = previousNote
            item.price = previousPrice
            item.categoryRelation = previousCategoryRelation
            item.categoryRawValue = previousCategoryRawValue
            item.voiceNoteFilename = previousVoiceNoteFilename
            if let activeList {
                ShoppingListLifecycleService.updateActiveListCounters(activeList, items: allItems)
            }
            throw error
        }

        if let previousVoiceNoteFilename,
           previousVoiceNoteFilename != item.voiceNoteFilename {
            voiceNoteService.deleteVoiceNote(filename: previousVoiceNoteFilename)
        }
        onItemAdded?(item)
    }

    private func handleRecordedVoiceNote(_ filename: String) {
        recordedVoiceNoteFilenames.insert(filename)
    }

    private func handleRemovedVoiceNote(_ filename: String) {
        if recordedVoiceNoteFilenames.contains(filename) {
            voiceNoteService.deleteVoiceNote(filename: filename)
            recordedVoiceNoteFilenames.remove(filename)
        }
    }

    private func cleanupTemporaryVoiceNotesIfNeeded() {
        if didSave {
            for filename in recordedVoiceNoteFilenames where filename != voiceNoteFilename {
                voiceNoteService.deleteVoiceNote(filename: filename)
            }
        } else {
            for filename in recordedVoiceNoteFilenames {
                voiceNoteService.deleteVoiceNote(filename: filename)
            }
            voiceNoteFilename = initialVoiceNoteFilename
        }

        recordedVoiceNoteFilenames.removeAll()
    }
}
