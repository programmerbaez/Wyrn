// Vista de un álbum: carátula, título, artista y canciones. Compatible con macOS 12.
import SwiftUI

struct AlbumDetailView: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel
    let album: Album
    let onBack: () -> Void

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                Button(action: onBack) { Label("Volver", systemImage: "chevron.left") }
                    .buttonStyle(.plain)
                    .foregroundColor(accent.shown.color)
                    .padding(.bottom, 14)
                header.padding(.bottom, 18)
                Divider()
                ForEach(album.tracks) { track in row(track) }
            }
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .textBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 18) {
            if let first = album.tracks.first {
                ArtworkView(url: first.url, size: 160, large: true, corner: 10,
                            fallbackURLs: album.tracks.dropFirst().map(\.url))
                    .id(first.id)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text(album.title).font(.title.weight(.bold)).lineLimit(3)
                Text(album.artist).font(.title3).foregroundColor(.secondary).lineLimit(2)
                Text(album.tracks.count == 1 ? "1 canción" : "\(album.tracks.count) canciones")
                    .font(.caption).foregroundColor(.secondary)
                Button { player.playAlbum(album) } label: {
                    Label("Reproducir", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(accent.shown.onColor)
                        .padding(.horizontal, 17)
                        .padding(.vertical, 9)
                        .background(accent.shown.color, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func row(_ track: Track) -> some View {
        let current = player.nowPlaying?.id == track.id
        return Button { player.playAlbum(album, startingAt: track) } label: {
            HStack(spacing: 12) {
                Image(systemName: current ? "speaker.wave.2.fill" : "music.note")
                    .foregroundColor(current ? accent.shown.color : .secondary)
                    .frame(width: 22)
                Text(track.title).lineLimit(1)
                Spacer(minLength: 0)
                Text(track.duration > 0 ? fmt(track.duration) : "—")
                    .monospacedDigit().foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 9)
            .background(current ? accent.shown.color.opacity(0.12) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Reproducir a continuación") { player.playNext(track) }
            Button("Añadir a la cola") { player.addToQueue(track) }
        }
    }
}
