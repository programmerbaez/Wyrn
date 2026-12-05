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

    static func artistNames(in credit: String) -> [String] {
        // El slash se usa como separador en ID3. AC/DC es un nombre artístico.
        let separated = credit.replacingOccurrences(of: #"\b(AC)/(DC)\b"#, with: "$1⁄$2",
                                                     options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"\s+\b(?:feat\.?|ft\.?)\s+"#,
                                  with: "/", options: [.regularExpression, .caseInsensitive])
        var seen = Set<String>()
        return separated.components(separatedBy: CharacterSet(charactersIn: "/,;\u{0}"))
            .map { $0.replacingOccurrences(of: "⁄", with: "/").trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    static func groups(for track: Track, kind: Kind) -> [Self] {
        switch kind {
        case .artist:
            let names = artistNames(in: track.artist)
            return (names.isEmpty ? [""] : names).map { Self(kind: kind, name: $0) }
        case .album: return [Self(kind: kind, name: track.album.trimmingCharacters(in: .whitespacesAndNewlines))]
        case .genre: return [Self(kind: kind, name: track.genre.trimmingCharacters(in: .whitespacesAndNewlines))]
        }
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
        Self.groups(for: track, kind: kind).contains(self)
    }
}
