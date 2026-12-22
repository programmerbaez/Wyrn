// Música Local — ColumnLayout
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Columnas opcionales

/// Información que se puede ocultar de la lista. El título siempre se muestra.
enum TrackColumn: String, CaseIterable, Identifiable {
    case artist, album, genre, duration

    var id: String { rawValue }

    var label: String {
        switch self {
        case .artist: return "Artista"
        case .album: return "Álbum"
        case .genre: return "Género"
        case .duration: return "Duración"
        }
    }

    /// Las columnas ocultas se guardan como texto separado por comas.
    static func hidden(from raw: String) -> Set<TrackColumn> {
        Set(raw.split(separator: ",").compactMap { TrackColumn(rawValue: String($0)) })
    }
}

// MARK: - Anchos de columna (Título y Artista pesan más que Álbum)

struct ColumnLayout: Equatable {
    var title: CGFloat
    var artist: CGFloat
    var album: CGFloat
    var genre: CGFloat
    var hidden: Set<TrackColumn>

    func shows(_ column: TrackColumn) -> Bool { !hidden.contains(column) }

    init(total: CGFloat, hidden: Set<TrackColumn> = []) {
        self.hidden = hidden
        // márgenes (32) + carátula (34) + separación y margen de la barra de scroll (30)
        var fixed: CGFloat = 32 + 34 + 30
        if !hidden.contains(.duration) { fixed += 80 + 12 }
        let weights: [(TrackColumn, CGFloat)] = [(.artist, 3), (.album, 2), (.genre, 2)]
        let visible = weights.filter { !hidden.contains($0.0) }
        fixed += CGFloat(visible.count) * 12
        // El espacio de las columnas ocultas se reparte entre las visibles.
        let avail = max(total - fixed, 180)
        let unit = avail / visible.reduce(4) { $0 + $1.1 }
        artist = hidden.contains(.artist) ? 0 : floor(unit * 3)
        album = hidden.contains(.album) ? 0 : floor(unit * 2)
        genre = hidden.contains(.genre) ? 0 : floor(unit * 2)
        title = floor(avail - artist - album - genre)
    }
}
