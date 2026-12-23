// Fondo esmerilado con dos resplandores difusos (coral arriba, índigo abajo).
import SwiftUI

enum WyrmStyle {
    static let coral = Color(red: 1, green: 107/255, blue: 129/255) // #FF6B81
    static let indigo = Color(red: 79/255, green: 70/255, blue: 229/255) // #4F46E5
}

struct GlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            AppearanceSurface()
            (scheme == .light ? Color(red: 249/255, green: 250/255, blue: 252/255).opacity(0.85) : Color.black.opacity(0.12))
            GeometryReader { geo in
                let radius = max(geo.size.width, geo.size.height) * 0.6
                ZStack {
                    glow(WyrmStyle.coral, at: .topLeading, radius: radius)
                    glow(WyrmStyle.indigo, at: .bottomTrailing, radius: radius)
                }
            }
        }
        .ignoresSafeArea()
    }

    private func glow(_ color: Color, at point: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(scheme == .light ? 0.34 : 0.24), color.opacity(0)],
                       center: point, startRadius: 0, endRadius: radius)
    }
}
