import SwiftUI
import AppKit

private enum WyrnHomePalette {
    static let secondary = Color(nsColor: .secondaryLabelColor)
}

struct WyrnSidebar: View {
    @Binding var selection: String
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 30, height: 30)
                        .accessibilityHidden(true)
                    Text("Wyrn")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(.primary)
                }
                .padding(.horizontal, 22)
                .padding(.top, 25)
                .padding(.bottom, 28)

                Group {
                    sidebarHeading("DESCUBRIR")
                    sidebarItem("Escuchar ahora", icon: "play.circle.fill", key: "Inicio")
                    sidebarItem("Explorar", icon: "square.grid.2x2", key: "Biblioteca")
                    }

                Group {
                    sidebarHeading("BIBLIOTECA")
                        .padding(.top, 25)
                    sidebarItem("Añadido recientemente", icon: "clock", key: "Recientes")
                    sidebarItem("Artistas", icon: "music.mic", key: "Artistas")
                    sidebarItem("Álbumes", icon: "square.stack", key: "Álbumes")
                    sidebarItem("Canciones", icon: "music.note", key: "Canciones")
                    sidebarItem("Géneros", icon: "guitars", key: "Géneros")
                }

            }
        }
        .frame(width: 240)
        .frame(maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .overlay(alignment: .trailing) {
            Rectangle().fill(Color.primary.opacity(0.08)).frame(width: 1)
        }
    }

    private func sidebarHeading(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .bold))
            .tracking(1.1)
            .foregroundColor(WyrnHomePalette.secondary)
            .padding(.horizontal, 23)
            .padding(.bottom, 7)
    }

    private func sidebarItem(_ title: String, icon: String, key: String) -> some View {
        let active = selection == key
        return Button { selection = key } label: {
            HStack(spacing: 11) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 19)
                Text(title).font(.system(size: 12.5, weight: active ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundColor(active ? accent.shown.color : .primary.opacity(0.78))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(active ? accent.shown.color.opacity(0.10) : .clear,
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10)
    }
}

struct WyrnHomeView: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    let onCreatePlaylist: () -> Void
    let onOpenAlbum: (Album) -> Void

    private struct AlbumCard: Identifiable {
        let id: String
        let title: String
        let artist: String
        let tracks: [Track]
        var firstTrack: Track? { tracks.first }
    }

    private var albums: [AlbumCard] {
        let groups = Dictionary(grouping: player.tracks.filter { !$0.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            "\($0.album.lowercased())|\(($0.albumArtist.isEmpty ? $0.artist : $0.albumArtist).lowercased())"
        }
        return groups.values.compactMap { tracks in
            guard let first = tracks.first else { return nil }
            return AlbumCard(id: first.id, title: first.album,
                             artist: first.albumArtist.isEmpty ? first.artist : first.albumArtist,
                             tracks: tracks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
        }
        .sorted {
            ($0.tracks.map(\.mtime).max() ?? 0) > ($1.tracks.map(\.mtime).max() ?? 0)
        }
    }

    /// Fija el orden aleatorio mientras se ve el inicio; "Mezclar" lo cambia.
    @State private var seed = Int.random(in: .min ... .max)

    private func shuffled<T>(_ items: [T], id: (T) -> String) -> [T] {
        func rank(_ item: T) -> Int {
            var hasher = Hasher()
            hasher.combine(seed)
            hasher.combine(id(item))
            return hasher.finalize()
        }
        return items.map { (rank($0), $0) }.sorted { $0.0 < $1.0 }.map { $0.1 }
    }

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 680
            let picks = Array(shuffled(albums, id: { $0.id }).prefix(7))
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 23 : 30) {
                    pageHeading
                    if let album = picks.first {
                        featuredBanner(album, compact: compact)
                    } else {
                        emptyWelcome
                    }
                    recentSection(fallback: Array(picks.dropFirst()), compact: compact)
                    playlistSection(compact: compact)
                    recommendedSongs(compact: compact)
                }
                .padding(.horizontal, compact ? 20 : 34)
                .padding(.top, compact ? 22 : 30)
                .padding(.bottom, 32)
                .frame(maxWidth: 1120, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
    }

    private var pageHeading: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.4)
                .foregroundColor(WyrnHomePalette.secondary)
            Text("Escuchar ahora")
                .font(.system(size: 31, weight: .bold))
                .foregroundColor(.primary)
        }
    }

    private func featuredBanner(_ album: AlbumCard, compact: Bool) -> some View {
        ZStack(alignment: .leading) {
            LinearGradient(colors: [accent.shown.color.opacity(0.30),
                                    accent.shown.color.opacity(0.62),
                                    accent.shown.color.opacity(0.88)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Mantiene legible el texto blanco aunque el acento sea claro.
            Color.black.opacity(0.45)
            HStack(spacing: 25) {
                if let track = album.firstTrack {
                    ArtworkView(url: track.url, size: 174, large: true, corner: 14,
                                fallbackURLs: album.tracks.dropFirst().map(\.url))
                        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
                }
                VStack(alignment: .leading, spacing: 11) {
                    Text("ÁLBUM DESTACADO")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.5)
                        .foregroundColor(.white.opacity(0.72))
                    Text(album.title)
                        .font(.system(size: compact ? 20 : 27, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                    Text(album.artist.isEmpty ? "Artista desconocido" : album.artist)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.82))
                    HStack(spacing: 7) {
                        featureBadge("Audio local")
                        featureBadge("\(album.tracks.count) canciones")
                    }
                    HStack(spacing: 10) {
                        Button { play(album) } label: {
                            Label("Reproducir", systemImage: "play.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(accent.shown.onColor)
                                .padding(.horizontal, 17)
                                .padding(.vertical, 10)
                                .background(accent.shown.color, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Button(action: onCreatePlaylist) {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 34, height: 34)
                                .background(.white.opacity(0.16), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Crear una lista de reproducción")
                    }
                    .padding(.top, 3)
                }
                Spacer(minLength: 0)
            }
            .padding(25)
        }
        .frame(height: 238)
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
    }

    private func featureBadge(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 9, weight: .medium))
            .foregroundColor(.white.opacity(0.86))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(.white.opacity(0.13), in: Capsule())
    }

    private var emptyWelcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tu próxima canción favorita empieza aquí")
                .font(.system(size: 22, weight: .semibold))
            Text(player.isScanning ? "Estamos preparando tu biblioteca…" : "Añade una carpeta de música desde Ajustes para descubrir tus álbumes.")
                .font(.system(size: 13))
                .foregroundColor(.secondary)
            if !player.isScanning {
                Button { openSettings() } label: {
                    Label("Elegir carpeta de música", systemImage: "folder")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent.shown.color)
            }
        }
        .padding(25)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 18))
    }

    private func recommendedAlbums(_ picks: [AlbumCard], compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionHeading("Álbumes recomendados", action: reshuffle, actionTitle: "Mezclar")
            if picks.isEmpty {
                Text("Añade más álbumes para recibir recomendaciones.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                    .padding(.vertical, 12)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 17) {
                        ForEach(picks) { album in
                            albumTile(album, compact: compact).frame(width: compact ? 126 : 138, alignment: .leading)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
    }

    /// Últimos 6 álbumes escuchados en esta sesión; sin historial, recomendaciones.
    private func recentSection(fallback: [AlbumCard], compact: Bool) -> some View {
        let all = albums
        var recent: [AlbumCard] = []
        for id in player.history.reversed() where recent.count < 6 {
            if let album = all.first(where: { $0.tracks.contains { $0.id == id } }),
               !recent.contains(where: { $0.id == album.id }) {
                recent.append(album)
            }
        }
        return Group {
            if recent.isEmpty {
                recommendedAlbums(fallback, compact: compact)
            } else {
                VStack(alignment: .leading, spacing: 15) {
                    Text("Reproducido recientemente").font(.title2.weight(.bold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 17) {
                            ForEach(recent) { album in
                                albumTile(album, compact: compact)
                                    .frame(width: compact ? 126 : 138, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }
    }

    private func recommendedSongs(compact: Bool) -> some View {
        let songs = Array(shuffled(player.tracks, id: { $0.id }).prefix(6))
        return VStack(alignment: .leading, spacing: 15) {
            sectionHeading("Canciones recomendadas", action: reshuffle, actionTitle: "Mezclar")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: compact ? 1 : 2),
                      alignment: .leading, spacing: 8) {
                ForEach(songs) { track in songTile(track) }
            }
        }
    }

    private func songTile(_ track: Track) -> some View {
        Button {
            player.selectPlaylist(nil)
            player.playFromLibrary(track)
        } label: {
            HStack(spacing: 11) {
                ArtworkView(url: track.url, size: 46, corner: 7)
                    .id(track.id)
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title).font(.system(size: 12, weight: .semibold)).foregroundColor(.primary).lineLimit(1)
                    Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                        .font(.system(size: 10.5)).foregroundColor(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 11)).foregroundColor(accent.shown.color)
            }
            .padding(8)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Reproducir \(track.title)")
    }

    private func reshuffle() {
        seed = Int.random(in: .min ... .max)
    }

    private func albumTile(_ album: AlbumCard, compact: Bool) -> some View {
        Button {
            onOpenAlbum(Album(title: album.title, artist: album.artist, tracks: album.tracks))
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                if let track = album.firstTrack {
                    ArtworkView(url: track.url, size: 126, large: false, corner: 11,
                                fallbackURLs: album.tracks.dropFirst().map(\.url))
                        .frame(maxWidth: .infinity)
                        .id(track.id)
                }
                Text(album.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(album.artist.isEmpty ? "Artista desconocido" : album.artist)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Abrir \(album.title)")
    }

    private func playlistSection(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 15) {
            sectionHeading("Listas recomendadas", action: onCreatePlaylist, actionTitle: "Nueva lista")
            if player.playlists.isEmpty {
                Text("Crea una lista y organiza tus canciones favoritas.")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
            } else {
                LazyVGrid(columns: compact ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                    ForEach(Array(shuffled(player.playlists, id: { "\($0.id)" }).prefix(4))) { playlist in
                        playlistTile(playlist)
                    }
                }
            }
        }
    }

    private func playlistTile(_ playlist: Playlist) -> some View {
        let first = playlist.trackPaths.lazy.compactMap { path in player.tracks.first { $0.id == path } }.first
        return Button {
            player.selectPlaylist(playlist.id)
            if let track = first { player.playFromLibrary(track) }
        } label: {
            HStack(spacing: 13) {
                if let track = first {
                    ArtworkView(url: track.url, size: 58, corner: 9)
                } else {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(accent.shown.color.opacity(0.10))
                        .frame(width: 58, height: 58)
                        .overlay(Image(systemName: "music.note.list").foregroundColor(accent.shown.color))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(playlist.name).font(.system(size: 12, weight: .semibold)).foregroundColor(.primary).lineLimit(1)
                    Text("\(playlist.trackPaths.count) canciones").font(.system(size: 10.5)).foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 11)).foregroundColor(accent.shown.color)
            }
            .padding(11)
            .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func sectionHeading(_ title: String, action: @escaping () -> Void, actionTitle: String = "Ver todo") -> some View {
        HStack {
            Text(title).font(.system(size: 18, weight: .bold)).foregroundColor(.primary)
            Spacer()
            Button(actionTitle, action: action)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(accent.shown.color)
                .buttonStyle(.plain)
        }
    }

    private func play(_ album: AlbumCard) {
        player.playAlbum(Album(title: album.title, artist: album.artist, tracks: album.tracks))
    }
}
