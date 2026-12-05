import AppKit
import Foundation

actor ArtistPhotoStore {
    static let shared = ArtistPhotoStore()

    final class Photo {
        let image: NSImage
        let source: URL
        let credit: String

        init(image: NSImage, source: URL, credit: String) {
            self.image = image
            self.source = source
            self.credit = credit
        }
    }

    private struct Search: Decodable {
        struct Match: Decodable {
            let text: String
        }

        struct Result: Decodable {
            let id: String
            let label: String?
            let match: Match?
        }

        let search: [Result]
    }

    private struct Entities: Decodable {
        struct Entity: Decodable {
            struct Claim: Decodable {
                struct Snak: Decodable {
                    struct Value: Decodable {
                        let value: String?

                        init(from decoder: Decoder) throws {
                            value = try? decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .value)
                        }

                        private enum CodingKeys: String, CodingKey { case value }
                    }

                    let datavalue: Value?
                }

                let mainsnak: Snak
                let rank: String
            }

            let claims: [String: [Claim]]?

            func values(_ property: String) -> [String] {
                let claims = claims?[property] ?? []
                let preferred = claims.filter { $0.rank == "preferred" }
                let selected = preferred.isEmpty ? claims.filter { $0.rank == "normal" } : preferred
                return selected.compactMap { $0.mainsnak.datavalue?.value }
            }
        }

        let entities: [String: Entity]
    }

    private struct Commons: Decodable {
        struct Query: Decodable {
            struct Page: Decodable {
                struct ImageInfo: Decodable {
                    struct Metadata: Decodable {
                        let value: String
                    }

                    let thumburl: URL?
                    let descriptionurl: URL?
                    let extmetadata: [String: Metadata]?
                }

                let imageinfo: [ImageInfo]?
            }

            let pages: [Page]
        }

        let query: Query?
    }

    private enum FetchError: Error {
        case response
        case paused
    }

    private let session: URLSession
    private let photos = NSCache<NSString, Photo>()
    private let missing = NSCache<NSString, NSDate>()
    private var loading = false
    private var retryAfter = Date.distantPast

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 20
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = URLCache(memoryCapacity: 4 * 1024 * 1024,
                                          diskCapacity: 32 * 1024 * 1024,
                                          directory: nil)
        session = URLSession(configuration: configuration)
        photos.countLimit = 80
        missing.countLimit = 1024
    }

    func photo(for artist: String) async -> Photo? {
        let key = artist.lowercased() as NSString
        do {
            // Atiende una búsqueda a la vez. Las tarjetas que salen de pantalla dejan de esperar.
            while loading {
                if let photo = photos.object(forKey: key) { return photo }
                if Task.isCancelled { return nil }
                try await Task.sleep(nanoseconds: 250_000_000)
            }
            try Task.checkCancellation()
            if let photo = photos.object(forKey: key) { return photo }
            if let until = missing.object(forKey: key), (until as Date) > Date() { return nil }
            guard retryAfter <= Date() else { return nil }

            loading = true
            defer { loading = false }
            let photo = try await fetchPhoto(for: artist)
            if let photo = photo {
                photos.setObject(photo, forKey: key)
            } else {
                missing.setObject(Date().addingTimeInterval(6 * 3600) as NSDate, forKey: key)
            }
            return photo
        } catch {
            return nil
        }
    }

    private func fetchPhoto(for artist: String) async throws -> Photo? {
        let wikidata = "www.wikidata.org"
        let search: Search = try await api(wikidata, [
            "action": "wbsearchentities", "search": artist, "language": "en", "limit": "12"
        ])
        let ids = search.search.filter {
            $0.label?.caseInsensitiveCompare(artist) == .orderedSame
                || $0.match?.text.caseInsensitiveCompare(artist) == .orderedSame
        }.map(\.id)
        guard !ids.isEmpty else { return nil }

        let entities: Entities = try await api(wikidata, [
            "action": "wbgetentities", "ids": ids.joined(separator: "|"), "props": "claims"
        ])
        // P434 identifica artistas en MusicBrainz. P18 contiene la foto en Commons.
        let files = Set(entities.entities.values.compactMap { entity -> String? in
            guard !entity.values("P434").isEmpty else { return nil }
            return entity.values("P18").first
        })
        guard files.count == 1, let file = files.first else { return nil }

        let commons: Commons = try await api("commons.wikimedia.org", [
            "action": "query", "titles": "File:\(file)", "redirects": "1",
            "prop": "imageinfo", "iiprop": "url|extmetadata", "iiurlwidth": "320",
            "iiextmetadatafilter": "Artist|LicenseShortName"
        ])
        guard let info = commons.query?.pages.first?.imageinfo?.first,
              let thumbnail = info.thumburl, thumbnail.scheme == "https",
              let thumbnailHost = thumbnail.host,
              ["upload.wikimedia.org", "thumb.wikimedia.org"].contains(thumbnailHost),
              let source = info.descriptionurl, source.scheme == "https",
              source.host == "commons.wikimedia.org",
              let metadata = info.extmetadata,
              let author = metadata["Artist"]?.value,
              let license = metadata["LicenseShortName"]?.value else { return nil }

        let name = author.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !license.isEmpty else { return nil }
        let data = try await request(thumbnail)
        guard let image = ArtworkStore.decode(data, maxPixel: 320) else { return nil }
        return Photo(image: image, source: source, credit: "\(name) · \(license)")
    }

    private func api<T: Decodable>(_ host: String, _ parameters: [String: String]) async throws -> T {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/w/api.php"
        let query = parameters.merging(["format": "json", "formatversion": "2"]) { current, _ in current }
        components.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // La API interpreta un signo + sin escapar como un espacio.
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        guard let url = components.url else { throw FetchError.response }
        let data = try await request(url)
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func request(_ url: URL) async throws -> Data {
        try Task.checkCancellation()
        var request = URLRequest(url: url)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.2"
        request.setValue("Wyrm/\(version) (https://github.com/programmerbaez/Wyrn)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw FetchError.response }
        if http.statusCode == 429 || http.statusCode == 503 {
            let delay = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) ?? 60
            retryAfter = Date().addingTimeInterval(max(delay, 1))
            throw FetchError.paused
        }
        guard http.statusCode == 200, data.count <= 8 * 1024 * 1024 else { throw FetchError.response }
        return data
    }
}
