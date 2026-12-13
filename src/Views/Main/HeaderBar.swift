// Música Local — HeaderBar
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Barra superior

struct HeaderBar: View {
    @EnvironmentObject var p: Player
    @EnvironmentObject var mini: MiniPlayerController
    let accent: AccentModel
    let onCreatePlaylist: () -> Void
    let onRemoveUnavailableTrack: (String) -> Void
    @State private var showingPlaylists = false
    @FocusState private var searching: Bool
    @ObservedObject private var audioOutput = AudioOutputMonitor.shared

    var body: some View {
        HStack(spacing: 12) {
            WindowControls()
            playlistButton
            Spacer(minLength: 0)
            outputIndicator
            Divider().frame(height: 20)
            Button { p.revealCurrent() } label: {
                Image(systemName: "scope").font(.system(size: 15))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .disabled(p.nowPlaying == nil)
            .help("Ir a la canción actual (⌘L)")

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Buscar", text: $p.query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .onSubmit {
                        resignFocus()
                        p.selectFirstIfNeeded()
                    }
                if !p.query.isEmpty {
                    Button { p.query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Borrar búsqueda")
                }
            }
            .padding(.horizontal, 8)
            .frame(minWidth: 156, maxWidth: 232, minHeight: 28)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .stroke(searching ? Color.accentColor : Color.primary.opacity(0.10),
                        lineWidth: searching ? 2 : 0.5))

            HStack(spacing: 4) {
                UpdateMenuButton()
                Button { mini.show() } label: {
                    Image(systemName: "pip.enter").frame(width: 28, height: 28)
                }
                .help("Abrir mini reproductor (⌥⌘M)")
                Button { openSettings() } label: {
                    Image(systemName: "gearshape").frame(width: 28, height: 28)
                }
                .help("Ajustes")
            }
            .font(.system(size: 15))
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var outputIndicator: some View {
        HStack(spacing: 4) {
            Image(systemName: audioOutput.output.icon)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
            Text(audioOutput.output.label)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .frame(maxWidth: 130, alignment: .leading)
        }
        .help("Salida de audio: \(audioOutput.output.detailLabel)")
        .accessibilityLabel("Salida de audio: \(audioOutput.output.detailLabel)")
    }

    private var playlistButton: some View {
        Button {
            showingPlaylists.toggle()
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(p.activePlaylist?.name ?? "Biblioteca")
                        .font(.system(size: 15, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                Group {
                    if p.isScanning && p.metaTotal > 0 {
                        HStack(spacing: 4) {
                            ProgressView().controlSize(.mini)
                            Text("Leyendo metadatos \(p.metaDone)/\(p.metaTotal)")
                        }
                    } else {
                        Text(p.visible.count == 1 ? "1 canción" : "\(p.visible.count) canciones")
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
            }
            .lineLimit(1)
            .frame(maxWidth: 200, alignment: .leading)
            .foregroundColor(.primary)
            .padding(.horizontal, 8)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(showingPlaylists ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .layoutPriority(1)
        .help("Elegir biblioteca o lista de reproducción")
        .accessibilityLabel("Listas de reproducción")
        .accessibilityValue(p.activePlaylist?.name ?? "Biblioteca")
        .popover(isPresented: $showingPlaylists, arrowEdge: .bottom) {
            playlistPopover
        }
    }

    private var playlistPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Listas de reproducción").font(.headline)
                Spacer()
                Button("Nueva lista…") {
                    showingPlaylists = false
                    onCreatePlaylist()
                }
            }
            Divider()
            playlistOption("Biblioteca", id: nil)
            if !p.playlists.isEmpty || !p.unavailablePlaylistPaths.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(p.playlists) { playlist in
                            playlistOption(playlist.name, id: playlist.id)
                        }
                        if !p.unavailablePlaylistPaths.isEmpty {
                            Divider()
                            Text("Canciones fuera de la biblioteca")
                                .font(.caption).foregroundColor(.secondary)
                            ForEach(p.unavailablePlaylistPaths, id: \.self) { path in
                                Button {
                                    showingPlaylists = false
                                    onRemoveUnavailableTrack(path)
                                } label: {
                                    Label("Quitar \(URL(fileURLWithPath: path).lastPathComponent)",
                                          systemImage: "minus.circle")
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
                                .help(path)
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(16)
        .frame(width: 325)
    }

    private func playlistOption(_ title: String, id: Playlist.ID?) -> some View {
        Button {
            p.selectPlaylist(id)
            showingPlaylists = false
        } label: {
            HStack {
                Image(systemName: id == nil ? "music.note.house" : "music.note.list")
                    .foregroundColor(.secondary)
                Text(title).lineLimit(1)
                Spacer()
                if p.activePlaylistID == id {
                    Image(systemName: "checkmark")
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
    }
}

/// Aplica la barra de título extendida exclusivamente a la ventana principal.
/// Los tres botones nativos se ocultan: la interfaz ofrece controles equivalentes.
/// NSViewRepresentable permite acceder a la NSWindow real sin APIs de macOS 13+.
