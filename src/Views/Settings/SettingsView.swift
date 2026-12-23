// Música Local — SettingsView
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Ajustes

struct CacheInfo {
    var folder: String?
    var tracks: Int
    var librarySize: String
    var artworkSize: String
    var exists: Bool

    static func current() -> CacheInfo {
        let c = CacheStore.load()
        let art = ArtworkDisk.sizeBytes
        let bytes = { (b: Int64) in ByteCountFormatter.string(fromByteCount: b, countStyle: .file) }
        return CacheInfo(folder: c?.folderPath,
                         tracks: c?.entries.count ?? 0,
                         librarySize: bytes(CacheStore.sizeBytes),
                         artworkSize: bytes(art),
                         exists: c != nil || art > 0)
    }
}

private enum SettingsTab: String, CaseIterable, Identifiable {
    case general, appearance, shortcuts, audio, visualizer, lyrics, cache
    var id: String { rawValue }
    var label: String {
        switch self {
        case .general: return "General"
        case .appearance: return "Apariencia"
        case .shortcuts: return "Atajos"
        case .audio: return "Audio"
        case .visualizer: return "Visualizador"
        case .lyrics: return "Letras"
        case .cache: return "Caché"
        }
    }
    var icon: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "circle.lefthalf.filled"
        case .shortcuts: return "command"
        case .audio: return "waveform"
        case .visualizer: return "waveform.path"
        case .lyrics: return "music.note.list"
        case .cache: return "internaldrive"
        }
    }
}

struct SettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject var p: Player
    @EnvironmentObject private var updates: UpdateChecker
    @EnvironmentObject var accent: AccentModel
    @EnvironmentObject private var lyricsSync: LyricsSync
    @ObservedObject private var shortcuts = ShortcutManager.shared
    @ObservedObject private var audioOutput = AudioOutputMonitor.shared

    @AppStorage("translucentBackground") private var translucentBackground = true
    @AppStorage("theme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("cacheEnabled") private var cacheEnabled = true
    @AppStorage("visualizerStyle") private var visualizerStyleRaw = VisualizerStyle.bars.rawValue
    @AppStorage("lyricsFollow") private var lyricsFollow = true
    @AppStorage("lyricsAnimate") private var lyricsAnimate = true
    @AppStorage("lyricsWords") private var lyricsWords = true
    @AppStorage("lyricsSuspendOnScroll") private var lyricsSuspendOnScroll = true
    @AppStorage("lyricsScrollMetadata") private var lyricsScrollMetadata = false
    @AppStorage("lyricsActiveTextAccent") private var lyricsActiveTextAccent = true
    @AppStorage("lyricsOffsets") private var lyricsOffsets = Data()
    @AppStorage("lyricsShowOffsetControls") private var lyricsShowOffsetControls = true
    @State private var info = CacheInfo.current()
    @AppStorage("hiddenColumns") private var hiddenColumns = ""

    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(SettingsTab.allCases) { tab in
                    Button { selectedTab = tab } label: {
                        VStack(spacing: 4) {
                            Image(systemName: tab.icon)
                                .font(.title2)
                                .frame(height: 24)
                                .accessibilityHidden(true)
                            Text(tab.label).font(.system(size: 12, weight: selectedTab == tab ? .medium : .regular))
                        }
                        .foregroundColor(selectedTab == tab ? accent.shown.color : Color.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                        // El acento identifica solo el icono y el nombre de la pestaña.
                        // No aplicar fondo tintado ni material traslúcido a la selección.
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
                    .help(tab.label)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.65))
            Divider()
            Group {
                switch selectedTab {
                case .general: GeneralSettingsView(updates: updates)
                case .appearance: appearanceTab
                case .shortcuts: shortcutsTab
                case .audio: audioTab
                case .visualizer: visualizerTab
                case .lyrics: lyricsTab
                case .cache: cacheTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 600, height: 500)
        .foregroundColor(scheme == .light ? AppearancePalette.charcoal : .primary)
        .appAccent(accent)
        .background(AppearanceSurface())
        .onAppear { info = CacheInfo.current() }
        .onDisappear { shortcuts.endRecording() }
        .onChange(of: selectedTab) { _ in shortcuts.endRecording() }
        .onChange(of: themeRaw) { new in
            (AppTheme(rawValue: new) ?? .system).apply(animated: true)
        }
    }

    private func preference<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title + ":")
                .frame(width: 128, alignment: .trailing)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 8, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Apariencia

    private var appearanceTab: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 20) {
            preference("Apariencia") {
                HStack(spacing: 20) {
                    ForEach(AppTheme.allCases) { theme in
                        ThemeCard(theme: theme, selected: themeRaw == theme.rawValue) {
                            themeRaw = theme.rawValue
                        }
                    }
                }
                Text("«Sistema» sigue la apariencia de macOS.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            Divider()
            preference("Color de acento") {
                Picker("Color de acento", selection: $accent.mode) {
                    ForEach(AccentMode.allCases) { m in
                        Text(m.label).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                accentDetail
            }
            Divider()
            // Fondo a la izquierda y columnas a la derecha, para aprovechar el ancho.
            HStack(alignment: .top, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fondo").font(.headline)
                    Toggle("Usar un fondo translúcido", isOn: $translucentBackground)
                        .toggleStyle(.checkbox)
                    Text("Se aplica a la ventana principal y a los dos minirreproductores.")
                        .font(.footnote).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Columnas").font(.headline)
                    ForEach(TrackColumn.allCases) { column in
                        Toggle(column.label, isOn: columnBinding(column))
                            .toggleStyle(.checkbox)
                    }
                    Text("Información visible en la lista de canciones. El título siempre se muestra.")
                        .font(.footnote).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func columnBinding(_ column: TrackColumn) -> Binding<Bool> {
        Binding(
            get: { !TrackColumn.hidden(from: hiddenColumns).contains(column) },
            set: { visible in
                var hidden = TrackColumn.hidden(from: hiddenColumns)
                if visible { hidden.remove(column) } else { hidden.insert(column) }
                hiddenColumns = hidden.map(\.rawValue).sorted().joined(separator: ",")
            }
        )
    }

    @ViewBuilder
    private var accentDetail: some View {
        switch accent.mode {
        case .system:
                Text("Usa el color de acento de macOS.")
                .font(.caption).foregroundColor(.secondary)
        case .artwork:
            HStack(spacing: 8) {
                Circle()
                    .fill(accent.shown.color)
                    .frame(width: 16, height: 16)
                    .overlay(Circle().stroke(Color.primary.opacity(0.15), lineWidth: 0.5))
                Text("El color se adapta a la carátula actual. Si no hay carátula, usa el acento de macOS.")
                    .font(.caption).foregroundColor(.secondary)
            }
        case .custom:
            HStack(spacing: 12) {
                ColorPicker("Color único", selection: customBinding, supportsOpacity: false)
                Text(accent.customHex.uppercased())
                    .font(.caption).monospacedDigit().foregroundColor(.secondary)
                Spacer()
            }
        }
    }

    private var customBinding: Binding<Color> {
        Binding(
            get: { Color(NSColor(hex: accent.customHex) ?? NSColor.controlAccentColor) },
            set: { accent.customHex = NSColor($0).hexString }
        )
    }

    // MARK: Visualizador (solo representación gráfica; no modifica el sonido)

    private var visualizerTab: some View {
        VStack(alignment: .leading, spacing: 20) {
            preference("Estilo") {
                Picker("Estilo", selection: $visualizerStyleRaw) {
                    ForEach(VisualizerStyle.allCases) { option in
                        Text(option.label).tag(option.rawValue)
                    }
                }
                .labelsHidden()
                .frame(width: 240)
                Text((VisualizerStyle(rawValue: visualizerStyleRaw) ?? .bars).description)
                    .font(.footnote).foregroundColor(.secondary)
            }
            Divider()
            GroupBox("Vista previa") {
                if visualizerStyleRaw == VisualizerStyle.off.rawValue {
                    Text("Visualizador desactivado")
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    AudioLevelVisualizer(clock: p.clock, tint: accent.shown.color)
                        .frame(height: 80)
                        .padding(20)
                }
            }
            Text("El visualizador muestra el nivel de audio en los tres modos del reproductor. No analiza las frecuencias ni modifica el sonido.")
                .font(.footnote).foregroundColor(.secondary)
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Audio experimental

    private var connectionInfo: some View {
        preference("Salida de audio") {
            Label(audioOutput.output.detailLabel, systemImage: audioOutput.output.icon)
                .font(.headline)
                .lineLimit(2)
            Text("Para cambiar de dispositivo, abre las preferencias de sonido de macOS.")
                .font(.footnote).foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var audioTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            connectionInfo
            Divider()
            preference("Ecualizador") {
                Toggle("Activar mejoras de sonido (experimental)", isOn: $p.audioEnhancementEnabled)
                    .toggleStyle(.checkbox)
                Text("El ecualizador de cinco bandas ajusta el sonido sin modificar los archivos.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            preference("Perfil de sonido") {
                Picker("Perfil de sonido", selection: $p.audioProfile) {
                    ForEach(AudioProfile.allCases) { profile in
                        Text(profile.label).tag(profile)
                    }
                }
                .labelsHidden()
                .frame(width: 240)
                .disabled(!p.audioEnhancementEnabled)
                Text("«Original» no aplica ecualización. Los demás perfiles bajan la ganancia 4 dB para reducir el riesgo de saturación.")
                    .font(.footnote).foregroundColor(.secondary)
            }

            if let warning = p.audioEngineWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            Text("Si oyes cortes, desactiva las mejoras para volver al motor de audio original.")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Atajos

    private var shortcutsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Atajos de teclado").font(.headline)
            Text("Haz clic en un atajo y pulsa la nueva combinación. Esc cancela. Los atajos funcionan en la ventana principal y en el minirreproductor, excepto al escribir.")
                .font(.caption).foregroundColor(.secondary)

            GroupBox {
                VStack(spacing: 8) {
                    ForEach(ShortcutAction.allCases) { action in
                        if action != ShortcutAction.allCases.first { Divider() }
                        HStack(spacing: 12) {
                            Label(action.label, systemImage: action.icon)
                            Spacer()
                            ShortcutField(mgr: shortcuts, action: action)
                            Button { shortcuts.reset(action) } label: {
                                Image(systemName: "arrow.counterclockwise").frame(width: 20, height: 20)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Restablecer \(action.label)")
                            .help("Restablecer")
                            Button { shortcuts.clear(action) } label: {
                                Image(systemName: "xmark.circle").frame(width: 20, height: 20)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Quitar atajo de \(action.label)")
                            .help("Quitar atajo")
                        }
                    }
                }
                .padding(8)
            }

            Text("En la biblioteca: ↑ ↓ cambian la selección · ↩ reproduce la selección · ⌘L muestra la canción actual.")
                .font(.caption).foregroundColor(.secondary)

            Spacer()

            HStack {
                Spacer()
                Button { shortcuts.resetAll() } label: {
                    Label("Restablecer todos", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .padding(20)
    }

    // MARK: Caché

    private var cacheTab: some View {
        // Evita la superficie opaca del NSScrollView de Monterey, que
        // oscurecía la cabecera de esta pestaña respecto de las demás.
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill").font(.title).foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Carpeta de música").font(.headline)
                    Text(p.folderURL?.path ?? "Ninguna carpeta seleccionada")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(p.folderURL?.path ?? "Ninguna carpeta seleccionada")
                }
                Spacer()
                Button(p.folderURL == nil ? "Seleccionar carpeta…" : "Cambiar carpeta…") {
                    p.chooseFolder()
                    info = CacheInfo.current()
                }
                .fixedSize()
                .help("La biblioteca mostrará la música de la nueva carpeta.")
            }
            Divider()
            Toggle(isOn: $cacheEnabled) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Guardar caché de la biblioteca").font(.headline)
                    Text("Guarda metadatos e imágenes para cargar la biblioteca más rápido. Al desactivar esta opción, se borra la caché, no tu música.")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            .toggleStyle(.switch)
            .onChange(of: cacheEnabled) { on in
                if on { p.saveCache() } else { p.clearCache() }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    info = CacheInfo.current()
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                infoRow("Carpeta recordada", info.folder ?? "Ninguna", "folder.fill")
                infoRow("Canciones en caché", "\(info.tracks)", "music.note.list")
                infoRow("Metadatos (library.json)", info.librarySize, "doc.text")
                infoRow("Carátulas y fotos", info.artworkSize, "photo.on.rectangle")
            }
            .font(.callout)
            .padding(.vertical, 4)

            Divider()
            lyricsSyncSection

            Spacer(minLength: 0)

            HStack {
                Button {
                    p.reload()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { info = CacheInfo.current() }
                } label: {
                    Label("Actualizar biblioteca", systemImage: "arrow.clockwise")
                }
                .disabled(p.folderURL == nil)

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([CacheStore.directory])
                } label: {
                    Label("Mostrar en Finder", systemImage: "folder")
                }
                .disabled(!info.exists)

                Spacer()

                Button(role: .destructive) {
                    p.clearCache()
                    ArtworkStore.shared.reset(clearDisk: false)
                    info = CacheInfo.current()
                } label: {
                    Label("Borrar caché", systemImage: "trash")
                }
                .disabled(!info.exists)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var lyricsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            preference("Seguimiento") {
                Toggle("Seguir automáticamente la línea actual", isOn: $lyricsFollow)
                Toggle("Pausar el seguimiento al desplazar la letra", isOn: $lyricsSuspendOnScroll)
            }
            Divider()
            preference("Resaltado") {
                Toggle("Animar el resaltado de la letra", isOn: $lyricsAnimate)
                Toggle("Resaltar palabras con marcas de tiempo", isOn: $lyricsWords)
                Toggle("Usar el color de acento en el texto activo", isOn: $lyricsActiveTextAccent)
            }
            Divider()
            preference("Título y artista") {
                Picker("Título y artista largos", selection: $lyricsScrollMetadata) {
                    Text("Puntos suspensivos (…)").tag(false)
                    Text("Desplazamiento automático").tag(true)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 240)
                Text("Se aplica cuando el texto no cabe en una línea.")
                    .font(.footnote).foregroundColor(.secondary)
            }
            Divider()
            preference("Desfase") {
                Toggle("Mostrar controles de desfase en Letras", isOn: $lyricsShowOffsetControls)
                if let track = p.nowPlaying {
                    Button("Restablecer el desfase de la canción actual") {
                        lyricsOffsets = LyricsOffsets.updating(lyricsOffsets, trackID: track.id, steps: 0)
                    }
                    .disabled(LyricsOffsets.steps(in: lyricsOffsets, trackID: track.id) == 0)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var lyricsSyncSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Letras sin conexión").font(.headline)
                Spacer()
                if lyricsSync.isRunning {
                    Button("Cancelar") { lyricsSync.cancel() }
                } else {
                    Button {
                        lyricsSync.start(p.tracks)
                    } label: {
                        Label("Sincronizar letras", systemImage: "arrow.down.circle")
                    }
                    .disabled(p.tracks.isEmpty || p.isScanning)
                }
            }
            if let progress = lyricsSync.progress {
                if lyricsSync.isRunning {
                    ProgressView(value: Double(progress.checked), total: Double(progress.total))
                }
                Text("\(progress.checked) de \(progress.total) revisadas · \(progress.available) con letra · \(progress.pending) pendientes · \(progress.failed) fallidas")
                    .font(.caption).foregroundColor(.secondary)
                if let completion = lyricsSync.completion {
                    Text(completion).font(.caption).foregroundColor(.secondary)
                }
            } else {
                Text("Descarga de LRCLIB las letras que faltan para consultarlas sin conexión.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private func infoRow(_ label: String, _ value: String, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Label(label, systemImage: icon)
                .foregroundColor(.secondary)
                .frame(width: 210, alignment: .leading)
            Spacer()
            Text(value)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(value)
        }
    }
}

struct ShortcutField: View {
    @ObservedObject var mgr: ShortcutManager
    let action: ShortcutAction

    var body: some View {
        let recording = mgr.recording == action
        Button {
            if recording { mgr.endRecording() } else { mgr.beginRecording(action) }
        } label: {
            Text(recording ? "Pulsa las teclas…" : (mgr.map[action]?.display ?? "Sin asignar"))
                .frame(minWidth: 130)
        }
        .buttonStyle(.bordered)
        .tint(recording ? Color.accentColor : nil)
        .accessibilityLabel(action.label)
        .accessibilityValue(recording ? "Pulsa las teclas…" : (mgr.map[action]?.display ?? "Sin asignar"))
    }
}

struct ThemeCard: View {
    let theme: AppTheme
    let selected: Bool
    let action: () -> Void

    private var preview: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .purple, .pink], startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 2) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { color in
                        Circle().fill(color).frame(width: 4, height: 4)
                    }
                }
                .padding(4)
                Divider()
                HStack(spacing: 0) {
                    Color.primary.opacity(0.06).frame(width: 20)
                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(Color.accentColor).frame(width: 24, height: 4)
                        Capsule().fill(Color.secondary.opacity(0.4)).frame(width: 36, height: 3)
                    }
                    .padding(.leading, 8)
                    Spacer()
                }
            }
            .frame(width: 76, height: 44)
            .background(Color(NSColor.windowBackgroundColor))
            .cornerRadius(4)
            .shadow(color: .black.opacity(0.24), radius: 3, y: 2)
        }
        .frame(width: 100, height: 66)
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    preview.environment(\.colorScheme, theme == .dark ? .dark : .light)
                    if theme == .system {
                        preview.environment(\.colorScheme, .dark)
                            .mask(Rectangle().offset(x: 50))
                    }
                }
                .cornerRadius(6)
                .padding(3)
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(selected ? Color.accentColor : .clear, lineWidth: 3))
                .accessibilityHidden(true)
                Text(theme.label)
                    .font(.callout)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

