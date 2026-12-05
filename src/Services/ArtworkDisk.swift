// Música Local — ArtworkDisk
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import CryptoKit
import MediaPlayer
import QuartzCore

/// Miniaturas JPEG en `Application Support/MusicaLocal/Artwork`. Permiten pintar la lista
/// sin volver a abrir cada archivo de audio (que es lo costoso) en las siguientes sesiones.
enum ArtworkDisk {
    static var directory: URL { CacheStore.directory.appendingPathComponent("Artwork", isDirectory: true) }

    static func key(for url: URL) -> String {
        let mtime = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
            .contentModificationDate?.timeIntervalSince1970 ?? 0
        var h: UInt64 = 0xcbf29ce484222325                    // FNV-1a 64 bits
        for b in "\(url.path)|\(Int(mtime))".utf8 {
            h ^= UInt64(b)
            h = h &* 0x100000001b3
        }
        return String(h, radix: 16)
    }

    static func jpg(_ key: String) -> URL { directory.appendingPathComponent(key + ".jpg") }
    static func none(_ key: String) -> URL { directory.appendingPathComponent(key + ".none") }

    static func digest(_ parts: [String]) -> String {
        var hasher = SHA256()
        for part in parts {
            hasher.update(data: Data("\(part.utf8.count):".utf8))
            hasher.update(data: Data(part.utf8))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func file(in folder: String, key: [String]) -> URL {
        CacheStore.directory.appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent(digest(key) + ".plist")
    }

    static func read<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListDecoder().decode(type, from: data)
    }

    static func write<T: Encodable>(_ record: T, to url: URL) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(record) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    static func jpeg(_ img: NSImage, quality: Double) -> Data? {
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: quality])
    }

    static func writeThumb(_ img: NSImage, key: String) {
        guard let data = jpeg(img, quality: 0.8) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: jpg(key), options: .atomic)
    }

    static func writeNone(key: String) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? Data().write(to: none(key), options: .atomic)
    }

    static func remove(_ key: String) {
        try? FileManager.default.removeItem(at: jpg(key))
        try? FileManager.default.removeItem(at: none(key))
    }

    static func clearSongArtwork() {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.removeItem(at: CacheStore.directory.appendingPathComponent("AlbumArt"))
        AlbumArtworkStore.Album.clearMemory()
    }

    static func clear() {
        clearSongArtwork()
        try? FileManager.default.removeItem(at: CacheStore.directory.appendingPathComponent("ArtistArt"))
    }

    static var sizeBytes: Int64 {
        [directory, CacheStore.directory.appendingPathComponent("AlbumArt"),
         CacheStore.directory.appendingPathComponent("ArtistArt")].reduce(0) { total, folder in
            guard let entries = FileManager.default.enumerator(
                at: folder, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsHiddenFiles]
            ) else { return total }
            var bytes = total
            for case let file as URL in entries {
                bytes += Int64((try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
            }
            return bytes
        }
    }
}
