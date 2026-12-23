import AVFoundation
import Foundation
import ImageIO

protocol MusicIdentifying {
    func search(title: String, artist: String, duration: Double) async throws -> [MusicMatch]
    func editions(for recording: UUID) async throws -> [MusicEdition]
    func cover(for release: UUID) async throws -> MetadataCover?
}

struct MusicMatch: Identifiable {
    let id: UUID
    let title: String
    let artist: String
    let duration: Int?
    let score: Double
}

struct MusicEdition: Identifiable {
    let id: UUID
    let tags: [MusicTag: String]
    let detail: String
    // The same recording may appear more than once in one release.
    let releaseID: UUID
}

actor OnlineMusicIdentification: MusicIdentifying {
    static let shared = OnlineMusicIdentification()
    typealias Transport = (URLRequest, Int, Bool) async throws -> Data
    private let transport: Transport?
    private var nextRequest: [String: UInt64] = [:]

    init(transport: Transport? = nil) {
        self.transport = transport
    }

    /// Búsqueda por texto en MusicBrainz: no necesita cuenta ni clave y no analiza el audio.
    func search(title: String, artist: String, duration: Double) async throws -> [MusicMatch] {
        // Dentro de comillas, Lucene solo requiere escapar la barra invertida y las comillas.
        func quoted(_ text: String) -> String {
            "\"" + text.replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw MetadataError("Escribe el título de la canción para buscar.") }
        var query = "recording:" + quoted(title)
        if !artist.isEmpty { query += " AND artist:" + quoted(artist) }
        var components = URLComponents(string: "https://musicbrainz.org/ws/2/recording")!
        components.queryItems = [URLQueryItem(name: "query", value: query),
                                 URLQueryItem(name: "fmt", value: "json"),
                                 URLQueryItem(name: "limit", value: "25")]
        // URLComponents deja «+» sin codificar y el servidor lo leería como un espacio.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let data = try await fetch(URLRequest(url: components.url!), limit: 4_000_000, interval: 1_100_000_000)
        let response = try JSONDecoder().decode(RecordingSearch.self, from: data)
        return Self.matches(from: response, duration: duration)
    }

    /// Ordena por puntuación y, en los empates, por la duración más parecida a la del archivo.
    static func matches(from response: RecordingSearch, duration: Double) -> [MusicMatch] {
        let found: [MusicMatch] = response.recordings.compactMap { recording in
            let artist = Self.artist(recording.credits ?? [])
            guard !recording.title.isEmpty, !artist.isEmpty else { return nil }
            return MusicMatch(id: recording.id, title: recording.title, artist: artist,
                              duration: recording.length.map { $0 / 1000 },
                              score: Double(recording.score ?? 0) / 100)
        }
        func distance(_ match: MusicMatch) -> Double {
            guard duration > 0, let length = match.duration else { return .greatestFiniteMagnitude }
            return abs(Double(length) - duration)
        }
        return found.sorted { $0.score == $1.score ? distance($0) < distance($1) : $0.score > $1.score }
    }

    func editions(for recording: UUID) async throws -> [MusicEdition] {
        var offset = 0
        var editions: [MusicEdition] = []
        while offset < 300 {
            var components = URLComponents(string: "https://musicbrainz.org/ws/2/release")!
            components.queryItems = [URLQueryItem(name: "recording", value: recording.uuidString.lowercased()),
                                     URLQueryItem(name: "inc", value: "recordings+artist-credits"),
                                     URLQueryItem(name: "fmt", value: "json"),
                                     URLQueryItem(name: "limit", value: "25"),
                                     URLQueryItem(name: "offset", value: String(offset))]
            let data = try await fetch(URLRequest(url: components.url!), limit: 12_000_000, interval: 1_100_000_000)
            let page = try JSONDecoder().decode(ReleasePage.self, from: data)
            for release in page.releases {
                for medium in release.media ?? [] {
                    for track in medium.tracks ?? [] where track.recording.id == recording {
                        var tags: [MusicTag: String] = [
                            .title: track.title ?? track.recording.title, .album: release.title,
                            .disc: String(medium.position), .track: track.number ?? String(track.position),
                            .recording: recording.uuidString.lowercased(),
                            .release: release.id.uuidString.lowercased()
                        ]
                        tags[.artist] = (track.credits ?? track.recording.credits).map(Self.artist)
                        tags[.albumArtist] = release.credits.map(Self.artist)
                        tags[.year] = release.date
                        let detail = [release.date, release.country, release.disambiguation, medium.format]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                        editions.append(MusicEdition(id: track.id, tags: tags, detail: detail, releaseID: release.id))
                    }
                }
            }
            offset += page.releases.count
            if page.releases.isEmpty || offset >= page.count { break }
        }
        if let data = try? await fetch(URLRequest(url: URL(string:
            "https://musicbrainz.org/ws/2/recording/\(recording.uuidString.lowercased())?inc=genres&fmt=json")!),
            limit: 512_000, interval: 1_100_000_000),
           let genres = (try? JSONDecoder().decode(RecordingGenres.self, from: data))?.genres,
           let genre = genres.max(by: { $0.count < $1.count })?.name {
            editions = editions.map {
                var tags = $0.tags
                tags[.genre] = genre
                return MusicEdition(id: $0.id, tags: tags, detail: $0.detail, releaseID: $0.releaseID)
            }
        }
        try Task.checkCancellation()
        var seen = Set<UUID>()
        return editions.filter { seen.insert($0.id).inserted }
    }

    private static func artist(_ credits: [Credit]) -> String {
        credits.map { $0.name + ($0.joinphrase ?? "") }.joined()
    }

    func cover(for release: UUID) async throws -> MetadataCover? {
        let url = URL(string: "https://coverartarchive.org/release/\(release.uuidString.lowercased())/front-500")!
        do {
            let data = try await fetch(URLRequest(url: url), limit: 5_000_000, cover: true)
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let type = CGImageSourceGetType(source) as String?,
                  ["public.jpeg", "public.png"].contains(type),
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...2000).contains(width), (1...2000).contains(height),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw MetadataError("La portada no es una imagen JPEG o PNG válida dentro del tamaño permitido.")
            }
            return MetadataCover(data: data, mime: type == "public.jpeg" ? "image/jpeg" : "image/png",
                                 width: width, height: height, depth: image.bitsPerPixel)
        } catch let error as HTTPFailure where error.status == 404 {
            return nil
        }
    }

    /// MusicBrainz responde 503 (o 429) si está saturado o se supera una petición por segundo:
    /// se reintenta hasta dos veces, respetando la espera que pida el servidor.
    private func fetch(_ original: URLRequest, limit: Int, interval: UInt64 = 0, cover: Bool = false) async throws -> Data {
        var attempt = 1
        while true {
            do {
                return try await fetchOnce(original, limit: limit, interval: interval, cover: cover)
            } catch let error as HTTPFailure where (error.status == 503 || error.status == 429) && attempt < 3 {
                // Una espera larga no se aguarda en segundo plano: se informa el error.
                let now = DispatchTime.now().uptimeNanoseconds
                let allowed = nextRequest[original.url?.host ?? ""] ?? now
                if allowed > now + 15_000_000_000 { throw error }
                attempt += 1
            }
        }
    }

    private func fetchOnce(_ original: URLRequest, limit: Int, interval: UInt64, cover: Bool) async throws -> Data {
        if let transport = transport { return try await transport(original, limit, cover) }

        let host = original.url?.host ?? ""
        let now = DispatchTime.now().uptimeNanoseconds
        let start = max(now, nextRequest[host] ?? now)
        nextRequest[host] = start + interval
        if start > now { try await Task.sleep(nanoseconds: start - now) }
        try Task.checkCancellation()
        var request = original
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.1.2"
        request.setValue("Wyrm/\(version) (macOS metadata editor; https://github.com/programmerbaez/Wyrn)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 18
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 30
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: RedirectPolicy(cover: cover), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(for: request)
        guard let response = response as? HTTPURLResponse else { throw MetadataError("Respuesta de red inválida.") }
        guard response.statusCode == 200 else {
            if response.statusCode == 429 || response.statusCode == 503 {
                let retry = response.value(forHTTPHeaderField: "Retry-After") ?? ""
                let date = DateFormatter()
                date.locale = Locale(identifier: "en_US_POSIX")
                date.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
                let seconds = Double(retry) ?? date.date(from: retry)?.timeIntervalSinceNow ?? 5
                let end = DispatchTime.now().uptimeNanoseconds + UInt64(min(86_400, max(1, seconds.isFinite ? seconds : 5)) * 1e9)
                nextRequest[host] = max(nextRequest[host] ?? 0, end)
            }
            throw HTTPFailure(status: response.statusCode)
        }
        let types = cover ? ["image/jpeg", "image/png"] : ["application/json"]
        guard types.contains(response.mimeType ?? ""), response.expectedContentLength <= Int64(limit) else {
            throw MetadataError("El tipo o tamaño de la respuesta excede lo permitido.")
        }
        var data = Data()
        for try await byte in stream {
            guard data.count < limit else { throw MetadataError("La descarga supera el tamaño permitido.") }
            data.append(byte)
        }
        return data
    }
}

struct HTTPFailure: LocalizedError {
    let status: Int
    var errorDescription: String? {
        status == 503 || status == 429
            ? "El servicio está saturado (HTTP \(status)). Espera un momento y pulsa «Buscar nuevamente»."
            : "El servicio respondió con HTTP \(status). Inténtalo de nuevo más tarde."
    }
}

private final class RedirectPolicy: NSObject, URLSessionTaskDelegate {
    let cover: Bool
    init(cover: Bool) { self.cover = cover }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard cover, let url = request.url, let host = url.host?.lowercased(), url.user == nil, url.password == nil,
              url.port == nil || url.port == 443,
              host == "coverartarchive.org" || host == "archive.org" || host.hasSuffix(".archive.org"),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            completionHandler(nil)
            return
        }
        components.scheme = "https"
        var redirected = request
        redirected.url = components.url
        completionHandler(redirected.url == nil ? nil : redirected)
    }
}

struct RecordingSearch: Decodable {
    struct Recording: Decodable {
        let id: UUID
        let title: String
        let length: Int?
        let score: Int?
        fileprivate let credits: [Credit]?
        enum CodingKeys: String, CodingKey { case id, title, length, score; case credits = "artist-credit" }
    }
    let recordings: [Recording]
}

private struct Credit: Decodable {
    let name: String
    let joinphrase: String?
}

private struct RecordingGenres: Decodable {
    struct Genre: Decodable { let name: String; let count: Int }
    let genres: [Genre]?
}

private struct ReleasePage: Decodable {
    struct Release: Decodable {
        struct Medium: Decodable {
            struct Track: Decodable {
                struct Recording: Decodable {
                    let id: UUID
                    let title: String
                    let credits: [Credit]?
                    enum CodingKeys: String, CodingKey { case id, title; case credits = "artist-credit" }
                }
                let id: UUID
                let title: String?
                let number: String?
                let position: Int
                let recording: Recording
                let credits: [Credit]?
                enum CodingKeys: String, CodingKey {
                    case id, title, number, position, recording
                    case credits = "artist-credit"
                }
            }
            let position: Int
            let format: String?
            let tracks: [Track]?
        }
        let id: UUID
        let title: String
        let date: String?
        let country: String?
        let disambiguation: String?
        let media: [Medium]?
        let credits: [Credit]?
        enum CodingKeys: String, CodingKey { case id, title, date, country, disambiguation, media; case credits = "artist-credit" }
    }
    let releases: [Release]
    let count: Int
    enum CodingKeys: String, CodingKey { case releases; case count = "release-count" }
}
