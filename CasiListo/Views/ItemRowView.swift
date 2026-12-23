import SwiftUI

/// Fila individual para un ítem de compra.
/// El checkbox alterna el estado; tocar el resto de la fila abre la edición.
struct ItemRowView: View {
    let item: ShoppingItem
    var searchText: String = ""
    var showsStore: Bool = true
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onMarkStatus: (ShoppingItemStatus) -> Void
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?

    @ScaledMetric(relativeTo: .body) private var checkboxSize: CGFloat = 26
    @ScaledMetric(relativeTo: .body) private var scaledPaddingVertical: CGFloat = 8
    @ScaledMetric(relativeTo: .body) private var scaledSpacing: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var storeTextSize: CGFloat = 11
    @ScaledMetric(relativeTo: .caption) private var pillPaddingHorizontal: CGFloat = 8
    @ScaledMetric(relativeTo: .caption) private var pillPaddingVertical: CGFloat = 2.5
    @ScaledMetric(relativeTo: .body) private var checkmarkStroke: CGFloat = 2.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        rowLayout
        .padding(.vertical, scaledPaddingVertical)
        .contextMenu {
            Button {
                HapticFeedback.selection()
                onEdit()
            } label: {
                Label("Editar", systemImage: "pencil")
            }

            Button {
                toggleItem()
            } label: {
                Label(
                    item.isPurchased ? "Marcar como pendiente" : "Marcar como comprado",
                    systemImage: item.isPurchased ? "circle" : "checkmark.circle"
                )
            }

            Button {
                markStatus(.skipped)
            } label: {
                Label("Posponer", systemImage: "clock")
            }

            Button {
                markStatus(.unavailable)
            } label: {
                Label("No encontrado", systemImage: "exclamationmark.triangle")
            }

            if onMoveUp != nil || onMoveDown != nil {
                Divider()

                if let onMoveUp {
                    Button {
                        onMoveUp()
                    } label: {
                        Label("Subir", systemImage: "arrow.up")
                    }
                }

                if let onMoveDown {
                    Button {
                        onMoveDown()
                    } label: {
                        Label("Bajar", systemImage: "arrow.down")
                    }
                }
            }

            Divider()

            Button(role: .destructive) {
                HapticFeedback.impact()
                withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                    onDelete()
                }
            } label: {
                Label("Eliminar", systemImage: "trash")
            }
        }
        .accessibilityAction(named: item.isPurchased ? "Marcar pendiente" : "Marcar comprado") {
            toggleItem()
        }
        .accessibilityAction(named: "Editar") {
            HapticFeedback.selection()
            onEdit()
        }
        .accessibilityAction(named: "Posponer") {
            markStatus(.skipped)
        }
        .accessibilityAction(named: "Marcar no encontrado") {
            markStatus(.unavailable)
        }
        .accessibilityAction(named: "Eliminar") {
            HapticFeedback.impact()
            withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                onDelete()
            }
        }
        .animation(Theme.quickAnimation(reduceMotion: reduceMotion), value: item.isPurchased)
    }

    @ViewBuilder
    private var rowLayout: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: scaledSpacing) {
                    checkboxButton
                    editButton
                }

                HStack(spacing: scaledSpacing) {
                    Spacer(minLength: Theme.minimumTouchTarget + scaledSpacing)
                    if let voiceNote = item.voiceNoteFilename {
                        VoiceNotePlayerButton(filename: voiceNote)
                    }
                    moreActionsMenu
                }
            }
        } else {
            HStack(spacing: scaledSpacing) {
                checkboxButton
                editButton

                if let voiceNote = item.voiceNoteFilename {
                    VoiceNotePlayerButton(filename: voiceNote)
                }

                moreActionsMenu
            }
        }
    }

    private var checkboxButton: some View {
        Button {
            toggleItem()
        } label: {
            // El anillo solo pinta su borde: sin contentShape, tocar el hueco
            // central no marca. En AccessibilityXL mide 57 pt de diámetro y en
            // AccessibilityXXXL 73; el marco crece con él (44 de mínimo).
            checkboxView
                .frame(
                    width: max(Theme.minimumTouchTarget, checkboxSize),
                    height: max(Theme.minimumTouchTarget, checkboxSize)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.isPurchased ? "Marcar \(item.name) como pendiente" : "Marcar \(item.name) como comprado")
        .accessibilityValue(item.isPurchased ? "Comprado" : "Pendiente")
        .accessibilityHint("Cambia el estado del producto")
        .accessibilityIdentifier("item-toggle-\(item.id.uuidString)")
    }

    private var editButton: some View {
        Button {
            HapticFeedback.selection()
            onEdit()
        } label: {
            HStack(spacing: scaledSpacing) {
                rowContent
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Toca para editar el producto")
        .accessibilityIdentifier("item-row-\(item.id.uuidString)")
        .layoutPriority(1)
    }

    private var rowContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(highlighting: item.name, query: searchText)
                .font(Theme.bodyDynamic)
                .foregroundStyle(item.isPurchased ? Color.appTextPurchased : Color.appTextPrimary)
                .strikethrough(item.isPurchased, color: Color.appTextPurchased)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .fixedSize(horizontal: false, vertical: true)

            metaChips

            if !item.note.isEmpty {
                Text(item.note)
                    .font(Theme.captionDynamic)
                    .foregroundStyle(Color.appTextSecondary)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var metaChips: some View {
        if showsStore || !item.quantity.isEmpty || item.status == .skipped || item.status == .unavailable {
            ViewThatFits(in: .horizontal) {
                metaChipRow(axis: .horizontal)
                metaChipRow(axis: .vertical)
            }
        }
    }

    private enum MetaChipAxis { case horizontal, vertical }

    @ViewBuilder
    private func metaChipRow(axis: MetaChipAxis) -> some View {
        let layout = axis == .horizontal
            ? AnyLayout(HStackLayout(spacing: 6))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        layout {
            if showsStore {
                Text(item.store.displayName)
                    .font(.system(size: storeTextSize, weight: .medium))
                    .foregroundStyle(item.store.labelColor)
                    .padding(.horizontal, pillPaddingHorizontal)
                    .padding(.vertical, pillPaddingVertical)
                    .background(item.store.color.opacity(0.13))
                    .clipShape(Capsule())
                    .opacity(item.isPurchased ? 0.55 : 1)
                    .accessibilityLabel("Tienda: \(item.store.displayName)")
            }

            if !item.quantity.isEmpty {
                Text(item.quantity)
                    .font(Theme.captionDynamic)
                    .foregroundStyle(item.isPurchased ? Color.appTextPurchased : Color.appTextSecondary)
                    .padding(.horizontal, pillPaddingHorizontal)
                    .padding(.vertical, pillPaddingVertical)
                    .background(Color.appTextSecondary.opacity(0.08))
                    .clipShape(Capsule())
                    .accessibilityLabel("Cantidad \(item.quantity)")
            }

            if item.status == .skipped || item.status == .unavailable {
                Label(item.status.rawValue, systemImage: item.status == .skipped ? "clock" : "exclamationmark.triangle")
                    .font(Theme.captionDynamic)
                    .foregroundStyle(item.status == .skipped ? Theme.statusSkipped : Theme.statusUnavailable)
                    .labelStyle(.titleAndIcon)
                    .padding(.horizontal, pillPaddingHorizontal)
                    .padding(.vertical, pillPaddingVertical)
                    .background((item.status == .skipped ? Theme.statusSkipped : Theme.statusUnavailable).opacity(0.10))
                    .clipShape(Capsule())
            }
        }
    }

    /// "Posponer" y "No encontrado" solo vivían en el menú contextual
    /// (pulsación larga): dos de los cuatro estados del producto sin ninguna
    /// pista visual de que existieran. Este botón repite las mismas acciones,
    /// siempre visible, sin tocar los swipe actions existentes.
    private var moreActionsMenu: some View {
        Menu {
            Button {
                HapticFeedback.selection()
                onEdit()
            } label: {
                Label("Editar", systemImage: "pencil")
            }
            Button {
                markStatus(.skipped)
            } label: {
                Label("Posponer", systemImage: "clock")
            }
            Button {
                markStatus(.unavailable)
            } label: {
                Label("No encontrado", systemImage: "exclamationmark.triangle")
            }
            Divider()
            Button(role: .destructive) {
                HapticFeedback.impact()
                withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                    onDelete()
                }
            } label: {
                Label("Eliminar", systemImage: "trash")
            }
        } label: {
            // Sin círculo: con 29 filas por categoría, 29 anillos idénticos
            // eran el elemento más repetido de la pantalla. El glifo queda en
            // tinta tenue (5,1:1 sobre tarjeta) y el blanco de 44 pt se mantiene.
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.appTextSecondary)
                .frame(width: Theme.minimumTouchTarget, height: Theme.minimumTouchTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Más acciones para \(item.name)")
        .accessibilityIdentifier("item-menu-\(item.id.uuidString)")
    }

    /// El verbo de la app es «marcar»: el círculo se rellena y el visto se
    /// dibuja un instante después, como un visto con lápiz. Al desmarcar se
    /// borra en el mismo trazo. Con Reduce Motion el estado cambia sin viaje.
    private var checkboxView: some View {
        ZStack {
            Circle()
                .strokeBorder(
                    item.isPurchased ? Theme.accentYellow : Color.appTextSecondary.opacity(0.85),
                    lineWidth: 1.8
                )

            Circle()
                .fill(Theme.accentYellow)
                .scaleEffect(item.isPurchased ? 1 : 0.3)
                .opacity(item.isPurchased ? 1 : 0)
                .animation(Theme.tickAnimation(reduceMotion: reduceMotion), value: item.isPurchased)

            CheckmarkShape()
                .trim(from: 0, to: item.isPurchased ? 1 : 0)
                .stroke(
                    Theme.onAccent,
                    style: StrokeStyle(lineWidth: checkmarkStroke, lineCap: .round, lineJoin: .round)
                )
                .padding(checkboxSize * 0.27)
                .animation(
                    Theme.tickAnimation(reduceMotion: reduceMotion).map { item.isPurchased ? $0.delay(0.06) : $0 },
                    value: item.isPurchased
                )
        }
        .frame(width: checkboxSize, height: checkboxSize)
    }

    private var accessibilityLabel: String {
        var parts = [item.name, "en \(item.store.displayName)"]
        if !item.quantity.isEmpty {
            parts.append(item.quantity)
        }
        if item.status == .skipped || item.status == .unavailable {
            parts.append(item.status.rawValue)
        }
        if !item.note.isEmpty {
            parts.append(item.note)
        }
        return parts.joined(separator: ", ")
    }

    private func toggleItem() {
        HapticFeedback.selection()
        withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
            onToggle()
        }
    }

    private func markStatus(_ status: ShoppingItemStatus) {
        HapticFeedback.selection()
        withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
            onMarkStatus(status)
        }
    }
}

// MARK: - Text Highlighting Extension
private extension Text {
    init(highlighting text: String, query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedQuery = ProductNameNormalizer.normalize(query)
        guard !normalizedQuery.isEmpty, ProductNameNormalizer.contains(text, query: query) else {
            self.init(text)
            return
        }
        let queryForRange = text.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            ? trimmed
            : normalizedQuery
        guard let range = text.range(of: queryForRange, options: [.caseInsensitive, .diacriticInsensitive]) else {
            self.init(text)
            return
        }
        var attributed = AttributedString(text)
        if let attrRange = attributed.range(of: String(text[range]), options: [.caseInsensitive, .diacriticInsensitive]) {
            attributed[attrRange].backgroundColor = Theme.accentYellow.opacity(0.35)
            attributed[attrRange].inlinePresentationIntent = .stronglyEmphasized
        }
        self.init(attributed)
    }
}
