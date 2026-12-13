import SwiftUI
import AppKit

/// Asistente inicial, compatible con SwiftUI de macOS Monterey.
struct InitialSetupView: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    let finished: () -> Void

    @AppStorage("theme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("translucentBackground") private var translucent = true
    @AppStorage("visualizerStyle") private var visualizerRaw = VisualizerStyle.bars.rawValue
    @AppStorage("cacheEnabled") private var cacheEnabled = true
    @State private var step = 0
    @State private var accepted = false
    @State private var importDecision = false
    @State private var imported = false
    @ObservedObject private var shortcuts = ShortcutManager.shared

    private let stages = [
        ("Te damos la bienvenida a Wyrm", "music.note"),
        ("Términos y condiciones", "doc.text"),
        ("Configura Wyrm", "gearshape"),
        ("Elige una apariencia", "circle.lefthalf.filled"),
        ("Atajos de teclado", "command"),
        ("Ajustes de audio", "speaker.wave.2"),
        ("Visualizador", "waveform.path"),
        ("Tu biblioteca de música", "folder"),
        ("Todo listo", "checkmark.circle.fill")
    ]

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            VStack(spacing: 12) {
                if step == 0 {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().scaledToFit().frame(width: 128, height: 128)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: stages[step].1)
                        .font(.system(size: step == 8 ? 64 : 36, weight: .regular))
                        .foregroundColor(accent.shown.color)
                        .accessibilityHidden(true)
                }
                Text(stages[step].0)
                    .font(.system(size: 24, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 20)
            Group {
                switch step {
                case 0: welcome
                case 1: agreements
                case 2: importSettings
                case 3: appearance
                case 4: keyboard
                case 5: audio
                case 6: visualizer
                case 7: library
                default: completion
                }
            }
            .frame(width: 500)
            Spacer(minLength: 20)
            Divider()
            HStack(spacing: 8) {
                Text("Paso \(step + 1) de \(stages.count)")
                    .font(.callout).monospacedDigit()
                    .foregroundColor(.secondary)
                Spacer()
                if step > 0 { Button("Atrás") { step -= 1 } }
                Button(step == stages.count - 1 ? "Iniciar Wyrm" : "Continuar") {
                    if step == stages.count - 1 { finish() }
                    else { step += 1 }
                }
                .disabled((step == 1 && !accepted) || (step == 2 && !importDecision))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.65))
        }
        .frame(width: 650, height: 510)
        .appAccent(accent)
        .background(AppearanceSurface())
        .interactiveDismissDisabled(true)
        .onChange(of: step) { _ in shortcuts.endRecording() }
        .onDisappear { shortcuts.endRecording() }
    }

    private var welcome: some View {
        VStack(spacing: 12) {
            Text("Escucha la música de tu Mac sin crear una cuenta ni conectarte a internet.")
                .font(.title3)
            Text("Este asistente te ayudará a configurar el reproductor y a elegir tu carpeta de música. Puedes cambiar tus preferencias en Configuración.")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: 420)
        .multilineTextAlignment(.center)
    }

    private var agreements: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Proyecto gratuito y de código abierto").font(.headline)
            Text("Wyrm es una aplicación gratuita desarrollada por Andrés Báez y publicada bajo licencia MIT. Puedes consultar las condiciones completas y la política de privacidad en los documentos incluidos.")
            Text("La aplicación reproduce música local. La biblioteca, las carátulas y las preferencias se guardan en tu equipo. Debes contar con los derechos necesarios para utilizar tus archivos musicales.")
                .foregroundColor(.secondary)
            Text("Se distribuye tal cual, sin garantías. Las mejoras de audio son opcionales y pueden desactivarse.")
                .foregroundColor(.secondary)
            HStack(spacing: 12) {
                Button("Leer términos") { LegalDocuments.open("TERMINOS_Y_CONDICIONES") }
                Button("Licencia MIT") { LegalDocuments.open("LICENSE") }
                Button("Privacidad") { LegalDocuments.open("PRIVACIDAD") }
            }
            Divider()
            Toggle("He leído y acepto los términos y condiciones para continuar", isOn: $accepted)
                .toggleStyle(.checkbox)
        }
    }

    private var importSettings: some View {
        VStack(spacing: 16) {
            if SettingsStore.load() != nil {
                Text("Wyrm encontró una configuración anterior. Puedes recuperar la apariencia, los atajos, el audio, el visualizador y la carpeta de música.")
                Button("Importar configuración anterior") { importExisting() }
            } else {
                Text("No se encontró una configuración anterior en este Mac. Crea una nueva para elegir tus preferencias.")
            }
            Button("Crear configuración nueva") { resetNew() }
            if importDecision {
                Label(imported ? "Configuración importada." : "Configuración nueva seleccionada.", systemImage: "checkmark.circle")
                    .foregroundColor(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var appearance: some View {
        VStack(spacing: 16) {
            HStack(spacing: 20) {
                ForEach(AppTheme.allCases) { item in
                    ThemeCard(theme: item, selected: themeRaw == item.rawValue) {
                        themeRaw = item.rawValue
                    }
                }
            }
            Toggle("Usar un fondo translúcido", isOn: $translucent)
            Divider()
            Picker("Color de acento", selection: $accent.mode) {
                ForEach(AccentMode.allCases) { m in Text(m.label).tag(m) }
            }
            .pickerStyle(.segmented)
            if accent.mode == .custom {
                ColorPicker("Color único", selection: Binding(
                    get: { Color(NSColor(hex: accent.customHex) ?? .controlAccentColor) },
                    set: { accent.customHex = NSColor($0).hexString }), supportsOpacity: false)
            }
        }
        .onChange(of: themeRaw) { raw in (AppTheme(rawValue: raw) ?? .system).apply(animated: true) }
    }

    private var keyboard: some View {
        VStack(alignment: .trailing, spacing: 12) {
            Text("Haz clic en un atajo y pulsa la nueva combinación. Pulsa Esc para cancelar.")
                .font(.footnote).foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
            GroupBox {
                VStack(spacing: 8) {
                    ForEach(ShortcutAction.allCases) { action in
                        HStack(spacing: 12) {
                            Label(action.label, systemImage: action.icon)
                            Spacer()
                            ShortcutField(mgr: shortcuts, action: action)
                            Button("Restablecer") { shortcuts.reset(action) }
                        }
                    }
                }
                .padding(8)
            }
            Button("Restablecer todos") { shortcuts.resetAll() }
        }
    }

    private var audio: some View {
        VStack(spacing: 16) {
            Text("Wyrm usa el sonido original de forma predeterminada. Si quieres ajustar la ecualización, activa las mejoras y elige un perfil.")
                .multilineTextAlignment(.center)
            Divider()
            Toggle("Activar mejoras de audio (experimental)", isOn: $player.audioEnhancementEnabled)
            Picker("Perfil", selection: $player.audioProfile) {
                ForEach(AudioProfile.allCases) { item in Text(item.label).tag(item) }
            }
            .frame(width: 300)
            .disabled(!player.audioEnhancementEnabled)
            Text("Si notas cortes o un consumo excesivo, desactiva las mejoras en Configuración → Audio.")
                .font(.footnote).foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var visualizer: some View {
        VStack(spacing: 16) {
            Picker("Estilo", selection: $visualizerRaw) {
                ForEach(VisualizerStyle.allCases) { item in Text(item.label).tag(item.rawValue) }
            }
            .frame(width: 300)
            Text((VisualizerStyle(rawValue: visualizerRaw) ?? .bars).description)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            if visualizerRaw != VisualizerStyle.off.rawValue {
                GroupBox {
                    AudioLevelVisualizer(clock: player.clock, tint: accent.shown.color)
                        .frame(height: 80)
                        .padding(16)
                }
            }
        }
    }

    private var library: some View {
        VStack(spacing: 16) {
            Text("Elige la carpeta que contiene tu música. También puedes continuar sin seleccionarla y añadirla después en Configuración → Caché.")
            GroupBox {
                HStack(spacing: 12) {
                    Text(player.folderURL?.path ?? "Ninguna carpeta seleccionada")
                        .foregroundColor(.secondary).lineLimit(2).truncationMode(.middle)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Button(player.folderURL == nil ? "Seleccionar carpeta…" : "Cambiar carpeta…") {
                        player.chooseFolder()
                    }
                    .fixedSize()
                }
                .padding(8)
            }
            Toggle("Guardar caché de la biblioteca", isOn: $cacheEnabled)
            Text("Wyrm guarda los metadatos y las carátulas en este Mac para cargar la biblioteca más rápido.")
                .font(.footnote).foregroundColor(.secondary)
        }
        .multilineTextAlignment(.center)
    }

    private var completion: some View {
        VStack(spacing: 16) {
            Text("Al iniciar Wyrm se guardarán tus preferencias. Puedes cambiarlas en cualquier momento desde Configuración.")
            if let folder = player.folderURL {
                Label(folder.path, systemImage: "folder")
                    .foregroundColor(.secondary).lineLimit(2).truncationMode(.middle)
            } else {
                Text("Puedes añadir una carpeta de música en Configuración → Caché.")
                    .foregroundColor(.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func importExisting() {
        guard let data = SettingsStore.load() else { return }
        data.apply()
        themeRaw = data.theme
        translucent = data.translucent
        visualizerRaw = data.visualizer
        accent.mode = AccentMode(rawValue: data.accentMode) ?? .artwork
        if let hex = data.customAccentHex { accent.customHex = hex }
        player.audioProfile = AudioProfile(rawValue: data.audioProfile) ?? .balanced
        player.audioEnhancementEnabled = data.audioEnabled
        cacheEnabled = data.cacheEnabled
        shortcuts.restore(data.shortcuts)
        if let folder = data.folderPath, FileManager.default.fileExists(atPath: folder) {
            player.loadFolder(URL(fileURLWithPath: folder, isDirectory: true))
        }
        imported = true
        importDecision = true
    }

    private func resetNew() {
        themeRaw = AppTheme.system.rawValue
        translucent = true
        visualizerRaw = VisualizerStyle.bars.rawValue
        accent.mode = .artwork
        cacheEnabled = true
        player.audioEnhancementEnabled = false
        player.audioProfile = .balanced
        shortcuts.resetAll()
        player.resetLibraryForSetup()
        imported = false
        importDecision = true
    }

    private func finish() {
        UserDefaults.standard.set(true, forKey: "setupCompleted")
        SettingsStore.shared.save()
        finished()
    }
}
