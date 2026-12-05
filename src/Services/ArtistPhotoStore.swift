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

    private struct SavedPhoto: Codable {
        let image: Data
        let source: URL
        let credit: String
    }

    private final class Redirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(request.url.map(ArtistPhotoStore.permittedURL) == true ? request : nil)
        }
    }

    private static let officialDomains = [
        "sonymusic.com", "sonymusic.es", "sonymusiclatin.com", "columbiarecords.com",
        "rcarecords.com", "epicrecords.com", "aristarecordings.com", "lilpeep.com", "tidal.com"
    ]
    private static let imageDomains = ["cdn.shopify.com", "images.squarespace-cdn.com", "cdn-p.smehost.net"]
    private static let wikiHosts = ["www.wikidata.org", "commons.wikimedia.org",
                                    "upload.wikimedia.org", "thumb.wikimedia.org"]

    private static func hasDomain(_ host: String, in domains: [String]) -> Bool {
        domains.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    private static func permittedURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), url.scheme == "https",
              url.user == nil, url.password == nil, url.port == nil || url.port == 443 else { return false }
        return wikiHosts.contains(host) || hasDomain(host, in: officialDomains + imageDomains)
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

                struct Reference: Decodable {
                    let snaks: [String: [Snak]]
                }

                let references: [Reference]?
                let mainsnak: Snak
                let rank: String
            }

            let claims: [String: [Claim]]?

            var labelPages: [String] {
                (claims?["P264"] ?? []).flatMap { $0.references ?? [] }
                    .flatMap { $0.snaks["P854"] ?? [] }
                    .compactMap { $0.datavalue?.value }
            }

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

    private static let cardPixels = 384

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
        session = URLSession(configuration: configuration, delegate: Redirects(), delegateQueue: nil)
        photos.countLimit = 80
        missing.countLimit = 1024
    }

    func photo(for artist: String) async -> Photo? {
        let key = artist.lowercased() as NSString
        let file = ArtworkDisk.file(in: "ArtistArt", key: [key as String])
        let persist = UserDefaults.standard.bool(forKey: "cacheEnabled")
        if let photo = photos.object(forKey: key) { return photo }
        if persist, let record = ArtworkDisk.read(SavedPhoto.self, from: file),
           let image = ArtworkStore.decode(record.image, maxPixel: Self.cardPixels) {
            let photo = Photo(image: image, source: record.source, credit: record.credit)
            photos.setObject(photo, forKey: key)
            return photo
        }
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
            guard let photo = try await fetchPhoto(for: artist) else {
                missing.setObject(Date().addingTimeInterval(6 * 3600) as NSDate, forKey: key)
                return nil
            }
            if persist, UserDefaults.standard.bool(forKey: "cacheEnabled"),
               let jpeg = ArtworkDisk.jpeg(photo.image, quality: 0.92) {
                ArtworkDisk.write(SavedPhoto(image: jpeg, source: photo.source, credit: photo.credit), to: file)
            }
            let card = Photo(image: ArtworkStore.resize(photo.image, maxPixel: Self.cardPixels) ?? photo.image,
                             source: photo.source, credit: photo.credit)
            photos.setObject(card, forKey: key)
            return card
        } catch {
            return nil
        }
    }

    private func fetchPhoto(for artist: String) async throws -> Photo? {
        let wikidata = "www.wikidata.org"
        var ids: [String] = []
        for language in ["en", "es"] {
            let search: Search = try await api(wikidata, [
                "action": "wbsearchentities", "search": artist, "language": language, "limit": "12"
            ])
            ids = search.search.filter {
                $0.label?.compare(artist, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                    || $0.match?.text.compare(artist, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }.map(\.id)
            if !ids.isEmpty { break }
        }
        guard !ids.isEmpty else { return nil }

        let entities: Entities = try await api(wikidata, [
            "action": "wbgetentities", "ids": ids.joined(separator: "|"), "props": "claims"
        ])
        // P434 identifica artistas en MusicBrainz, P856 enlaza su sitio oficial y P18 su imagen.
        let musicians = entities.entities.filter { !$0.value.values("P434").isEmpty }
        guard musicians.count == 1, let match = musicians.first else { return nil }
        let musician = match.value
        // P4576 enlaza el perfil público del artista en TIDAL.
        let profiles = musician.values("P4576").compactMap { id in
            UInt64(id).map { "https://tidal.com/artist/\($0)" }
        }
        let official = musician.labelPages + musician.values("P856") + profiles
        var seen = Set<URL>()
        for page in official.compactMap({ URL(string: $0) }) where seen.insert(page).inserted {
            if let photo = try await officialPhoto(at: page, artist: artist) { return photo }
        }
        guard let file = musician.values("P18").first else { return nil }

        let commons: Commons = try await api("commons.wikimedia.org", [
            "action": "query", "titles": "File:\(file)", "redirects": "1",
            "prop": "imageinfo", "iiprop": "url|extmetadata", "iiurlwidth": "960",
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
        guard let image = ArtworkStore.decode(data, maxPixel: 900) else { return nil }
        return Photo(image: image, source: source, credit: "\(name) · \(license)")
    }

    private func officialPhoto(at page: URL, artist: String) async throws -> Photo? {
        guard let host = page.host, Self.hasDomain(host, in: Self.officialDomains) else { return nil }
        do {
            let data = try await request(page)
            guard let html = String(data: data, encoding: .utf8) else { return nil }
            let metadata = Self.openGraph(in: html)
            guard let title = metadata["og:title"],
                  title.range(of: artist, options: [.caseInsensitive, .diacriticInsensitive]) != nil,
                  let value = metadata["og:image:secure_url"] ?? metadata["og:image"],
                  let url = URL(string: value, relativeTo: page)?.absoluteURL,
                  let imageHost = url.host,
                  !url.lastPathComponent.localizedCaseInsensitiveContains("logo"),
                  !url.path.contains("/wp-content/themes/"),
                  Self.hasDomain(imageHost, in: Self.officialDomains + Self.imageDomains) else { return nil }
            let bytes = try await request(url)
            guard let image = ArtworkStore.decode(bytes, maxPixel: 900),
                  min(image.size.width, image.size.height) >= 300 else { return nil }
            return Photo(image: image, source: page, credit: host)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            return nil
        }
    }

    private static func openGraph(in html: String) -> [String: String] {
        let source = String(html.prefix(512_000))
        guard let tags = try? NSRegularExpression(pattern: #"<meta\b[^>]*>"#, options: .caseInsensitive),
              let attributes = try? NSRegularExpression(pattern: #"([a-z]+)\s*=\s*(["'])(.*?)\2"#,
                                                         options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [:] }
        var result: [String: String] = [:]
        for match in tags.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
            guard let range = Range(match.range, in: source) else { continue }
            let tag = String(source[range])
            var fields: [String: String] = [:]
            for attribute in attributes.matches(in: tag, range: NSRange(tag.startIndex..., in: tag)) {
                guard let key = Range(attribute.range(at: 1), in: tag),
                      let value = Range(attribute.range(at: 3), in: tag) else { continue }
                fields[tag[key].lowercased()] = String(tag[value]).replacingOccurrences(of: "&amp;", with: "&")
            }
            if let property = fields["property"]?.lowercased(), let value = fields["content"],
               result[property] == nil {
                result[property] = value
            }
        }
        return result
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
        guard Self.permittedURL(url) else { throw FetchError.response }
        var request = URLRequest(url: url)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.4"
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
