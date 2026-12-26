import SwiftUI

/// Panel que encabeza la lista: cuenta hacia atrás hasta «¡Listo!».
///
/// Antes era una línea de `caption` gris («355 pendientes») y una barra de
/// 5 pt que solo aparecía tras el primer comprado: el dato que la persona
/// busca en el pasillo era el texto más pequeño de la pantalla. Ahora el
/// número de pendientes es el protagonista, la frase sigue la escala de
/// `ListProgress` y, con el último producto, el panel se inunda de amarillo y
/// el CTA de archivar sube a primer plano (DESIGN.md §2).
///
/// Medía 197 pt con 4 productos y solo dejaba ver 2; por eso tiene tres formas:
/// cuenta regresiva de hasta 120 pt, el momento «¡Listo!» como estaba y una
/// franja de ~62 pt mientras se busca o con texto de accesibilidad, donde la
/// lista importa más que el panel.
struct SummaryBarView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let pendingCount: Int
    let purchasedCount: Int
    @Binding var showPurchased: Bool
    var onArchivePurchased: (() -> Void)?
    var isSearching: Bool = false
    var filteredStore: Store?

    @ScaledMetric(relativeTo: .largeTitle) private var numeralSize: CGFloat = 56
    @ScaledMetric(relativeTo: .largeTitle) private var threeDigitNumeralSize: CGFloat = 44
    @ScaledMetric(relativeTo: .largeTitle) private var doneTitleSize: CGFloat = 48
    @ScaledMetric(relativeTo: .largeTitle) private var stripNumeralSize: CGFloat = 28
    @ScaledMetric(relativeTo: .caption) private var progressHeight: CGFloat = 8
    @ScaledMetric(relativeTo: .body) private var panelPadding: CGFloat = 20

    /// Mientras se busca o con texto de accesibilidad manda la lista: el panel
    /// se reduce a una franja.
    private var isCompact: Bool { isSearching || dynamicTypeSize.isAccessibilitySize }

    private var progress: ListProgress {
        ListProgress(pending: pendingCount, purchased: purchasedCount)
    }

    private var isDone: Bool { progress.stage == .done }

    private var pendingNoun: String {
        pendingCount == 1 ? "pendiente" : "pendientes"
    }

    // Con todo en el carro el panel se invierte: amarillo de relleno y tinta
    // oscura (10,7:1). Mientras tanto, carbón con tinta clara.
    private var ground: Color { isDone ? Theme.accentYellow : Theme.panel }
    private var ink: Color { isDone ? Theme.onAccent : Theme.onPanel }
    private var inkSecondary: Color { isDone ? Theme.onAccent : Theme.onPanelSecondary }
    private var track: Color { isDone ? Theme.onAccent.opacity(0.14) : Theme.panelTrack }
    private var fill: Color { isDone ? Theme.onAccent : Theme.accentYellow }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ground, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)
                    .strokeBorder(isDone ? Color.clear : Theme.panelEdge, lineWidth: 1)
            }
            .animation(Theme.panelAnimation(reduceMotion: reduceMotion), value: isDone)
            .onChange(of: isDone) { _, done in
                if done { HapticFeedback.success() }
            }
            .accessibilityElement(children: .contain)
    }

    // MARK: - Formas

    @ViewBuilder
    private var content: some View {
        // El cambio entre panel y franja no se anima: coincide con el teclado.
        if isCompact {
            stripContent
        } else if isDone {
            doneContent
        } else {
            countdownContent
        }
    }

    /// Cuenta regresiva. Los botones redondos viven en la fila del numeral:
    /// caben en su alto, así que marcar el primer producto no hace crecer el
    /// panel ni salta la lista bajo el dedo.
    private var countdownContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text("\(pendingCount)")
                    .font(
                        Theme.displayNumeral(
                            size: pendingCount >= 100 ? threeDigitNumeralSize : numeralSize
                        )
                    )
                    .tracking(-2)
                    .foregroundStyle(Theme.accentYellow)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    // Alto fijo: el panel mide lo mismo con una, dos o tres cifras.
                    .frame(height: numeralSize)
                    .contentTransition(.numericText(value: Double(pendingCount)))
                    .animation(Theme.tickAnimation(reduceMotion: reduceMotion), value: pendingCount)
                    .accessibilityLabel(
                        SpanishPluralization.count(pendingCount, singular: "pendiente", plural: "pendientes")
                    )
                    .accessibilityIdentifier("progress-panel-headline")

                VStack(alignment: .leading, spacing: 2) {
                    Text(pendingNoun)
                        .font(Theme.captionDynamic.weight(.semibold))
                        .foregroundStyle(Theme.onPanelSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityHidden(true)

                    phraseText
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if purchasedCount > 0 {
                    HStack(spacing: 8) {
                        archiveIconButton
                        visibilityButton
                    }
                }
            }

            HStack(spacing: 10) {
                progressBar(height: progressHeight)
                countText
                    .fixedSize()
            }
        }
        .padding(16)
    }

    /// El momento que da nombre a la app: se queda como estaba, con su visto
    /// dibujado y el CTA ancho de archivar.
    private var doneContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                DrawnCheckBadge()
                Text("¡Listo!")
                    .font(Theme.displayNumeral(size: doneTitleSize))
                    .tracking(-1.5)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("¡Listo! No quedan productos pendientes")
            .accessibilityIdentifier("progress-panel-headline")

            progressBar(height: progressHeight)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    phraseText
                    Spacer(minLength: 8)
                    countText
                }
                VStack(alignment: .leading, spacing: 4) {
                    phraseText
                    countText
                }
            }

            if purchasedCount > 0, onArchivePurchased != nil {
                archiveCTA
            }
        }
        .padding(panelPadding)
    }

    /// Franja compacta: buscando con el teclado abierto el panel completo no
    /// dejaba ver ningún resultado, y a tamaños de accesibilidad no cabía ni
    /// el primer producto. Sin botones: ya están en el menú «…» de la barra.
    private var stripContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            stripHeadline
            progressBar(height: 6)

            if isDone && dynamicTypeSize.isAccessibilitySize && !isSearching {
                archiveCTA
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Titulares

    private var stripHeadline: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if isDone {
                Text("¡Listo!")
                    .font(Theme.displayNumeral(size: stripNumeralSize))
                    .tracking(-1)
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityLabel("¡Listo! No quedan productos pendientes")
                    .accessibilityIdentifier("progress-panel-headline")
            } else {
                // El numeral lleva el label completo: VoiceOver y los UI tests
                // leen «355 pendientes» en un solo elemento.
                Text("\(pendingCount)")
                    .font(Theme.displayNumeral(size: stripNumeralSize))
                    .tracking(-1)
                    .foregroundStyle(Theme.accentYellow)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: Double(pendingCount)))
                    .animation(Theme.tickAnimation(reduceMotion: reduceMotion), value: pendingCount)
                    .accessibilityLabel(
                        SpanishPluralization.count(pendingCount, singular: "pendiente", plural: "pendientes")
                    )
                    .accessibilityIdentifier("progress-panel-headline")

                Text(pendingNoun)
                    .font(Theme.captionDynamic.weight(.semibold))
                    .foregroundStyle(ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: 8)

            if !dynamicTypeSize.isAccessibilitySize {
                countText
                    .fixedSize()
            }
        }
    }

    // MARK: - Progreso

    private func progressBar(height: CGFloat) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track)
                Capsule()
                    .fill(fill)
                    .frame(width: progress.fraction > 0 ? max(height, proxy.size.width * progress.fraction) : 0)
            }
        }
        .frame(height: height)
        .animation(Theme.panelAnimation(reduceMotion: reduceMotion), value: progress.fraction)
        .accessibilityElement()
        .accessibilityLabel("Progreso de la compra")
        .accessibilityValue(
            "\(purchasedCount) de "
                + SpanishPluralization.count(progress.total, singular: "producto comprado", plural: "productos comprados")
        )
    }

    private var phraseText: some View {
        // Tras archivar Jumbo con el filtro puesto decía «Lista vacía», con la
        // leche de Líder todavía en la lista.
        Text(progress.stage == .empty ? filteredStore.map { "Nada en \($0.displayName)" } ?? progress.phrase : progress.phrase)
            .font(Theme.bodyBoldDynamic)
            // «Casi listo» es el único momento en que la frase se pinta de
            // acento: es el nombre de la app diciendo la verdad.
            .foregroundStyle(progress.stage == .almostDone ? Theme.accentYellow : ink)
            .contentTransition(.opacity)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var countText: some View {
        Text(progress.countLabel)
            .font(Theme.receiptMonoCaption.weight(.semibold))
            .foregroundStyle(inkSecondary)
            .contentTransition(.numericText(value: Double(purchasedCount)))
            .animation(Theme.tickAnimation(reduceMotion: reduceMotion), value: purchasedCount)
            .accessibilityLabel("\(purchasedCount) de \(progress.total) en el carro")
    }

    // MARK: - Controles

    private var archiveAccessibilityLabel: String {
        "Archivar "
            + SpanishPluralization.count(
                purchasedCount,
                singular: "producto comprado",
                plural: "productos comprados"
            )
    }

    /// Solo ícono: junto al numeral la etiqueta completa no cabía. VoiceOver
    /// conserva el label que ya tenían las pruebas.
    @ViewBuilder
    private var archiveIconButton: some View {
        if purchasedCount > 0, let archive = onArchivePurchased {
            roundButton(systemName: "archivebox", label: archiveAccessibilityLabel) {
                HapticFeedback.selection()
                archive()
            }
        }
    }

    /// Sin comprados no hay nada que mostrar u ocultar.
    @ViewBuilder
    private var visibilityButton: some View {
        if purchasedCount > 0 {
            roundButton(
                systemName: showPurchased ? "eye.slash" : "eye",
                label: showPurchased ? "Ocultar comprados" : "Mostrar comprados"
            ) {
                HapticFeedback.selection()
                withAnimation(Theme.defaultAnimation(reduceMotion: reduceMotion)) {
                    showPurchased.toggle()
                }
            }
        }
    }

    private func roundButton(
        systemName: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: Theme.minimumTouchTarget, height: Theme.minimumTouchTarget)
                .background(track, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }

    /// Con todo en el carro archivar es el siguiente paso natural y sube a CTA
    /// de relleno. A medio camino vive como botón redondo junto al numeral.
    @ViewBuilder
    private var archiveCTA: some View {
        if purchasedCount > 0, let archive = onArchivePurchased {
            let title = "Archivar " + SpanishPluralization.count(purchasedCount, singular: "comprado", plural: "comprados")
            Button {
                HapticFeedback.selection()
                archive()
            } label: {
                HStack(spacing: 8) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "archivebox.fill")
                            .accessibilityHidden(true)
                    }
                    Text(title)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "arrow.right")
                            .accessibilityHidden(true)
                    }
                }
                .font(Theme.bodyBoldDynamic)
                .foregroundStyle(Theme.accentYellow)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                // Con dos líneas la cápsula se quedaba en 52 pt y el texto
                // amarillo se perdía sobre el fondo del mismo color.
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .background(Theme.panel, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel(archiveAccessibilityLabel)
        }
    }
}

// MARK: - Visto dibujado

/// El visto del logo trazándose dentro de un círculo carbón: la firma del
/// momento «¡Listo!». Con Reduce Motion aparece ya dibujado.
struct DrawnCheckBadge: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 48
    @State private var drawn = false

    var body: some View {
        ZStack {
            Circle().fill(Theme.panel)
            CheckmarkShape()
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Theme.accentYellow, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
                .padding(size * 0.27)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduceMotion else {
                drawn = true
                return
            }
            withAnimation(Theme.tickAnimation.delay(0.18)) { drawn = true }
        }
    }
}

// MARK: - Presión

/// Respuesta al toque de los controles propios: hunde un 3 % con el resorte
/// del visto. Los botones de sistema ya traen la suya.
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(Theme.tickAnimation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
