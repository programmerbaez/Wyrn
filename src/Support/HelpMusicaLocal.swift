import SwiftUI
import AppKit

/// Ventana de ayuda integrada; funciona sin Internet y sin Apple Help Book.
enum HelpMusicaLocal {
    private static var window: NSWindow?

    static func show() {
        if let window = window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 560),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Ayuda de Wyrm"
        window.minSize = NSSize(width: 510, height: 410)
        window.center()
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: HelpMusicaLocalView())
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct HelpMusicaLocalView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Ayuda de Wyrm").font(.title.bold())
                            .accessibilityAddTraits(.isHeader)
                        Text("Guía rápida · \(AppVersion.label)")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                }
                Divider()
                // Agrupar las secciones evita superar los 10 elementos directos
                // del VStack en macOS 12 con Swift 5.7.
                Group {
                    section(symbol: "music.note.list", "Empezar a escuchar", "Abre Configuración → Caché → Cambiar carpeta… para seleccionar tu biblioteca. Wyrm carga las canciones y recuerda la ubicación elegida.")
                    section(symbol: "play.circle", "Reproducción y cola", "Pulsa dos veces una canción para reproducirla. El botón Cola muestra las canciones siguientes. Puedes añadir pistas manualmente, cambiar el modo aleatorio y elegir la repetición.")
                    section(symbol: "pip", "Mini reproductores", "Desde la ventana principal cambia al mini reproductor. Puedes alternar entre las vistas compacta y ampliada, usar los controles de volumen y regresar a la ventana principal.")
                    section(symbol: "keyboard", "Atajos", "Espacio: reproducir o pausar. ⌘← / ⌘→: anterior y siguiente. Los demás atajos pueden consultarse y personalizarse en Configuración → Atajos.")
                    section(symbol: "waveform", "Audio y visualizador", "En Configuración → Audio puedes habilitar el procesamiento experimental y seleccionar un perfil. En Visualizador puedes elegir cinco estilos o desactivar las animaciones.")
                    section(symbol: "paintpalette", "Apariencia y preferencias", "En Apariencia puedes elegir el tema, el acento de carátula o un color único y el fondo translúcido. La configuración se guarda en settings.json junto a la caché de la biblioteca.")
                }
                Divider()
                HStack(spacing: 16) {
                    Button("Licencia MIT") { LegalDocuments.open("LICENSE") }
                    Button("Términos de uso") { LegalDocuments.open("TERMINOS_Y_CONDICIONES") }
                    Button("Privacidad") { LegalDocuments.open("PRIVACIDAD") }
                }
                .buttonStyle(.link)
                Text("Wyrm es gratuito y de código abierto. © 2026 Andrés Báez.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(20)
            .frame(maxWidth: 660, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    private func section(symbol: String, _ title: String, _ description: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundColor(.accentColor)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(description)
                    .font(.body)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
    }
}
