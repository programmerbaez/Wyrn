// Fondo esmerilado con dos resplandores difusos (acento de la carátula arriba, su complementario abajo).
import SwiftUI
import AppKit

struct GlassBackdrop: View {
    @ObservedObject var accent: AccentModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            AppearanceSurface()
            (scheme == .light ? Color(red: 249/255, green: 250/255, blue: 252/255).opacity(0.85) : Color.black.opacity(0.12))
            GeometryReader { geo in
                let radius = max(geo.size.width, geo.size.height) * 0.6
                ZStack {
                    glow(accent.shown.color, at: .topLeading, radius: radius)
                    glow(complement, at: .bottomTrailing, radius: radius)
                }
            }
        }
        .ignoresSafeArea()
    }

    /// El color opuesto en el círculo cromático. Un gris no tiene opuesto y se queda igual.
    private var complement: Color {
        let c = accent.shown
        let base = NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        base.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return Color(hue: Double((hue + 0.5).truncatingRemainder(dividingBy: 1)),
                     saturation: Double(saturation), brightness: Double(brightness))
    }

    private func glow(_ color: Color, at point: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(scheme == .light ? 0.34 : 0.24), color.opacity(0)],
                       center: point, startRadius: 0, endRadius: radius)
    }
}
