import Foundation

// Esta carpeta compila en la app Y en el widget (las dos la declaran en
// `fileSystemSynchronizedGroups`). Es el único código que comparten: antes
// el contrato del App Group eran tres constantes y dos tipos duplicados a
// mano en cada lado, y un typo en cualquiera de las copias dejaba un widget
// plausible en «0 pendientes» sin ningún error visible.
//
// Lo que sigue sin poder compartirse son los dos `.entitlements`: el ID del
// grupo también vive ahí y tiene que coincidir con `WidgetContract.appGroupID`.

/// Nombres que la app y el widget tienen que acordar para hablarse.
nonisolated enum WidgetContract {
    static let appGroupID = "group.com.allopze.CasiListo"
    static let widgetKind = "CasiListoWidget"
    /// Clave del snapshot publicado por la app en los defaults del grupo.
    static let snapshotKey = "widgetSnapshot"
    /// Clave de la cola de productos marcados como comprados desde el
    /// widget, pendientes de que la app los persista.
    static let pendingPurchasesKey = "pendingWidgetPurchases"
    /// Tombstones de acciones confirmadas. Se mantiene separado de la cola para
    /// que un `acknowledge` no reemplace una escritura concurrente del widget.
    static let acknowledgedPurchasesKey = "acknowledgedWidgetPurchases"

    static var groupDefaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }
}

/// Producto pendiente tal como lo ve el widget: identificador estable para
/// poder marcarlo desde ahí, y el nombre para mostrarlo.
nonisolated struct WidgetItemSnapshot: Codable, Hashable, Sendable, Identifiable {
    let id: UUID
    let name: String
}

/// Lo que la app publica y el widget lee. Serializado como JSON en los
/// defaults del grupo: el contrato entre procesos son estos nombres de campo.
nonisolated struct WidgetSnapshot: Codable, Hashable, Sendable {
    nonisolated enum PublicationState: String, Codable, Hashable, Sendable {
        case unpublished
        case empty
        case hasContent
    }

    var pendingCount: Int
    var purchasedCount: Int
    /// Primeros cinco pendientes, en orden estable.
    var topItems: [WidgetItemSnapshot]
    var updatedAt: Date
    var publicationState: PublicationState

    init(
        pendingCount: Int,
        purchasedCount: Int,
        topItems: [WidgetItemSnapshot],
        updatedAt: Date,
        publicationState: PublicationState = .unpublished
    ) {
        self.pendingCount = pendingCount
        self.purchasedCount = purchasedCount
        self.topItems = topItems
        self.updatedAt = updatedAt
        self.publicationState = publicationState
    }

    static let empty = WidgetSnapshot(
        pendingCount: 0,
        purchasedCount: 0,
        topItems: [],
        updatedAt: .distantPast,
        publicationState: .unpublished
    )

    private enum CodingKeys: String, CodingKey {
        case pendingCount, purchasedCount, topItems, updatedAt, publicationState
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pendingCount = try container.decode(Int.self, forKey: .pendingCount)
        purchasedCount = try container.decode(Int.self, forKey: .purchasedCount)
        topItems = try container.decode([WidgetItemSnapshot].self, forKey: .topItems)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        if let decodedState = try container.decodeIfPresent(PublicationState.self, forKey: .publicationState) {
            publicationState = decodedState
        } else {
            // Un snapshot antiguo que sí llegó a escribirse representa una
            // publicación real aunque estuviera vacío. `.unpublished` queda
            // reservado para la ausencia total de datos en App Group.
            publicationState = pendingCount > 0 || purchasedCount > 0 || !topItems.isEmpty ? .hasContent : .empty
        }
    }

    /// Sin nada pendiente ni comprado no hay nada útil que mostrar. La señal es
    /// el contenido, no la fecha: la app publica un snapshot real en todo
    /// arranque, incluido el primero, así que `updatedAt` nunca distinguía
    /// «recién instalada» de «lista vacía».
    var isPlaceholder: Bool { publicationState == .unpublished }
    var isEmpty: Bool { publicationState == .empty }

    static func read(from defaults: UserDefaults? = WidgetContract.groupDefaults) -> WidgetSnapshot {
        guard let defaults,
              let data = defaults.data(forKey: WidgetContract.snapshotKey),
              let decoded = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
        else { return .empty }
        return decoded
    }

    func write(to defaults: UserDefaults? = WidgetContract.groupDefaults) {
        guard let defaults, let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: WidgetContract.snapshotKey)
    }

    /// Versión optimista del snapshot tras marcar un producto desde el widget:
    /// desaparece de la lista y los contadores se mueven, sin esperar a que la
    /// app lo persista. Si el producto no está entre los publicados —ya lo
    /// marcó la app, o el snapshot cambió— no se toca nada.
    func markingPurchased(itemID: UUID) -> WidgetSnapshot {
        guard topItems.contains(where: { $0.id == itemID }) else { return self }
        var updated = self
        updated.topItems.removeAll { $0.id == itemID }
        updated.pendingCount = max(0, pendingCount - 1)
        updated.purchasedCount += 1
        updated.updatedAt = .now
        updated.publicationState = .hasContent
        return updated
    }
}

/// Cola de acciones marcadas como compradas desde el widget.
///
/// El widget no abre la base de datos (presupuesto de memoria de WidgetKit y
/// una sola fuente de verdad), así que no puede persistir el cambio: deja la
/// acción aquí, actualiza el snapshot de forma optimista, y la app la aplica en
/// SwiftData la próxima vez que pasa a primer plano. Si para entonces el
/// producto ya no existe o ya estaba comprado, la acción se descarta
/// explícitamente.
///
/// Cada acción se guarda como `<uuid del producto>#<uuid de la acción>`: con
/// solo el UUID del producto, la lápida de una compra confirmada impedía para
/// siempre volver a marcar ese producto desde el widget. Se sigue leyendo el
/// formato viejo (UUID pelado) para no perder acciones encoladas al actualizar.
nonisolated enum WidgetActionQueue {
    /// UUID del producto de una entrada válida, en formato nuevo o viejo.
    /// `nil` si la entrada está malformada.
    private static func productID(from raw: String) -> UUID? {
        let parts = raw.split(separator: "#", omittingEmptySubsequences: false)
        if parts.count == 2 {
            guard let productID = UUID(uuidString: String(parts[0])),
                  UUID(uuidString: String(parts[1])) != nil
            else { return nil }
            return productID
        }
        guard parts.count == 1 else { return nil }
        return UUID(uuidString: raw)
    }

    static func enqueue(itemID: UUID, in defaults: UserDefaults? = WidgetContract.groupDefaults) {
        guard let defaults else { return }
        var pending = defaults.stringArray(forKey: WidgetContract.pendingPurchasesKey) ?? []
        let acknowledged = Set(defaults.stringArray(forKey: WidgetContract.acknowledgedPurchasesKey) ?? [])
        // No reescribir la clave de tombstones aquí: hacerlo permitiría que un
        // `enqueue` concurrente restaurara una lectura antigua y deshiciera un
        // `acknowledge`. Las lápidas son de acciones concretas: una lápida
        // vieja del producto no anula una acción nueva del mismo producto.
        pending.removeAll { acknowledged.contains($0) }
        guard !pending.contains(where: { productID(from: $0) == itemID }) else { return }
        pending.append("\(itemID.uuidString)#\(UUID().uuidString)")
        defaults.set(pending, forKey: WidgetContract.pendingPurchasesKey)
    }

    /// Lee la cola sin eliminarla. La confirmación ocurre únicamente después
    /// de que SwiftData confirma el cambio.
    static func peek(from defaults: UserDefaults? = WidgetContract.groupDefaults) -> [UUID] {
        guard let defaults else { return [] }
        let acknowledged = Set(defaults.stringArray(forKey: WidgetContract.acknowledgedPurchasesKey) ?? [])
        var seen = Set<UUID>()
        var result: [UUID] = []
        for raw in defaults.stringArray(forKey: WidgetContract.pendingPurchasesKey) ?? [] {
            guard !acknowledged.contains(raw),
                  let id = productID(from: raw),
                  seen.insert(id).inserted
            else { continue }
            result.append(id)
        }
        return result
    }

    static func acknowledge(ids: [UUID], in defaults: UserDefaults? = WidgetContract.groupDefaults) {
        guard let defaults else { return }
        // No reemplazar la matriz pendiente: el widget puede añadir otra acción
        // entre la lectura y el commit. Las lápidas son de la acción concreta y
        // se aplican al leer, así que esta confirmación es idempotente sin
        // perder esa escritura.
        let acknowledgedProductIDs = Set(ids)
        let pending = defaults.stringArray(forKey: WidgetContract.pendingPurchasesKey) ?? []
        let actionKeys = pending.filter { raw in
            guard let productID = productID(from: raw) else { return false }
            return acknowledgedProductIDs.contains(productID)
        }
        guard !actionKeys.isEmpty else { return }
        var acknowledged = Set(defaults.stringArray(forKey: WidgetContract.acknowledgedPurchasesKey) ?? [])
        acknowledged.formUnion(actionKeys)
        defaults.set(Array(acknowledged), forKey: WidgetContract.acknowledgedPurchasesKey)
    }

    static func discardMalformed(from defaults: UserDefaults? = WidgetContract.groupDefaults) {
        guard let defaults else { return }
        let valid = (defaults.stringArray(forKey: WidgetContract.pendingPurchasesKey) ?? [])
            .filter { productID(from: $0) != nil }
        if valid.isEmpty {
            defaults.removeObject(forKey: WidgetContract.pendingPurchasesKey)
        } else {
            defaults.set(valid, forKey: WidgetContract.pendingPurchasesKey)
        }
    }

    static func clear(from defaults: UserDefaults? = WidgetContract.groupDefaults) {
        defaults?.removeObject(forKey: WidgetContract.pendingPurchasesKey)
        defaults?.removeObject(forKey: WidgetContract.acknowledgedPurchasesKey)
    }

    @available(*, deprecated, message: "Use peek y acknowledge después del commit")
    static func drain(from defaults: UserDefaults? = WidgetContract.groupDefaults) -> [UUID] {
        let pending = peek(from: defaults)
        acknowledge(ids: pending, in: defaults)
        return pending
    }
}
