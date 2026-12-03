import Foundation

struct LibraryGroup: Hashable {
    enum Kind {
        case artist, album

        var title: String { self == .artist ? "Artistas" : "Álbumes" }
    }

    let kind: Kind
    let name: String

    init(kind: Kind, track: Track) {
        self.kind = kind
        let value = kind == .artist ? track.artist : track.album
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
        return kind == .artist ? "Artista desconocido" : "Álbum desconocido"
    }

    func matches(_ track: Track) -> Bool {
        self == LibraryGroup(kind: kind, track: track)
    }
}
