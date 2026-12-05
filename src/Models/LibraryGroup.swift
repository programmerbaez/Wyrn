import Foundation

struct LibraryGroup: Hashable {
    enum Kind {
        case artist, album, genre

        var title: String {
            switch self {
            case .artist: return "Artistas"
            case .album: return "Álbumes"
            case .genre: return "Géneros"
            }
        }
    }

    let kind: Kind
    let name: String

    init(kind: Kind, track: Track) {
        self.kind = kind
        let value: String
        switch kind {
        case .artist: value = track.artist
        case .album: value = track.album
        case .genre: value = track.genre
        }
        name = value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.name.lowercased() == rhs.name.lowercased()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(name.lowercased())
    }

    var title: String {
        if !name.isEmpty { return name }
        switch kind {
        case .artist: return "Artista desconocido"
        case .album: return "Álbum desconocido"
        case .genre: return "Sin género"
        }
    }

    func matches(_ track: Track) -> Bool {
        self == LibraryGroup(kind: kind, track: track)
    }
}
