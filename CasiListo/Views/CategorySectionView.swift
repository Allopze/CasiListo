import SwiftUI

/// Sección de la lista agrupada por categoría.
/// La cabecera y sus ítems forman una única tarjeta continua: la cabecera
/// redondea las esquinas superiores y la última fila las inferiores.
struct CategorySectionView: View {
    let category: Category
    let items: [ShoppingItem]
    var searchText: String = ""
    var showsStore: Bool = true
    let isCollapsed: Bool
    let onToggleCollapse: () -> Void
    let onTogglePurchased: (ShoppingItem) -> Void
    let onEdit: (ShoppingItem) -> Void
    let onDelete: (ShoppingItem) -> Void
    let onMarkStatus: (ShoppingItem, ShoppingItemStatus) -> Void
    /// Mueve el ítem dentro de la categoría (-1 sube, +1 baja); nil deshabilita.
    var onMove: ((ShoppingItem, Int) -> Void)?

    // Constantes a propósito: con texto de accesibilidad los márgenes
    // escalados dejaban ~100 de 402 pt al nombre de la categoría; «Vinos» se
    // partía en «Vi-nos» y «Lácteos y huevos» ocupaba cinco líneas, sin dejar
    // ver ningún producto de esa categoría.
    private let cardPadding = Theme.cardPadding
    private let headerPaddingVertical: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var listRowInsetVertical: CGFloat = 2
    @ScaledMetric(relativeTo: .body) private var lastRowBottomInset: CGFloat = 8
    private let hStackSpacing: CGFloat = 12
    @ScaledMetric(relativeTo: .body) private var sfSymbolSize: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var imageWidth: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var countPaddingHorizontal: CGFloat = 9
    @ScaledMetric(relativeTo: .caption) private var countPaddingVertical: CGFloat = 3
    @ScaledMetric(relativeTo: .body) private var chevronSize: CGFloat = 13
    @ScaledMetric(relativeTo: .body) private var cornerRadius: CGFloat = Theme.cornerRadius
    @ScaledMetric(relativeTo: .body) private var headerMinimumHeight: CGFloat = 56

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section {
            sectionHeader
                .id("category-header-\(category.name)")
                .listRowInsets(.init(top: 0, leading: 0, bottom: 0, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)

            if !isCollapsed {
                ForEach(items, id: \.id) { item in
                    let isLast = item.id == items.last?.id

                    ItemRowView(
                        item: item,
                        searchText: searchText,
                        showsStore: showsStore,
                        onToggle: {
                            onTogglePurchased(item)
                        },
                        onEdit: {
                            onEdit(item)
                        },
                        onDelete: {
                            onDelete(item)
                        },
                        onMarkStatus: { status in
                            onMarkStatus(item, status)
                        },
                        onMoveUp: (onMove != nil && item.id != items.first?.id)
                            ? { onMove?(item, -1) } : nil,
                        onMoveDown: (onMove != nil && !isLast)
                            ? { onMove?(item, 1) } : nil
                    )
                    .id("item-row-\(item.id)")
                    .listRowInsets(.init(
                        top: listRowInsetVertical,
                        leading: cardPadding * 2,
                        bottom: isLast ? lastRowBottomInset : listRowInsetVertical,
                        trailing: cardPadding * 2
                    ))
                    .listRowSeparator(isLast ? .hidden : .visible, edges: .bottom)
                    .listRowSeparatorTint(Color.appSeparator)
                    .listRowBackground(rowBackground(isLast: isLast))
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            HapticFeedback.impact()
                            withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                                onDelete(item)
                            }
                        } label: {
                            Label("Eliminar", systemImage: "trash")
                        }

                        Button {
                            HapticFeedback.selection()
                            onEdit(item)
                        } label: {
                            Label("Editar", systemImage: "pencil")
                        }
                        .tint(Theme.swipeEditFill)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            HapticFeedback.selection()
                            withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                                onTogglePurchased(item)
                            }
                        } label: {
                            Label(
                                item.isPurchased ? "Pendiente" : "Comprado",
                                systemImage: item.isPurchased ? "circle" : "checkmark.circle.fill"
                            )
                        }
                        // `.green` del sistema medía 2,22:1 sobre tarjeta
                        // blanca —bajo el 3:1 que WCAG exige a un elemento
                        // gráfico (CASI-015).
                        .tint(Theme.statusPurchasedFill)
                    }
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                }
            }
        }
    }

    /// Fondo blanco de fila que continúa la tarjeta de la cabecera.
    private func rowBackground(isLast: Bool) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: 0,
            bottomLeadingRadius: isLast ? cornerRadius : 0,
            bottomTrailingRadius: isLast ? cornerRadius : 0,
            topTrailingRadius: 0,
            style: .continuous
        )
        .fill(Color.appCardBackground)
        .padding(.horizontal, cardPadding)
    }

    private var sectionHeader: some View {
        Button {
            HapticFeedback.selection()
            withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                onToggleCollapse()
            }
        } label: {
            ViewThatFits(in: .horizontal) {
                sectionHeaderContent(axis: .horizontal)
                sectionHeaderContent(axis: .vertical)
            }
            .textCase(nil)
            .padding(.vertical, headerPaddingVertical)
            .padding(.horizontal, cardPadding)
            .frame(maxWidth: .infinity, minHeight: headerMinimumHeight, alignment: .leading)
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: cornerRadius,
                    bottomLeadingRadius: isCollapsed ? cornerRadius : 0,
                    bottomTrailingRadius: isCollapsed ? cornerRadius : 0,
                    topTrailingRadius: cornerRadius,
                    style: .continuous
                )
                .fill(Color.appCardBackground)
            }
            .padding(.horizontal, cardPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel({
            var label = "\(category.displayName), "
                + SpanishPluralization.count(pendingCount, singular: "pendiente", plural: "pendientes")
            if purchasedCount > 0 {
                label += ", " + SpanishPluralization.count(purchasedCount, singular: "comprado", plural: "comprados")
            }
            return label
        }())
        .accessibilityValue(isCollapsed ? "Colapsada" : "Expandida")
        .accessibilityHint(isCollapsed ? "Toca para expandir la categoría" : "Toca para colapsar la categoría")
        .accessibilityIdentifier("category-section-\(category.name)")
    }

    private enum HeaderAxis { case horizontal, vertical }

    @ViewBuilder
    private func sectionHeaderContent(axis: HeaderAxis) -> some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: hStackSpacing))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        layout {
            HStack(spacing: hStackSpacing) {
                Image(systemName: category.sfSymbol)
                    .font(.system(size: sfSymbolSize, weight: .semibold))
                    .foregroundStyle(categoryIcon)
                    .frame(width: imageWidth, height: imageWidth)
                    .background(categoryAccent.opacity(Category.badgeBackgroundOpacity))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                Text(category.displayName)
                    .font(Theme.bodyBoldDynamic)
                    .foregroundStyle(Color.appTextPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
            }

            if axis == .horizontal { Spacer(minLength: 0) }

            HStack(spacing: hStackSpacing) {
                categoryBadge
                Image(systemName: "chevron.down")
                    .font(.system(size: chevronSize, weight: .semibold))
                    .foregroundStyle(Color.appTextSecondary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 180))
                    .animation(Theme.quickAnimation(reduceMotion: reduceMotion), value: isCollapsed)
            }
        }
    }

    private var pendingCount: Int { items.filter { !$0.isPurchased }.count }
    private var purchasedCount: Int { items.filter { $0.isPurchased }.count }
    private var categoryAccent: Color { Category.accentColor(for: category) }
    private var categoryIcon: Color { Category.iconColor(for: category) }

    /// Recuento discreto: texto secundario para pendientes; verde solo cuando
    /// la categoría está completa (estado con significado real).
    @ViewBuilder
    private var categoryBadge: some View {
        if pendingCount == 0 {
            // Amarillo con tinta oscura, como el visto de cada fila: el verde
            // era un tercer color para «comprado» que no aparecía en ningún
            // otro lado de la lista.
            Label("\(purchasedCount)", systemImage: "checkmark")
                .font(Theme.captionDynamic.weight(.bold))
                .foregroundStyle(Theme.onAccent)
                .monospacedDigit()
                .padding(.horizontal, countPaddingHorizontal)
                .padding(.vertical, countPaddingVertical)
                .background(Theme.accentYellow)
                .clipShape(Capsule())
        } else if purchasedCount > 0 {
            Text("\(purchasedCount) de \(items.count)")
                .font(Theme.captionDynamic)
                .foregroundStyle(Color.appTextSecondary)
                .monospacedDigit()
        } else {
            Text("\(pendingCount)")
                .font(Theme.captionDynamic)
                .foregroundStyle(Color.appTextSecondary)
                .monospacedDigit()
        }
    }
}
