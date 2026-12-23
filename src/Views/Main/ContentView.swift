// Música Local — ContentView
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Vista principal

struct ContentView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var p: Player
    let accent: AccentModel
    @State private var creatingPlaylist = false
    @State private var playlistName = ""
    @State private var creationError: String?
    @State private var playlistError: String?
    @State private var showingLyrics = false
    @State private var selectedSection = "Inicio"
    @State private var showingGroupTracks = false
    @State private var metadataTrack: Track?
    @State private var showingRightPanel = false
    @State private var openAlbum: Album?
    @AppStorage("hiddenColumns") private var hiddenColumns = ""

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar(accent: accent, showingPlaylists: showingRightPanel,
                      togglePlaylists: { showingRightPanel.toggle() })
            Divider()
            PlayerBar(p: p, clock: p.clock, accent: accent, showingLyrics: $showingLyrics,
                      showingQueue: showingRightPanel,
                      toggleQueue: { showingRightPanel.toggle() })
            Divider()

            HStack(spacing: 0) {
                WyrnSidebar(selection: Binding(get: { selectedSection },
                                             set: { openAlbum = nil; showingGroupTracks = false; selectedSection = $0 }), player: p, accent: accent)
                Divider()
                Group {
                    if showingLyrics, let track = p.nowPlaying {
                        LyricsPlayerView(track: track, clock: p.clock, accent: accent, isPlaying: p.isPlaying,
                                         position: { p.currentPosition }, seek: p.seek)
                            .id(track.id)
                    } else if let album = openAlbum {
                        AlbumDetailView(player: p, accent: accent, album: album) { openAlbum = nil }
                            .id(album.id)
                    } else if selectedSection == "Inicio" {
                        WyrnHomeView(player: p, accent: accent, onCreatePlaylist: beginPlaylistCreation,
                                     onOpenAlbum: { openAlbum = $0 })
                    } else if let kind = browsingKind, !showingGroupTracks {
                        LibraryBrowserView(kind: kind, tracks: p.libraryBrowseTracks,
                                           folder: p.folderURL, selection: p.libraryFilter) { group in
                            if kind == .album, let group = group {
                                openAlbum = Album(group: group, library: p.libraryBrowseTracks)
                            } else {
                                p.setLibraryFilter(group)
                                showingGroupTracks = true
                            }
                        }
                        .id(kind)
                    } else if selectedSection == "Radio" {
                        VStack(spacing: 10) {
                            Image(systemName: "dot.radiowaves.left.and.right")
                                .font(.system(size: 38)).foregroundColor(.secondary)
                            Text("Radio no disponible")
                                .font(.title2.weight(.semibold))
                            Text("Wyrn está diseñado para reproducir tu colección de música local.")
                                .font(.callout).foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 360)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let playlist = p.activePlaylist,
                              playlist.trackPaths.count == p.unavailablePlaylistPaths.count {
                        emptyPlaylist(playlist)
                    } else if p.tracks.isEmpty {
                        emptyState
                    } else {
                        libraryList
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                if showingRightPanel {
                    Divider()
                    RightPanel(player: p, accent: accent,
                               onCreatePlaylist: beginPlaylistCreation,
                               onSelectPlaylist: openPlaylist) { path in
                        editPlaylist { try p.removeFromActivePlaylist(path: path) }
                    }
                }
            }
        }
        .foregroundColor(scheme == .light ? AppearancePalette.charcoal : .primary)
        .background(AccentBackground())
        .background(MainWindowChrome(player: p))
        .symbolRenderingMode(.hierarchical)
        .appAccent(accent)
        .frame(minWidth: 780, idealWidth: 1120, minHeight: 560, idealHeight: 760)
        .onChange(of: p.nowPlaying?.id) { if $0 == nil { showingLyrics = false } }
        .onChange(of: p.scrollRequest) { if $0?.revealLibrary == true { showingLyrics = false; showLibraryResults() } }
        .onChange(of: p.activePlaylistID) { _ in
            showingLyrics = false
        }
        .onChange(of: p.query) { _ in showingLyrics = false; showLibraryResults() }
        .onChange(of: selectedSection) { section in
            switch section {
            case "Artistas", "Álbumes", "Géneros":
                showingGroupTracks = false
                p.selectPlaylist(nil)
                p.setLibraryFilter(nil)
            case "Biblioteca", "Canciones", "Recientes", "Listas":
                p.selectPlaylist(nil)
                p.setLibraryFilter(nil)
            default:
                break
            }
        }
        .onChange(of: p.libraryFilter) { _ in showingLyrics = false }
        .sheet(isPresented: $creatingPlaylist) { playlistForm }
        .sheet(item: $metadataTrack) { track in
            MetadataEditorView(track: track, player: p, accent: accent)
        }
        .alert("No se pudo actualizar la lista", isPresented: Binding(
            get: { playlistError != nil },
            set: { if !$0 { playlistError = nil } }
        )) {
            Button("Aceptar", role: .cancel) { playlistError = nil }
        } message: {
            Text(playlistError ?? "")
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { resignFocus() }
        }
    }

    /// Secciones que muestran su cuadrícula dentro de la ventana principal.
    private var browsingKind: LibraryGroup.Kind? {
        switch selectedSection {
        case "Artistas": return .artist
        case "Álbumes": return .album
        case "Géneros": return .genre
        default: return nil
        }
    }

    private func browse(_ kind: LibraryGroup.Kind) {
        showingLyrics = false
        openAlbum = nil
        showingGroupTracks = false
        p.setLibraryFilter(nil)
        selectedSection = kind.title
    }

    private func openPlaylist(_ id: Playlist.ID?) {
        showingLyrics = false
        openAlbum = nil
        p.endAlbumPlayback()
        p.selectPlaylist(id)
        selectedSection = id == nil ? "Biblioteca" : "Lista"
    }

    private func showLibraryResults() {
        openAlbum = nil
        if p.activePlaylistID == nil { selectedSection = "Biblioteca" }
        else { selectedSection = "Lista" }
    }

    private func beginPlaylistCreation() {
        playlistName = ""
        creationError = nil
        creatingPlaylist = true
    }

    private var playlistForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Nueva lista de reproducción", systemImage: "music.note.list")
                .font(.headline)
            TextField("Nombre de la lista", text: $playlistName)
                .textFieldStyle(.roundedBorder)
                .onSubmit(createPlaylist)
            if let error = creationError {
                Text(error).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancelar") { creatingPlaylist = false }
                    .keyboardShortcut(.cancelAction)
                Button("Crear", action: createPlaylist)
                    .keyboardShortcut(.defaultAction)
                    .disabled(playlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func createPlaylist() {
        do {
            try p.createPlaylist(named: playlistName)
            creatingPlaylist = false
            selectedSection = "Lista"
        } catch {
            creationError = error.localizedDescription
        }
    }

    private func editPlaylist(_ edit: () throws -> Void) {
        do { try edit() }
        catch { playlistError = error.localizedDescription }
    }

    private func emptyPlaylist(_ playlist: Playlist) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "music.note.list")
                .font(.system(size: 40)).foregroundColor(.secondary)
            Text(playlist.trackPaths.isEmpty ? "Esta lista está vacía" : "No hay canciones disponibles")
                .font(.title2.weight(.semibold))
            if playlist.trackPaths.isEmpty {
                Text("Desde la biblioteca, haz clic secundario en una canción y elige «Añadir a una lista».")
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
            }
            Button("Volver a la biblioteca") { openPlaylist(nil) }
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var libraryList: some View {
        GeometryReader { geo in
            let cols = ColumnLayout(total: geo.size.width, hidden: TrackColumn.hidden(from: hiddenColumns))
            VStack(spacing: 0) {
                if let filter = p.libraryFilter {
                    HStack(spacing: 8) {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .foregroundColor(.secondary)
                        Text(filter.title)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                        Button(browsingKind.map { "Volver a \($0.title.lowercased())" } ?? "Quitar filtro") {
                            p.setLibraryFilter(nil)
                            showingGroupTracks = false
                        }
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    Divider()
                }
                ColumnHeader(cols: cols, openBrowser: browse)
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(p.visible.enumerated()), id: \.element.id) { i, t in
                                TrackRow(track: t,
                                         index: i,
                                         cols: cols,
                                         isCurrent: p.nowPlaying?.id == t.id,
                                         isPlaying: p.isPlaying,
                                         isSelected: p.selectedID == t.id,
                                         accent: accent)
                                    .onTapGesture(count: 2) {
                                        resignFocus()
                                        p.selectedID = t.id
                                        p.playFromLibrary(t)
                                    }
                                    .onTapGesture {
                                        resignFocus()
                                        p.selectedID = t.id
                                    }
                                    .contextMenu {
                                        Button { p.playFromLibrary(t) } label: {
                                            Label("Reproducir", systemImage: "play.fill")
                                        }
                                        Button { p.playNext(t) } label: {
                                            Label("Reproducir a continuación", systemImage: "text.line.first.and.arrowtriangle.forward")
                                        }
                                        Button { p.addToQueue(t) } label: {
                                            Label("Añadir a la cola", systemImage: "text.badge.plus")
                                        }
                                        if !p.playlists.isEmpty {
                                            Menu("Añadir a una lista") {
                                                ForEach(p.playlists) { playlist in
                                                    Button(playlist.name) {
                                                        editPlaylist { try p.addToPlaylist(t, playlistID: playlist.id) }
                                                    }
                                                    .disabled(playlist.trackPaths.contains(t.id))
                                                }
                                            }
                                        }
                                        if p.activePlaylistID != nil {
                                            Button {
                                                editPlaylist { try p.removeFromActivePlaylist(path: t.id) }
                                            } label: {
                                                Label("Quitar de esta lista", systemImage: "minus.circle")
                                            }
                                        }
                                        Divider()
                                        Button { metadataTrack = t } label: {
                                            Label("Actualizar metadatos…", systemImage: "music.note.list")
                                        }
                                        Button { NSWorkspace.shared.activateFileViewerSelecting([t.url]) } label: {
                                            Label("Mostrar en Finder", systemImage: "folder")
                                        }
                                    }
                            }
                        }
                    }
                    .overlay {
                        if p.visible.isEmpty { noResults }
                    }
                    .onAppear {
                        if let request = p.scrollRequest, request.revealLibrary {
                            proxy.scrollTo(request.id, anchor: .center)
                        }
                    }
                    .onChange(of: p.scrollRequest) { req in
                        guard let req = req else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(req.id, anchor: req.center ? .center : nil)
                        }
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            if p.isScanning {
                ProgressView()
                Text("Buscando canciones…").foregroundColor(.secondary)
            } else if let missing = p.missingFolder {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40)).foregroundColor(.orange)
                Text("No se encontró la carpeta guardada").font(.title2.weight(.semibold))
                Text(missing).font(.caption).foregroundColor(.secondary)
                    .lineLimit(1).truncationMode(.middle).padding(.horizontal, 40)
                chooseButton
            } else {
                Image(systemName: "music.note.house")
                    .font(.system(size: 40)).foregroundColor(.secondary)
                Text(p.folderURL == nil ? "Tu biblioteca está vacía" : "No hay canciones en esta carpeta")
                    .font(.title2.weight(.semibold))
                Text("Elige una carpeta con tu música para empezar.")
                    .foregroundColor(.secondary)
                chooseButton
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chooseButton: some View {
        Button { openSettings() } label: {
            Label("Configurar carpeta en Ajustes…", systemImage: "gearshape")
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .padding(.top, 8)
    }

    private var noResults: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 40)).foregroundColor(.secondary)
            Text("Sin resultados").font(.title2.weight(.semibold))
            Text(p.query.isEmpty ? "No hay canciones para este filtro." : "No hay coincidencias para “\(p.query)”.")
                .foregroundColor(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if !p.query.isEmpty {
                Button("Borrar búsqueda") { p.query = "" }
                    .padding(.top, 8)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

