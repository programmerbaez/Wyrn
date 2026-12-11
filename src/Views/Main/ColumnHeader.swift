// Música Local — ColumnHeader
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Cabecera de columnas

struct ColumnHeader: View {
    @EnvironmentObject var p: Player
    let cols: ColumnLayout
    let openBrowser: (LibraryGroup.Kind) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: 34, height: 1)
            sortButton("Título", .title).frame(width: cols.title, alignment: .leading)
            browserButton("Artista", .artist, sortKey: .artist).frame(width: cols.artist, alignment: .leading)
            browserButton("Álbum", .album, sortKey: .album).frame(width: cols.album, alignment: .leading)
            browserButton("Género", .genre, sortKey: .genre).frame(width: cols.genre, alignment: .leading)
            sortButton("Duración", .duration).frame(width: 80, alignment: .trailing)
        }
        .font(.caption.weight(.semibold))
        .foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        // Fondo tenue neutro: ancla las etiquetas bajo el reproductor superior
        // y las separa de las filas (sin tinte de acento).
        .background(Color.primary.opacity(0.04))
    }

    private func browserButton(_ title: String, _ kind: LibraryGroup.Kind, sortKey: SortKey) -> some View {
        Button { openBrowser(kind) } label: {
            Label(title, systemImage: "square.grid.2x2")
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(.plain)
        .help("Explorar \(kind.title.lowercased()) de A a Z")
        .contextMenu {
            Button("Cambiar orden de la lista") { p.toggleSort(sortKey) }
        }
    }

    private func sortButton(_ title: String, _ key: SortKey) -> some View {
        Button { p.toggleSort(key) } label: {
            HStack(spacing: 4) {
                Text(title)
                if p.sortKey == key {
                    Image(systemName: p.ascending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 8, weight: .bold))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

