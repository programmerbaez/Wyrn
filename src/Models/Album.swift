import Foundation

/// Un álbum abierto o en reproducción, con sus canciones ordenadas de la A a la Z.
struct Album: Identifiable {
    let title: String
    let artist: String
    var tracks: [Track]

    var id: String { tracks.first?.id ?? title }

    init(title: String, artist: String, tracks: [Track]) {
        self.title = title.isEmpty ? "Álbum desconocido" : title
        self.artist = artist.isEmpty ? "Artista desconocido" : artist
        self.tracks = tracks.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    init(group: LibraryGroup, library: [Track]) {
        let tracks = library.filter { group.matches($0) }
        let artists = Set(tracks.map { $0.albumArtist.isEmpty ? $0.artist : $0.albumArtist })
        self.init(title: group.title,
                  artist: artists.count > 1 ? "Varios artistas" : artists.first ?? "",
                  tracks: tracks)
    }
}
