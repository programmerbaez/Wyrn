import Foundation

struct LibraryGroup: Hashable {
    enum Kind {
        case artist, album

        var title: String { self == .artist ? "Artistas" : "Álbumes" }
    }

    let kind: Kind
    let name: String
    let artist: String

    init(kind: Kind, track: Track) {
        self.kind = kind
        artist = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        name = kind == .artist ? artist : track.album.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.kind == rhs.kind && lhs.name.lowercased() == rhs.name.lowercased()
            && lhs.artist.lowercased() == rhs.artist.lowercased()
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(name.lowercased())
        hasher.combine(artist.lowercased())
    }

    var title: String {
        if !name.isEmpty { return name }
        return kind == .artist ? "Artista desconocido" : "Álbum desconocido"
    }

    var artistTitle: String { artist.isEmpty ? "Artista desconocido" : artist }

    func matches(_ track: Track) -> Bool {
        self == LibraryGroup(kind: kind, track: track)
    }
}
