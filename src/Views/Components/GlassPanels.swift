// Paneles y tarjetas de cristal (estilo "Dashboard V2"). Solo apariencia; compatible con macOS 12.
import SwiftUI

/// Panel flotante. Respeta «Usar un fondo translúcido» y «Reducir transparencia».
private struct WyrnPanel: ViewModifier {
    @AppStorage("translucentBackground") private var translucent = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(fill)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.white.opacity(scheme == .light ? 0.75 : 0.10))
                        .allowsHitTesting(false))
    }

    @ViewBuilder private var fill: some View {
        if translucent && !reduceTransparency {
            Rectangle().fill(.ultraThinMaterial)
                .overlay(Color.white.opacity(scheme == .light ? 0.18 : 0))
        } else {
            scheme == .light ? AppearancePalette.bone : AppearancePalette.darkSurface
        }
    }
}

/// Tarjeta interior para agrupar secciones.
private struct WyrnCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let padding: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(Color.white.opacity(scheme == .light ? 0.55 : 0.055))
                            .shadow(color: .black.opacity(0.07), radius: 10, y: 5))
            .overlay(shape.strokeBorder(Color.white.opacity(scheme == .light ? 0.80 : 0.09))
                        .allowsHitTesting(false))
    }
}

extension View {
    func wyrnPanel(radius: CGFloat = 18) -> some View { modifier(WyrnPanel(radius: radius)) }
    func wyrnCard(padding: CGFloat = 18) -> some View { modifier(WyrnCard(padding: padding)) }
}
