// Panel derecho de Wyrm: cola arriba y lista de reproducción abajo. Compatible con macOS 12.
import SwiftUI

struct RightPanel: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    let onCreatePlaylist: () -> Void
    let onSelectPlaylist: (Playlist.ID?) -> Void
    let onRemoveTrack: (String) -> Void
    @State private var showingMenu = false
    @AppStorage("queueSectionCollapsed") private var queueCollapsed = false
    @AppStorage("playlistSectionCollapsed") private var playlistCollapsed = false

    var body: some View {
        VStack(spacing: 0) {
            // Como en VS Code: una sección plegada queda reducida a su encabezado
            // (la cola arriba, la lista abajo) y la otra ocupa el resto.
            // Si ambas están plegadas, los dos encabezados se agrupan abajo.
            if queueCollapsed && playlistCollapsed {
                Spacer(minLength: 0)
                Divider()
            }
            queueHeader
            if !queueCollapsed {
                PlaybackQueueView(player: player, accent: accent, embedded: true)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
            }
            Divider()
            playlistHeader
            if !playlistCollapsed {
                playlistSongs
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
            }
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity)
        .background(.ultraThinMaterial)
    }

    private var queueHeader: some View {
        HStack(spacing: 8) {
            Text("Cola de reproducción")
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(1)
            Spacer(minLength: 0)
            if !queueCollapsed && !player.upcomingQueue.isEmpty {
                Button("Vaciar") { player.clearQueue() }
                    .controlSize(.small)
                    .help("Vaciar la cola manual")
            }
            collapseButton($queueCollapsed, name: "la cola")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var playlistHeader: some View {
        HStack(spacing: 8) {
            Button { showingMenu.toggle() } label: {
                HStack(spacing: 6) {
                    Text(player.playingAlbum?.title ?? player.activePlaylist?.name ?? "Biblioteca")
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Cambiar de lista de reproducción")
            .popover(isPresented: $showingMenu, arrowEdge: .top) { playlistMenu }
            Spacer(minLength: 0)
            collapseButton($playlistCollapsed, name: "la lista")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func collapseButton(_ collapsed: Binding<Bool>, name: String) -> some View {
        let title = (collapsed.wrappedValue ? "Mostrar " : "Minimizar ") + name
        return Button { collapsed.wrappedValue.toggle() } label: {
            Image(systemName: collapsed.wrappedValue ? "chevron.right" : "chevron.down")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private var playlistMenu: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    option("Biblioteca", id: nil)
                    ForEach(player.playlists) { playlist in
                        option(playlist.name, id: playlist.id)
                    }
                }
            }
            .frame(height: min(220, CGFloat(player.playlists.count + 1) * 34))
            Divider()
            Button {
                showingMenu = false
                onCreatePlaylist()
            } label: {
                Label("Nueva lista", systemImage: "plus")
            }
        }
        .padding(12)
        .frame(width: 250)
    }

    private var playlistSongs: some View {
        let album = player.playingAlbum
        let playlist = album == nil ? player.activePlaylist : nil
        let byID = Dictionary(player.tracks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let paths = album?.tracks.map(\.id) ?? playlist?.trackPaths ?? player.tracks.map(\.id)
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if paths.isEmpty {
                    Text(playlist == nil ? "La biblioteca está vacía." : "Esta lista está vacía.")
                        .font(.caption).foregroundColor(.secondary)
                }
                ForEach(paths, id: \.self) { path in
                    if let track = byID[path] {
                        songRow(track)
                    } else {
                        Button { onRemoveTrack(path) } label: {
                            Label("Quitar \(URL(fileURLWithPath: path).lastPathComponent)",
                                  systemImage: "minus.circle")
                                .font(.caption)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        .help("No está en la biblioteca: \(path)")
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    private func songRow(_ track: Track) -> some View {
        let current = player.nowPlaying?.id == track.id
        return Button {
            if let album = player.playingAlbum { player.playAlbum(album, startingAt: track) }
            else { player.playFromLibrary(track) }
        } label: {
            HStack(spacing: 8) {
                ArtworkView(url: track.url, size: 36, large: false, corner: 5)
                    .id(track.id)
                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                        .font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
            .background(current ? accent.shown.color.opacity(0.12) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Reproducir: \(track.title)")
        .contextMenu {
            Button("Reproducir a continuación") { player.playNext(track) }
            Button("Añadir a la cola") { player.addToQueue(track) }
            if player.playingAlbum == nil && player.activePlaylist != nil {
                Button("Quitar de esta lista") { onRemoveTrack(track.id) }
            }
        }
    }

    private func option(_ title: String, id: Playlist.ID?) -> some View {
        let active = player.activePlaylistID == id
        return Button {
            showingMenu = false
            onSelectPlaylist(id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: id == nil ? "music.note.house" : "music.note.list")
                    .frame(width: 18)
                    .foregroundColor(.secondary)
                Text(title).lineLimit(1)
                Spacer(minLength: 0)
                if active {
                    Image(systemName: "checkmark").foregroundColor(accent.shown.color)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(active ? accent.shown.color.opacity(0.10) : .clear,
                        in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
    }
}
