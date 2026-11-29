import Foundation
import Combine
import AppKit
import os

struct ReleaseVersion: Comparable, CustomStringConvertible {
    private let components: [Int]

    init?(_ text: String) {
        let value = text.hasPrefix("v") || text.hasPrefix("V") ? text.dropFirst() : text[...]
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        let numbers = parts.compactMap { part -> Int? in
            guard !part.isEmpty, part.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(part)
        }
        guard numbers.count == parts.count else { return nil }
        components = numbers.count == 2 ? numbers + [0] : numbers
    }

    static func < (lhs: ReleaseVersion, rhs: ReleaseVersion) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }

    var description: String {
        let displayed = components[2] == 0 ? Array(components.prefix(2)) : components
        return displayed.map(String.init).joined(separator: ".")
    }

    var archiveVersion: String { components.map(String.init).joined(separator: ".") }
}

struct GitHubMusicRelease: Decodable {
    private static let repository = "programmerbaez/Wyrn"
    private static let legacyRepository = "programmerbaez/MusicaLocal"
    static let latestURL = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!

    struct Asset: Decodable {
        let name: String
        let browser_download_url: String?
        let state: String
        let digest: String?
        let size: Int64?
    }

    let tag_name: String
    let name: String?
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    var version: ReleaseVersion? {
        if let version = ReleaseVersion(tag_name) { return version }
        // La primera release usa la etiqueta de compatibilidad macOS12+.
        guard tag_name == "macOS12+", let name = name, name.hasPrefix("MusicaLocal ") else { return nil }
        return ReleaseVersion(String(name.dropFirst("MusicaLocal ".count)))
    }

    enum ArchiveIssue: String, LocalizedError {
        case missing, uploading, digest, url, size

        var errorDescription: String? {
            switch self {
            case .missing: return "La publicación no incluye un ZIP instalable de Wyrm."
            case .uploading: return "GitHub todavía no ha terminado de cargar el ZIP."
            case .digest: return "GitHub no publicó una huella SHA-256 válida para el ZIP."
            case .url: return "El enlace del ZIP no corresponde a esta publicación de Wyrm en GitHub."
            case .size: return "GitHub no informó un tamaño válido para el ZIP."
            }
        }
    }

    static func responseError(status: Int?) -> String? {
        switch status {
        case 200: return nil
        case 404: return "No se encontró una publicación estable pública en GitHub."
        case 403: return "GitHub denegó la consulta o limitó temporalmente las solicitudes."
        case 429: return "GitHub recibió demasiadas solicitudes. Inténtalo más tarde."
        default: return "GitHub no devolvió una respuesta válida. Inténtalo más tarde."
        }
    }

    func archive(for version: ReleaseVersion) -> Result<UpdateInstaller.Archive, ArchiveIssue> {
        let names = ["Wyrm V\(version.archiveVersion).zip", "Wyrm.V\(version.archiveVersion).zip",
                     "MusicaLocal V\(version.archiveVersion).zip", "MusicaLocal.V\(version.archiveVersion).zip",
                     "MusicaLocal-v\(version.archiveVersion).zip", "MusicaLocal-v\(version).zip"]
        var issue = ArchiveIssue.missing
        for name in names {
            for asset in assets where asset.name.lowercased() == name.lowercased() {
                guard asset.state == "uploaded" else { issue = .uploading; continue }
                guard let url = installerURL(asset) else { issue = .url; continue }
                guard let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:"),
                      digest.utf8.count == 71,
                      digest.utf8.dropFirst(7).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
                else { issue = .digest; continue }
                guard let size = asset.size, size > 0 else { issue = .size; continue }
                return .success(UpdateInstaller.Archive(url: url, sha256: String(digest.dropFirst(7)),
                                                        version: version, size: size))
            }
        }
        return .failure(issue)
    }

    private func installerURL(_ asset: Asset) -> URL? {
        guard let rawURL = asset.browser_download_url,
              let url = URLComponents(string: rawURL),
              url.scheme?.lowercased() == "https", url.host?.lowercased() == "github.com",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil
        else { return nil }
        let encoded = url.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        let path = encoded.compactMap { $0.removingPercentEncoding }
        guard encoded.count == 7, path.count == 7, path[0].isEmpty,
              [Self.repository, Self.legacyRepository].contains(where: {
                  (path[1] + "/" + path[2]).lowercased() == $0.lowercased()
              }),
              path[3] == "releases", path[4] == "download", path[5] == tag_name,
              path[6].lowercased() == asset.name.lowercased(),
              path.dropFirst().allSatisfy({ !$0.contains("/") && !$0.contains("\\") && $0 != "." && $0 != ".." })
        else { return nil }
        return url.url
    }

}

@MainActor
final class UpdateChecker: ObservableObject {
    enum Status {
        case idle, upToDate, available(UpdateInstaller.Archive), missingArchive(ReleaseVersion, String)
        case failed(String), prepared(URL)
    }

    struct Notice: Identifiable {
        let id = UUID()
        let title: String
        let message: String
        var archive: UpdateInstaller.Archive? = nil
    }

    @Published var notice: Notice?
    @Published private(set) var installing = false
    @Published private(set) var checking = false
    @Published private(set) var status: Status = .idle
    let installedVersion = AppVersion.current
    private var checkedAtLaunch = false
    private var reportResult = false
    private var showAvailabilityNotice = false

    func checkAutomatically() {
        guard !checkedAtLaunch else { return }
        checkedAtLaunch = true
        check(manual: false)
    }

    func check(manual: Bool = true, notifyAvailability: Bool = true) {
        guard !installing else { return }
        reportResult = reportResult || manual
        showAvailabilityNotice = showAvailabilityNotice || notifyAvailability
        guard !checking else { return }
        checking = true
        Task { await fetchLatestRelease() }
    }

    private func fetchLatestRelease() async {
        defer {
            checking = false
            reportResult = false
            showAvailabilityNotice = false
        }
        var request = URLRequest(url: GitHubMusicRelease.latestURL,
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Wyrm", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode
            if let message = GitHubMusicRelease.responseError(status: status) {
                Self.log.error("GitHub Releases HTTP \(status ?? 0, privacy: .public)")
                report(message)
                return
            }
            present(try JSONDecoder().decode(GitHubMusicRelease.self, from: data))
        } catch {
            Self.log.error("GitHub Releases: \(String(reflecting: type(of: error)), privacy: .public) (\((error as NSError).code, privacy: .public))")
            report("No se pudo consultar la versión en GitHub. Comprueba la conexión e inténtalo de nuevo.")
        }
    }

    private func present(_ release: GitHubMusicRelease) {
        guard let installedText = installedVersion,
              let installed = ReleaseVersion(installedText),
              !release.draft, !release.prerelease,
              let latest = release.version else {
            report("No se pudo determinar la versión de la aplicación o de la publicación en GitHub.")
            return
        }
        if latest > installed {
            let archive: UpdateInstaller.Archive
            switch release.archive(for: latest) {
            case let .success(value):
                archive = value
            case let .failure(issue):
                Self.log.error("ZIP \(latest.archiveVersion, privacy: .public): \(issue.rawValue, privacy: .public)")
                status = .missingArchive(latest, issue.localizedDescription)
                if showAvailabilityNotice {
                    notice = Notice(title: "Actualización no disponible",
                                    message: "Versión \(latest.archiveVersion). \(issue.localizedDescription)")
                }
                return
            }
            status = .available(archive)
            if showAvailabilityNotice {
                notice = Notice(
                    title: "Actualización disponible",
                    message: "Wyrm descargará y verificará la versión \(latest.archiveVersion) para instalarla manualmente.",
                    archive: archive
                )
            }
        } else {
            status = .upToDate
            if reportResult {
                notice = Notice(title: "Wyrm está al día", message: "Versión instalada \(installedText).")
            }
        }
    }

    private static let log = Logger(subsystem: "com.local.musicalocal", category: "Actualizaciones")

    func prepare(_ archive: UpdateInstaller.Archive) {
        guard !installing, !checking else { return }
        installing = true
        Task { await performPreparation(archive) }
    }

    private func performPreparation(_ archive: UpdateInstaller.Archive) async {
        defer { installing = false }
        do {
            let directory = try await Task.detached {
                try await UpdateInstaller.prepare(archive)
            }.value
            status = .prepared(directory)
            showPreparedUpdate(directory)
            notice = Notice(title: "Actualización verificada",
                            message: "Cierra Wyrm y guarda una copia de la aplicación actual. Luego instala la aplicación verificada desde la carpeta abierta en Finder.")
        } catch {
            let reason = (error as? UpdateInstaller.InstallError)?.rawValue ?? "preparation"
            Self.log.error("Preparación: \(reason, privacy: .public) (\((error as NSError).code, privacy: .public))")
            notice = Notice(title: "No se pudo preparar la actualización", message: ((error as? UpdateInstaller.InstallError) ?? .preparation).localizedDescription)
        }
    }

    func showPreparedUpdate(_ directory: URL) {
        NSWorkspace.shared.open(directory)
    }

    private func report(_ message: String) {
        status = .failed(message)
        if reportResult {
            notice = Notice(title: "No se pudo buscar actualizaciones", message: message)
        }
    }
}
