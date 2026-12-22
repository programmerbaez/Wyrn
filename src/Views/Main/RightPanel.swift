// Panel derecho de Wyrm: cola de reproducción y listas. Compatible con macOS 12.
import SwiftUI

enum RightPanelTab: String {
    case queue, playlists
}

struct RightPanel: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    @Binding var tab: RightPanelTab
    let onCreatePlaylist: () -> Void
    let onSelectPlaylist: (Playlist.ID?) -> Void
    let onRemoveUnavailableTrack: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker("Panel", selection: $tab) {
                Text("Cola").tag(RightPanelTab.queue)
                Text("Listas").tag(RightPanelTab.playlists)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)
            Divider()
            if tab == .queue {
                PlaybackQueueView(player: player, accent: accent, embedded: true)
            } else {
                playlists
            }
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.ultraThinMaterial)
    }

    private var playlists: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView {
                VStack(alignment: .leading, spacing: 3) {
                    option("Biblioteca", id: nil)
                    ForEach(player.playlists) { playlist in
                        option(playlist.name, id: playlist.id)
                    }
                    if !player.unavailablePlaylistPaths.isEmpty {
                        Divider()
                        Text("Canciones fuera de la biblioteca")
                            .font(.caption).foregroundColor(.secondary)
                        ForEach(player.unavailablePlaylistPaths, id: \.self) { path in
                            Button { onRemoveUnavailableTrack(path) } label: {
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
            Button(action: onCreatePlaylist) {
                Label("Nueva lista", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(12)
    }

    private func option(_ title: String, id: Playlist.ID?) -> some View {
        let active = player.activePlaylistID == id
        return Button { onSelectPlaylist(id) } label: {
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
