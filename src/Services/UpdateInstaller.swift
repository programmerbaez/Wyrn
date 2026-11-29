import CryptoKit
import Darwin
import Foundation
import UpdateArchive

enum UpdateInstaller {
    struct Archive {
        let url: URL
        let sha256: String
        let version: ReleaseVersion
        let size: Int64
    }

    enum InstallError: String, LocalizedError {
        case download, incomplete, checksum, corrupt, unsafe, package, compatibility, signature, preparation

        var errorDescription: String? {
            switch self {
            case .download: return "No se pudo descargar el archivo ZIP desde GitHub."
            case .incomplete: return "El tamaño del ZIP descargado no coincide con el publicado en GitHub. Intenta descargarlo de nuevo."
            case .checksum: return "El contenido del ZIP no coincide con la huella SHA-256 publicada en GitHub."
            case .corrupt: return "El ZIP está dañado o no se pudo leer por completo."
            case .unsafe: return "El ZIP contiene rutas, enlaces o archivos que no se pueden extraer de forma segura."
            case .package: return "El ZIP no contiene una aplicación Wyrm válida para la versión anunciada."
            case .compatibility: return "La nueva versión requiere otro procesador o una versión más reciente de macOS."
            case .signature: return "La firma o la identidad de la aplicación descargada no es válida."
            case .preparation: return "No se pudo preparar la copia para instalarla. Comprueba el espacio disponible e inténtalo de nuevo."
            }
        }
    }

    private static let bundleID = "com.local.musicalocal"
    private static let appNames = ["Wyrm.app", "MusicaLocal.app"]
    private static let maximumExpandedSize = 512 * 1024 * 1024

    private final class DownloadDelegate: NSObject, URLSessionTaskDelegate {
        static func allows(_ url: URL?) -> Bool {
            guard let url = url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil,
                  url.port == nil else { return false }
            return ["github.com", "release-assets.githubusercontent.com",
                    "objects.githubusercontent.com"].contains(url.host?.lowercased() ?? "")
        }

        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(Self.allows(request.url) ? request : nil)
        }
    }

    static func prepare(_ archive: Archive) async throws -> URL {
        guard DownloadDelegate.allows(archive.url) else { throw InstallError.download }
        let session = URLSession(configuration: .ephemeral, delegate: DownloadDelegate(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let request = URLRequest(url: archive.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        let download: URL
        let response: URLResponse
        do {
            (download, response) = try await session.download(for: request)
        } catch {
            throw InstallError.download
        }
        defer { try? FileManager.default.removeItem(at: download) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              DownloadDelegate.allows(response.url) else { throw InstallError.download }
        return try prepareDownloadedArchive(download, archive: archive)
    }

    static func prepareDownloadedArchive(_ zip: URL, archive: Archive) throws -> URL {
        try verifyChecksum(of: zip, expected: archive.sha256, size: archive.size)
        let files = FileManager.default
        let directory = files.temporaryDirectory.appendingPathComponent("Wyrm-\(UUID().uuidString)", isDirectory: true)
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                      attributes: [.posixPermissions: 0o700])
        } catch {
            throw InstallError.preparation
        }
        var prepared = false
        defer { if !prepared { try? files.removeItem(at: directory) } }

        let app = try extract(zip, to: directory)
        try validate(app, version: archive.version)
        do {
            try files.copyItem(at: zip, to: directory.appendingPathComponent("Wyrm V\(archive.version.archiveVersion).zip"))
        } catch {
            throw InstallError.preparation
        }
        prepared = true
        return directory
    }

    static func verifyChecksum(of file: URL, expected: String, size: Int64) throws {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var hash = SHA256()
        var bytes: Int64 = 0
        while let chunk = try input.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            bytes += Int64(chunk.count)
            guard bytes <= size else { throw InstallError.incomplete }
            hash.update(data: chunk)
        }
        guard bytes == size else { throw InstallError.incomplete }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard digest == expected else { throw InstallError.checksum }
    }

    private static func extract(_ zip: URL, to directory: URL) throws -> URL {
        guard let reader = archive_read_new() else { throw InstallError.corrupt }
        defer { _ = archive_read_free(reader) }
        // ARCHIVE_OK = 0, ARCHIVE_EOF = 1.
        guard archive_read_support_format_zip_seekable(reader) == 0,
              archive_read_open_filename(reader, zip.path, 64 * 1024) == 0 else { throw InstallError.corrupt }

        var entry: OpaquePointer?
        var result = archive_read_next_header(reader, &entry)
        var appName: String?
        var paths = Set<String>()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var remaining = maximumExpandedSize
        while result == 0, let current = entry {
            guard let rawPath = archive_entry_pathname_utf8(entry),
                  let path = String(validatingUTF8: rawPath) else { throw InstallError.unsafe }
            let type = archive_entry_filetype(current)
            let isDirectory = type == S_IFDIR
            let relative = isDirectory && path.hasSuffix("/") ? String(path.dropLast()) : path
            let parts = relative.split(separator: "/", omittingEmptySubsequences: false)
            guard paths.count < 20_000, parts.count <= 64,
                  parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") }),
                  paths.insert(relative.precomposedStringWithCanonicalMapping.lowercased()).inserted,
                  archive_entry_symlink(current) == nil, archive_entry_hardlink(current) == nil,
                  isDirectory || type == S_IFREG else { throw InstallError.unsafe }

            let root = String(parts[0])
            if root != "__MACOSX" {
                guard appNames.contains(root), appName == nil || appName == root else { throw InstallError.package }
                guard parts.count == 1 ? isDirectory : parts[1] == "Contents" else { throw InstallError.package }
                appName = root
            }
            let output = directory.appendingPathComponent(relative)
            do {
                let handle = root == "__MACOSX" ? nil : try createOutput(output, directory: isDirectory,
                                                                        mode: archive_entry_perm(current))
                defer { try? handle?.close() }
                while true {
                    let count = buffer.withUnsafeMutableBytes { archive_read_data(reader, $0.baseAddress, $0.count) }
                    guard count >= 0 else { throw InstallError.corrupt }
                    if count == 0 { break }
                    remaining -= count
                    guard remaining >= 0, !isDirectory else { throw InstallError.unsafe }
                    try handle?.write(contentsOf: Data(buffer.prefix(count)))
                }
                try handle?.synchronize()
            } catch let error as InstallError {
                throw error
            } catch {
                throw InstallError.preparation
            }
            result = archive_read_next_header(reader, &entry)
        }
        guard result == 1 else { throw InstallError.corrupt }
        guard let appName = appName else { throw InstallError.package }
        return directory.appendingPathComponent(appName, isDirectory: true)
    }

    private static func createOutput(_ url: URL, directory: Bool, mode: mode_t) throws -> FileHandle? {
        let files = FileManager.default
        try files.createDirectory(at: directory ? url : url.deletingLastPathComponent(),
                                  withIntermediateDirectories: true)
        if directory { return nil }
        let permissions: mode_t = mode & 0o111 == 0 ? 0o644 : 0o755
        let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, permissions)
        guard descriptor >= 0 else { throw errno == EEXIST ? InstallError.unsafe : InstallError.preparation }
        return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    private static func validate(_ app: URL, version: ReleaseVersion) throws {
        let contents = app.appendingPathComponent("Contents", isDirectory: true)
        let plist = contents.appendingPathComponent("Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any],
              info["CFBundlePackageType"] as? String == "APPL",
              let versionText = info["CFBundleShortVersionString"] as? String,
              ReleaseVersion(versionText) == version,
              let binary = info["CFBundleExecutable"] as? String,
              !binary.isEmpty, !binary.contains("/"), !binary.contains("\\"), binary != ".", binary != "..",
              let bundle = Bundle(url: app),
              let executable = bundle.executableURL,
              executable.path == contents.appendingPathComponent("MacOS").appendingPathComponent(binary).path,
              (try? executable.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
              FileManager.default.isExecutableFile(atPath: executable.path) else { throw InstallError.package }
        guard info["CFBundleIdentifier"] as? String == bundleID else { throw InstallError.signature }

        #if arch(arm64)
        let requiredCPU = CPU_TYPE_ARM64
        #else
        let requiredCPU = CPU_TYPE_X86_64
        #endif
        let currentOS = ProcessInfo.processInfo.operatingSystemVersion
        let installedOS = ReleaseVersion("\(currentOS.majorVersion).\(currentOS.minorVersion).\(currentOS.patchVersion)")!
        guard let minimumText = info["LSMinimumSystemVersion"] as? String,
              let minimumOS = ReleaseVersion(minimumText), minimumOS <= installedOS,
              bundle.executableArchitectures?.contains(NSNumber(value: requiredCPU)) == true else {
            throw InstallError.compatibility
        }
        let verifier = Process()
        verifier.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        verifier.arguments = ["--verify", "--deep", "--strict", "-R=identifier \"\(bundleID)\"", app.path]
        verifier.standardOutput = FileHandle.nullDevice
        verifier.standardError = FileHandle.nullDevice
        do {
            try verifier.run()
            verifier.waitUntilExit()
        } catch { throw InstallError.signature }
        guard verifier.terminationStatus == 0 else { throw InstallError.signature }
    }
}
