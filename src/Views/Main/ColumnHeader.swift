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
            if cols.shows(.artist) {
                browserButton("Artista", .artist, sortKey: .artist).frame(width: cols.artist, alignment: .leading)
            }
            if cols.shows(.album) {
                browserButton("Álbum", .album, sortKey: .album).frame(width: cols.album, alignment: .leading)
            }
            if cols.shows(.genre) {
                browserButton("Género", .genre, sortKey: .genre).frame(width: cols.genre, alignment: .leading)
            }
            if cols.shows(.duration) {
                sortButton("Duración", .duration).frame(width: 80, alignment: .trailing)
            }
        }
        .font(.callout.weight(.medium))
        .foregroundColor(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .background(Color.primary.opacity(0.025))
    }

    private func browserButton(_ title: String, _ kind: LibraryGroup.Kind, sortKey: SortKey) -> some View {
        Button { openBrowser(kind) } label: {
            HStack(spacing: 4) {
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
                if p.sortKey == sortKey {
                    sortIndicator
                } else {
                    Image(systemName: "square.grid.2x2").font(.system(size: 10))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(p.sortKey == sortKey ? .primary : .secondary)
        .help("Explorar \(kind.title.lowercased()) de A a Z")
        .contextMenu {
            Button("Cambiar orden de la lista") { p.toggleSort(sortKey) }
        }
    }

    private func sortButton(_ title: String, _ key: SortKey) -> some View {
        Button { p.toggleSort(key) } label: {
            HStack(spacing: 4) {
                Text(title)
                if p.sortKey == key { sortIndicator }
            }
            .frame(maxWidth: .infinity, minHeight: 30, alignment: key == .duration ? .trailing : .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(p.sortKey == key ? .primary : .secondary)
        .help("Ordenar por \(title.lowercased())")
    }

    private var sortIndicator: some View {
        Image(systemName: p.ascending ? "chevron.up" : "chevron.down")
            .font(.system(size: 9, weight: .semibold))
            .accessibilityLabel(p.ascending ? "Orden ascendente" : "Orden descendente")
    }
}

