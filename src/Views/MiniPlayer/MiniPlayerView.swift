// Música Local — MiniPlayerView
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

struct MiniVisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct MiniPlayerView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("visualizerStyle") private var visualizerStyleRaw = VisualizerStyle.bars.rawValue
    @ObservedObject var player: Player
    @ObservedObject var clock: PlaybackClock
    @ObservedObject var accent: AccentModel
    @ObservedObject var controller: MiniPlayerController
    @State private var showQueueFromMenu = false

    var body: some View {
        VStack(spacing: 0) {
            // Controles de ventana en la esquina superior izquierda del panel,
            // separados de la carátula para no tapar la imagen del álbum.
            HStack(spacing: 8) {
                WindowControls(mini: controller)
                Spacer(minLength: 0)
                lyricsButton
                PlaybackQueueButton(player: player, accent: accent)
                Button { openSettings() } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Abrir Configuración")
                .accessibilityLabel("Abrir Configuración")
                toggleSizeButton
                Button { controller.returnToMain() } label: {
                    Image(systemName: "rectangle.on.rectangle")
                        .font(.system(size: 12))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help("Volver al reproductor")
                .accessibilityLabel("Volver al reproductor")
                returnButton
            }
            .padding(.horizontal, controller.expanded ? 16 : 12)
            .frame(height: 36)
            Divider()

            ZStack(alignment: .top) {
                if controller.expanded {
                    expandedBody.transition(.opacity)
                } else {
                    compactBody.transition(.opacity)
                }
            }
        }
        .foregroundColor(scheme == .light ? AppearancePalette.charcoal : .primary)
        .background(GlassBackdrop(accent: accent))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.5))
        .padding(7)
        .symbolRenderingMode(.hierarchical)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: controller.expanded)
    }

    private var compactBody: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                cover(78)
                VStack(alignment: .leading, spacing: 8) {
                    compactSongText
                    HStack(spacing: 8) {
                        transport
                        Spacer(minLength: 0)
                        volumeControls(compact: true)
                    }
                }
            }
            if visualizerStyleRaw != VisualizerStyle.off.rawValue {
                AudioLevelVisualizer(clock: clock, tint: accent.shown.color)
                    .frame(height: 18)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // Solo el reloj observa los cambios frecuentes de progreso.
    // El modo compacto no muestra barra: tiempo actual / duración junto al título.
    private var compactSongText: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(player.nowPlaying?.title ?? "Nada en reproducción")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                CompactPlaybackTime(clock: clock)
            }
            trackDetails
        }
    }

    private var expandedBody: some View {
        HStack(spacing: 16) {
            cover(218)
            VStack(alignment: .leading, spacing: 12) {
                songText
                MiniProgress(player: player, clock: clock, showTimes: true, tint: accent.shown.color)
                transport.frame(maxWidth: .infinity)
                volumeControls(compact: false)
                if visualizerStyleRaw != VisualizerStyle.off.rawValue {
                    AudioLevelVisualizer(clock: clock, tint: accent.shown.color)
                        .frame(height: 23)
                }
            }
        }
        .padding(16)
    }

    private func volumeControls(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Button { player.toggleMute() } label: {
                Image(systemName: player.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: compact ? 11 : 13))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Silenciar / activar sonido")
            .accessibilityLabel(player.volume < 0.01 ? "Activar sonido" : "Silenciar")
            Slider(value: $player.volume, in: 0...1)
                .controlSize(.small)
                .tint(accent.shown.color)
                .frame(width: compact ? 78 : nil)
                .accessibilityLabel("Volumen")
        }
    }

    private var songText: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(player.nowPlaying?.title ?? "Nada en reproducción")
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
            trackDetails
        }
    }

    @ViewBuilder private var trackDetails: some View {
        if let track = player.nowPlaying {
            Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                .font(.system(size: controller.expanded ? 13 : 12))
                .lineLimit(1)
            Text(track.album.isEmpty ? "Álbum desconocido" : track.album)
                .font(.system(size: controller.expanded ? 12 : 11))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
    }

    private func cover(_ size: CGFloat) -> some View {
        ArtworkView(url: player.nowPlaying?.url, size: size, large: true, corner: controller.expanded ? 10 : 6)
            .id(player.nowPlaying?.id)
            .shadow(color: .black.opacity(0.15), radius: controller.expanded ? 8 : 3, y: 2)
    }

    private var transport: some View {
        HStack(spacing: controller.expanded ? 24 : 12) {
            Button { player.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: controller.expanded ? 19 : 15))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel("Anterior")
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: controller.expanded ? 28 : 21))
                    .frame(width: 32, height: controller.expanded ? 36 : 28).contentShape(Rectangle())
            }
            .accessibilityLabel(player.isPlaying ? "Pausar" : "Reproducir")
            Button { player.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: controller.expanded ? 19 : 15))
                    .frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .accessibilityLabel("Siguiente")
        }
        .buttonStyle(.plain)
        .disabled(player.nowPlaying == nil && player.tracks.isEmpty)
    }

    private var toggleSizeButton: some View {
        Button { controller.expanded.toggle() } label: {
            Image(systemName: controller.expanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .help(controller.expanded ? "Vista compacta" : "Vista ampliada")
        .accessibilityLabel(controller.expanded ? "Vista compacta" : "Vista ampliada")
    }

    private var lyricsButton: some View {
        Button { controller.toggleLyrics() } label: {
            PlaybackPanelLabel(title: "Letras", icon: controller.showsLyrics ? "quote.bubble.fill" : "quote.bubble",
                               isPresented: controller.showsLyrics)
        }
        .buttonStyle(.plain)
        .disabled(player.nowPlaying == nil)
        .help(controller.showsLyrics ? "Ocultar letras" : "Abrir letras de la canción")
        .accessibilityLabel("Letras de la canción")
    }

    private var returnButton: some View {
        Menu {
            Button("Cola de reproducción") { showQueueFromMenu = true }
            Button("Letras de la canción") { controller.showLyrics() }
                .disabled(player.nowPlaying == nil)
            Divider()
            Button("Volver al reproductor") { controller.returnToMain() }
            Button(controller.expanded ? "Vista compacta" : "Vista ampliada") { controller.expanded.toggle() }
            Divider()
            Toggle("Mantener encima de otras ventanas", isOn: $controller.alwaysOnTop)
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 14))
                .frame(width: 20, height: 20)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Opciones del mini reproductor")
        .accessibilityLabel("Opciones del mini reproductor")
        .popover(isPresented: $showQueueFromMenu, arrowEdge: .bottom) {
            PlaybackQueueView(player: player, accent: accent)
        }
    }
}

struct MiniLyricsView: View {
    @ObservedObject var player: Player
    @ObservedObject var accent: AccentModel

    var body: some View {
        Group {
            if let track = player.nowPlaying {
                LyricsPlayerView(track: track, clock: player.clock, accent: accent, isPlaying: player.isPlaying,
                                 position: { player.currentPosition }, seek: player.seek, compact: true)
                    .id(track.id)
            } else {
                Text("Nada en reproducción")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(GlassBackdrop(accent: accent))
    }
}

/// El progreso observa exclusivamente PlaybackClock, sin refrescar la lista.

/// Solo se actualiza cuando cambia PlaybackClock, sin modificar la lógica de audio.
private struct CompactPlaybackTime: View {
    @ObservedObject var clock: PlaybackClock

    var body: some View {
        Text("\(fmt(clock.progress)) / \(fmt(clock.duration))")
            .font(.caption.monospacedDigit())
            .foregroundColor(.secondary)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Tiempo transcurrido y duración")
            .accessibilityValue("\(fmt(clock.progress)) de \(fmt(clock.duration))")
    }
}
