// Música Local — PlayerBar
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Barra de reproducción

struct PlayerBar: View {
    @AppStorage("visualizerStyle") private var visualizerStyleRaw = VisualizerStyle.bars.rawValue
    @ObservedObject var p: Player
    @ObservedObject var clock: PlaybackClock
    @ObservedObject var accent: AccentModel
    @Binding var showingLyrics: Bool
    let showingQueue: Bool
    let toggleQueue: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            transport.frame(width: 188, alignment: .leading)
            HStack(spacing: 12) {
                ArtworkView(url: p.nowPlaying?.url, size: 56, large: true, corner: 6)
                    .id(p.nowPlaying?.id)
                    .onTapGesture { p.revealCurrent() }
                    .help("Mostrar en la lista")
                VStack(spacing: 4) {
                    nowPlayingInfo
                    progress
                    if visualizerStyleRaw != VisualizerStyle.off.rawValue {
                        AudioLevelVisualizer(clock: clock, tint: accent.shown.color)
                            .frame(height: 16)
                            .padding(.horizontal, 50)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            VStack(alignment: .trailing, spacing: 8) {
                volumeControl
                panels
            }
            .frame(width: 188, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var progress: some View {
        HStack(spacing: 4) {
            Text(fmt(clock.progress))
                .frame(width: 46, alignment: .trailing)
            PlaybackProgressSlider(
                value: $clock.progress, duration: clock.duration,
                enabled: p.nowPlaying != nil, tint: accent.shown.color,
                onEditingChanged: { editing in
                    p.isSeeking = editing
                    if !editing { p.seek(clock.progress) }
                }
            )
            Text(fmt(clock.duration))
                .frame(width: 46, alignment: .leading)
        }
        .font(.caption.monospacedDigit())
        .foregroundColor(.secondary)
    }

    private var nowPlayingInfo: some View {
        VStack(spacing: 2) {
            Text(p.nowPlaying?.title ?? "Wyrm").font(.headline)
            if let track = p.nowPlaying {
                HStack(spacing: 4) {
                    Text(track.artist.isEmpty ? "Artista desconocido" : track.artist)
                    Text("—")
                    Text(track.album.isEmpty ? "Álbum desconocido" : track.album)
                }
                .font(.callout)
                .foregroundColor(.secondary)
            } else {
                Text("Nada en reproducción").font(.callout).foregroundColor(.secondary)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .onTapGesture { p.revealCurrent() }
        .help("Mostrar en la lista")
    }

    private var transport: some View {
        HStack(spacing: 8) {
            Button { p.shuffle.toggle() } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(p.shuffle ? accent.shown.color : .secondary)
                    .frame(width: 28, height: 32)
            }
            .help(p.shuffle ? "Aleatorio: activado" : "Aleatorio: desactivado")

            Button { p.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 19))
                    .frame(width: 32, height: 32)
            }
            .help("Anterior")
            Button { p.togglePlay() } label: {
                Image(systemName: p.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(accent.shown.onColor)
                    .frame(width: 39, height: 39)
                    .background(accent.shown.color, in: Circle())
            }
            .help(p.isPlaying ? "Pausar" : "Reproducir")
            Button { p.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 19))
                    .frame(width: 32, height: 32)
            }
            .help("Siguiente")

            Button { p.repeatMode = p.repeatMode.cycled } label: {
                Image(systemName: p.repeatMode.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(p.repeatMode == .off ? .secondary : accent.shown.color)
                    .frame(width: 28, height: 32)
            }
            .help("Repetir: \(p.repeatMode.label)")
        }
        .buttonStyle(.plain)
        .foregroundColor(.primary)
    }

    private var panels: some View {
        HStack(spacing: 8) {
            Button { showingLyrics.toggle() } label: {
                PlaybackPanelLabel(title: "Letras", icon: showingLyrics ? "quote.bubble.fill" : "quote.bubble",
                                   isPresented: showingLyrics)
            }
            .buttonStyle(.plain)
            .disabled(p.nowPlaying == nil)
            .help(showingLyrics ? "Ocultar letras" : "Mostrar letras")
            .accessibilityLabel(showingLyrics ? "Ocultar letras" : "Mostrar letras")
            Button(action: toggleQueue) {
                PlaybackPanelLabel(title: "Cola", icon: "list.bullet", isPresented: showingQueue)
            }
            .buttonStyle(.plain)
            .help(showingQueue ? "Ocultar cola de reproducción" : "Mostrar cola de reproducción")
            .accessibilityLabel("Cola de reproducción")
        }
    }

    private var volumeControl: some View {
        HStack(spacing: 8) {
            Button { p.toggleMute() } label: {
                Image(systemName: volumeIcon)
                    .foregroundColor(.secondary)
                    .frame(width: 22)
            }
            .buttonStyle(.plain)
            .help(p.volume > 0.01 ? "Silenciar" : "Activar sonido")

            Slider(value: $p.volume, in: 0...1)
                .tint(accent.shown.color)
                .controlSize(.small)
                .frame(width: 120)
                .accessibilityLabel("Volumen")
        }
    }

    private var volumeIcon: String {
        switch p.volume {
        case ..<0.01: return "speaker.slash.fill"
        case ..<0.34: return "speaker.wave.1.fill"
        case ..<0.67: return "speaker.wave.2.fill"
        default:      return "speaker.wave.3.fill"
        }
    }
}

