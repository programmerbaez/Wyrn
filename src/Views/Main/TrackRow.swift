// Música Local — TrackRow
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Fila de canción

struct TrackRow: View {
    @Environment(\.colorScheme) private var scheme
    let track: Track
    let index: Int
    let cols: ColumnLayout
    let isCurrent: Bool
    let isPlaying: Bool
    let isSelected: Bool
    let accent: AccentModel

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                ArtworkView(url: track.url, size: 34, large: false, corner: 5)
                if isCurrent {
                    RoundedRectangle(cornerRadius: 5).fill(Color.black.opacity(0.45))
                    Image(systemName: isPlaying ? "speaker.wave.2.fill" : "speaker.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .accessibilityLabel(isPlaying ? "En reproducción" : "En pausa")
                }
            }
            .frame(width: 34, height: 34)

            Text(track.title)
                // El título conserva el color de texto normal; solo el fondo
                // y el indicador lateral adoptan el color de la carátula.
                .foregroundColor(scheme == .light ? AppearancePalette.charcoal : .primary)
                .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(width: cols.title, alignment: .leading)

            if cols.shows(.artist) {
                Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                    .foregroundColor(track.artist.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: cols.artist, alignment: .leading)
            }

            if cols.shows(.album) {
                Text(track.album.isEmpty ? "Álbum desconocido" : track.album)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: cols.album, alignment: .leading)
            }

            if cols.shows(.genre) {
                Text(track.genre.isEmpty ? "Sin género" : track.genre)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(width: cols.genre, alignment: .leading)
            }

            if cols.shows(.duration) {
                Text(track.duration > 0 ? fmt(track.duration) : "—")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                    .frame(width: 80, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background {
            if isCurrent {
                CurrentTrackTint(accent: accent)
            }
            if isSelected {
                Color(nsColor: .selectedContentBackgroundColor).opacity(isCurrent ? 0.10 : 0.17)
            } else if !isCurrent && index % 2 == 0 {
                Color.primary.opacity(0.035)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay(alignment: .leading) {
            if isCurrent { CurrentTrackLeadingLine(accent: accent) }
        }
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

}

private struct CurrentTrackTint: View {
    @ObservedObject var accent: AccentModel

    var body: some View {
        accent.shown.color.opacity(0.13)
    }
}

private struct CurrentTrackLeadingLine: View {
    @ObservedObject var accent: AccentModel

    var body: some View {
        Capsule().fill(accent.shown.color).frame(width: 3, height: 26)
    }
}
