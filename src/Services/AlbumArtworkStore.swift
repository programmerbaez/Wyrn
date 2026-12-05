import AppKit
import Foundation

/// Una imagen por álbum. El audio solo se consulta cuando falta una copia válida.
final class AlbumArtworkStore {
    struct Identity: Hashable {
        let title: String
        let artistOrFolder: String

        init?(track: Track) {
            title = track.album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !title.isEmpty else { return nil }
            let artist = track.albumArtist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            artistOrFolder = artist.isEmpty ? "folder:" + track.url.deletingLastPathComponent().path
                                           : "artist:" + artist
        }
    }

    private struct SavedCover: Codable {
        let revision: String
        let image: Data
    }

    final class Album {
        private static let images: NSCache<NSString, NSImage> = {
            let cache = NSCache<NSString, NSImage>()
            cache.countLimit = 20
            return cache
        }()

        private let lock = NSLock()
        private let urls: [URL]
        private let file: URL
        private let revision: String
        private var missing = false

        init(identity: Identity, tracks: [Track]) {
            let ordered = tracks.sorted { left, right in
                left.mtime == right.mtime ? left.id < right.id : left.mtime > right.mtime
            }
            urls = ordered.map(\.url)
            file = ArtworkDisk.file(in: "AlbumArt", key: [identity.title, identity.artistOrFolder])
            revision = ArtworkDisk.digest(ordered.flatMap { [$0.id, String($0.mtime)] })
        }

        func image(persist: Bool) -> NSImage? {
            lock.lock()
            defer { lock.unlock() }
            let key = (file.path + revision) as NSString
            if let image = Self.images.object(forKey: key) { return image }
            guard !missing else { return nil }

            if persist, let record = ArtworkDisk.read(SavedCover.self, from: file), record.revision == revision,
               let image = ArtworkStore.decode(record.image, maxPixel: 900) {
                Self.images.setObject(image, forKey: key)
                return image
            }

            let embedded = firstImage(using: ArtworkStore.embeddedArtwork)
            let image = embedded ?? firstImage(using: ArtworkStore.folderImage)
            guard let image = image else { missing = true; return nil }
            if persist, let jpeg = ArtworkDisk.jpeg(image, quality: 0.92) {
                ArtworkDisk.write(SavedCover(revision: revision, image: jpeg), to: file)
            }
            Self.images.setObject(image, forKey: key)
            return image
        }

        private func firstImage(using load: (URL) -> Data?) -> NSImage? {
            for url in urls {
                if let data = load(url), let image = ArtworkStore.decode(data, maxPixel: 900) { return image }
            }
            return nil
        }

        static func clearMemory() { images.removeAllObjects() }
    }

    static func index(_ tracks: [Track]) -> [String: Album] {
        // Usa el artista del álbum que sí esté etiquetado en otra pista de la misma carpeta.
        struct FolderAlbum: Hashable {
            let folder: URL
            let title: String
        }
        var known: [FolderAlbum: Set<Identity>] = [:]
        var candidates: [(Track, Identity, FolderAlbum)] = []
        for track in tracks {
            guard let identity = Identity(track: track) else { continue }
            let folder = FolderAlbum(folder: track.url.deletingLastPathComponent(), title: identity.title)
            candidates.append((track, identity, folder))
            if !track.albumArtist.isEmpty { known[folder, default: []].insert(identity) }
        }

        var groups: [Identity: [Track]] = [:]
        for (track, identity, folder) in candidates {
            let alternatives = known[folder]
            let resolved = track.albumArtist.isEmpty && alternatives?.count == 1
                ? alternatives?.first ?? identity : identity
            groups[resolved, default: []].append(track)
        }

        var result: [String: Album] = [:]
        for (identity, members) in groups {
            let album = Album(identity: identity, tracks: members)
            for track in members { result[track.id] = album }
        }
        return result
    }
}
