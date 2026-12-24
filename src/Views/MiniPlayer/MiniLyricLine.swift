// Letra del mini reproductor: línea actual y siguiente, sincronizadas.
import SwiftUI

struct MiniLyricLine: View {
    let player: Player
    @ObservedObject var clock: PlaybackClock
    @ObservedObject var accent: AccentModel
    let track: Track
    var large = false
    @AppStorage("lyricsOffsets") private var offsets = Data()
    @State private var lyrics: Lyrics?
    @State private var status = "Buscando la letra…"

    var body: some View {
        VStack(spacing: large ? 14 : 3) {
            if let lyrics = lyrics, lyrics.hasTiming {
                let time = player.currentPosition
                    - Double(LyricsOffsets.steps(in: offsets, trackID: track.id)) / 4
                let index = lyrics.lineIndex(at: time)
                let next = (index ?? -1) + 1
                Text(index.map { lyrics.lines[$0].text } ?? "♪")
                    .font(.system(size: large ? 21 : 14, weight: .semibold))
                    .foregroundColor(accent.shown.color)
                    .lineLimit(large ? 5 : 2)
                if next < lyrics.lines.count {
                    Text(lyrics.lines[next].text)
                        .font(.system(size: large ? 13 : 11))
                        .foregroundColor(.secondary)
                        .lineLimit(large ? 3 : 1)
                }
            } else {
                Text(status).font(.caption).foregroundColor(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: track.id) {
            lyrics = nil
            status = "Buscando la letra…"
            let duration = clock.duration > 0 ? clock.duration : track.duration
            do {
                let result = try await LyricsStore.shared.lyrics(for: track, duration: duration, refresh: false)
                try Task.checkCancellation()
                switch result {
                case let .lyrics(found):
                    lyrics = found
                    status = "Esta letra no está sincronizada."
                case .instrumental: status = "Pista instrumental"
                case .unavailable: status = "No se encontró la letra."
                case .missingMetadata: status = "Faltan el título o el artista."
                }
            } catch {
                if !Task.isCancelled { status = "No se pudo consultar la letra." }
            }
        }
    }
}
