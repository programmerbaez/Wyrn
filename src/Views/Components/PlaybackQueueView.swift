// Cola de reproducción de Wyrm. SwiftUI compatible con macOS 12.
import SwiftUI

/// Acceso visible y autónomo por ventana. Cada botón controla su propio popover:
/// compartir un único Bool para tres popovers impedía asociarlo correctamente.
struct PlaybackQueueButton: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    var size: CGFloat = 14
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            PlaybackPanelLabel(title: "Cola", icon: "list.bullet", size: size, isPresented: isPresented)
        }
        .buttonStyle(.plain)
        .help("Abrir cola de reproducción")
        .accessibilityLabel("Cola de reproducción")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            PlaybackQueueView(player: player, accent: accent)
        }
    }
}

/// Etiqueta neutra compartida por los controles de Cola y Letras.
struct PlaybackPanelLabel: View {
    let title: LocalizedStringKey
    let icon: String
    var size: CGFloat = 14
    let isPresented: Bool
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .medium))
            Text(title)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 7)
        .frame(height: 25)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.primary.opacity(isPresented ? 0.14 : hovered ? 0.09 : 0)))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
    }
}

struct PlaybackQueueView: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    /// En el panel lateral las listas ocupan todo el alto disponible.
    var embedded = false
    private let artworkSize: CGFloat = 36
    private let rowPadding: CGFloat = 4
    private let rowSpacing: CGFloat = 2

    private func listHeight(_ count: Int, limit: CGFloat) -> CGFloat {
        let rowHeight = artworkSize + 2 * rowPadding
        return min(limit, CGFloat(count) * rowHeight + CGFloat(max(0, count - 1)) * rowSpacing)
    }

    @ViewBuilder
    var body: some View {
        if embedded {
            ScrollView { queueContent }.frame(width: 280)
        } else {
            queueContent.frame(width: 370)
        }
    }

    /// En el popover cada lista se desplaza sola; en el panel se desplaza todo junto.
    @ViewBuilder
    private func list<Rows: View>(height: CGFloat, @ViewBuilder rows: () -> Rows) -> some View {
        if embedded {
            rows()
        } else {
            ScrollView { rows() }.frame(maxHeight: height)
        }
    }

    private var searchResults: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if player.visible.isEmpty {
                    Text("Sin resultados").font(.caption).foregroundColor(.secondary)
                }
                ForEach(player.visible) { track in
                    Button { player.playFromLibrary(track) } label: {
                        Text(track.artist.isEmpty ? track.title : "\(track.title) · \(track.artist)")
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: min(120, CGFloat(max(1, player.visible.count)) * 28))
    }

    private var queueContent: some View {
        let automatic = player.automaticUpcomingQueue
        return VStack(alignment: .leading, spacing: 8) {
            // En el panel lateral el encabezado lo dibuja la sección plegable.
            if !embedded {
            HStack {
                Text("Cola de reproducción").font(.system(size: 15, weight: .semibold))
                Spacer()
                if !player.upcomingQueue.isEmpty {
                    Button("Vaciar") { player.clearQueue() }
                        .controlSize(.small)
                        .help("Vaciar la cola manual")
                }
            }
            Divider()
            // El mismo buscador que la ventana principal: borrarlo libera la cola.
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Buscar", text: $player.query)
                    .textFieldStyle(.plain)
                if !player.query.isEmpty {
                    Button { player.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Borrar búsqueda")
                }
            }
            .padding(8)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            if !player.query.isEmpty { searchResults }
            }
            if let current = player.nowPlaying {
                Text(player.isPlaying ? "En reproducción" : "En pausa")
                    .font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                queueRow(current, index: nil, current: true)
                Divider()
            }
            if !player.upcomingQueue.isEmpty {
                HStack {
                    Text("Añadidas manualmente")
                        .font(.subheadline.weight(.semibold)).foregroundColor(.secondary)
                    Spacer()
                    Menu("Ordenar") {
                        Button("Título (A–Z)") { player.sortManualQueue(ascending: true) }
                        Button("Título (Z–A)") { player.sortManualQueue(ascending: false) }
                    }
                    .fixedSize()
                    .controlSize(.small)
                    .disabled(player.upcomingQueue.count < 2)
                }
                list(height: listHeight(player.upcomingQueue.count, limit: 180)) {
                    LazyVStack(spacing: rowSpacing) {
                        ForEach(Array(player.upcomingQueue.enumerated()), id: \.offset) { index, track in
                            queueRow(track, index: index, current: false)
                        }
                    }
                }
                Divider()
            }
            HStack(spacing: 4) {
                Text("A continuación").font(.subheadline.weight(.semibold))
                Spacer()
                if player.shuffle { Image(systemName: "shuffle") }
                Text(player.shuffle ? "Aleatorio" : "En orden")
            }
            .font(.caption).foregroundColor(.secondary)
            if automatic.isEmpty {
                Text("No hay más canciones en la secuencia actual.")
                    .font(.caption).foregroundColor(.secondary)
            } else {
                list(height: listHeight(automatic.count, limit: 310)) {
                    LazyVStack(spacing: rowSpacing) {
                        ForEach(Array(automatic.enumerated()), id: \.offset) { _, track in
                            queueRow(track, index: nil, current: false)
                        }
                    }
                }
            }
        }
        .padding(16)
    }

    private func queueRow(_ track: Track, index: Int?, current: Bool) -> some View {
        HStack(spacing: 4) {
            if current {
                queueTrackLabel(track)
                Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                    .foregroundColor(accent.shown.color)
                    .help(player.isPlaying ? "En reproducción" : "En pausa")
            } else {
                // Solo el contenido de la fila es un botón: los controles de
                // ordenar o eliminar siguen siendo botones independientes.
                Button {
                    if let index = index {
                        player.playQueued(at: index)
                    } else if let position = player.automaticUpcomingQueue.firstIndex(where: { $0.id == track.id }) {
                        player.playAutomaticQueued(at: position)
                    }
                } label: {
                    queueTrackLabel(track)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Reproducir ahora: \(track.title)")
                .accessibilityLabel("Reproducir \(track.title)")
                .contextMenu {
                    Button("Reproducir a continuación") {
                        if let index = index {
                            player.moveQueueItem(from: index, to: 0)
                        } else {
                            player.playNext(track)
                        }
                    }
                    .disabled(index == 0)
                }

                if let index = index {
                    Button { player.playQueued(at: index) } label: {
                        Image(systemName: "play.fill")
                            .frame(width: 20, height: 24).contentShape(Rectangle())
                            .accessibilityLabel("Reproducir ahora")
                    }.help("Reproducir ahora")
                    Button { player.moveQueueItem(from: index, to: index - 1) } label: {
                        Image(systemName: "chevron.up")
                            .frame(width: 20, height: 24).contentShape(Rectangle())
                            .accessibilityLabel("Subir")
                    }.disabled(index == 0).help("Subir")
                    Button { player.moveQueueItem(from: index, to: index + 1) } label: {
                        Image(systemName: "chevron.down")
                            .frame(width: 20, height: 24).contentShape(Rectangle())
                            .accessibilityLabel("Bajar")
                    }.disabled(index == player.upcomingQueue.count - 1).help("Bajar")
                    Button { player.removeFromQueue(at: index) } label: {
                        Image(systemName: "xmark")
                            .frame(width: 20, height: 24).contentShape(Rectangle())
                            .accessibilityLabel("Quitar de la cola")
                    }.help("Quitar de la cola")
                }
            }
        }
        .buttonStyle(.plain)
        .font(.caption)
        .padding(.vertical, rowPadding)
        .padding(.horizontal, 8)
        .modifier(QueueRowHighlight(current: current, tint: accent.shown.color))
    }

    private func queueTrackLabel(_ track: Track) -> some View {
        HStack(spacing: 8) {
            ArtworkView(url: track.url, size: artworkSize, large: false, corner: 5)
                .id(track.id)
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                    .font(.caption).foregroundColor(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

private struct QueueRowHighlight: ViewModifier {
    let current: Bool
    let tint: Color
    @State private var hovered = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(current ? tint.opacity(0.12) : Color.primary.opacity(hovered ? 0.06 : 0)))
            .onHover { hovered = $0 }
    }
}
