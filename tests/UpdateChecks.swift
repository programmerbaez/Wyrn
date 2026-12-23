import CryptoKit
import Foundation

@main
enum UpdateChecks {
    static let version = ReleaseVersion("1.1.0")!
    static let digest = String(repeating: "a", count: 64)

    static func main() throws {
        try checkReleaseSelection()
        let work = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try checkPackages(work)
        if CommandLine.arguments.count >= 4 {
            let metadata = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
            let release = try JSONDecoder().decode(GitHubMusicRelease.self, from: metadata)
            let archive = try release.archive(for: version).get()
            let published = URL(fileURLWithPath: CommandLine.arguments[3])
            try requireError(.package) { try UpdateInstaller.prepareDownloadedArchive(published, archive: archive) }
            print("Publicación real: huella y tamaño coinciden; contiene un parche sin Wyrm.app.")
        }
        if CommandLine.arguments.count == 5 {
            let local = URL(fileURLWithPath: CommandLine.arguments[4])
            let directory = try UpdateInstaller.prepareDownloadedArchive(local, archive: archive(for: local))
            try FileManager.default.removeItem(at: directory)
            print("ZIP local de build-compact.sh: extracción, identidad y firma verificadas.")
        }
        print("Pruebas de actualizaciones correctas.")
    }

    static func checkReleaseSelection() throws {
        func asset(_ tag: String, _ name: String = "Wyrm V1.1.0.zip") -> [String: Any] {
            let file = name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)!
            return ["name": name, "state": "uploaded", "digest": "sha256:" + digest, "size": 1024,
                    "browser_download_url": "https://github.com/programmerbaez/Wyrn/releases/download/\(tag)/\(file)"]
        }
        func release(_ tag: String, _ assets: [[String: Any]]) throws -> GitHubMusicRelease {
            let response: [String: Any] = ["tag_name": tag, "draft": false, "prerelease": false, "assets": assets]
            return try JSONDecoder().decode(GitHubMusicRelease.self, from: JSONSerialization.data(withJSONObject: response))
        }
        func expect(_ issue: GitHubMusicRelease.ArchiveIssue, _ assets: [[String: Any]]) throws {
            switch try release("V1.1.0", assets).archive(for: version) {
            case let .failure(actual): precondition(actual == issue)
            case .success: preconditionFailure("ZIP inválido aceptado")
            }
        }

        for tag in ["v1.1.0", "1.1.0", "V1.1.0"] {
            let response = try release(tag, [asset(tag), asset(tag, "Wyrm.V1.1.0.zip")])
            let archive = try response.archive(for: version).get()
            precondition(response.version == version && archive.sha256 == digest)
            precondition(archive.url.absoluteString.contains("Wyrm%20V1.1.0.zip"))
        }
        let dot = try release("V1.1.0", [asset("V1.1.0", "wyrm.v1.1.0.ZIP")]).archive(for: version).get()
        precondition(dot.url.lastPathComponent == "wyrm.v1.1.0.ZIP")
        try expect(.missing, [])
        try expect(.missing, [asset("V1.1.0", "Wyrm-1.1.0.dmg")])
        try expect(.missing, [asset("V1.1.0", "source.zip")])
        let good = asset("V1.1.0")
        var invalid = good
        invalid["state"] = "new"
        try expect(.uploading, [invalid])
        invalid = good
        invalid.removeValue(forKey: "digest")
        try expect(.digest, [invalid])
        invalid["digest"] = "sha256:" + String(repeating: "z", count: 64)
        try expect(.digest, [invalid])
        for url in [
            "https://github.com/someone/Wyrn/releases/download/V1.1.0/Wyrm%20V1.1.0.zip",
            "https://example.com/programmerbaez/Wyrn/releases/download/V1.1.0/Wyrm%20V1.1.0.zip",
            "https://github.com/programmerbaez%2FWyrn/releases/download/V1.1.0/Wyrm%20V1.1.0.zip",
            "https://github.com/programmerbaez/Wyrn/releases/download/V1.0.3/Wyrm%20V1.1.0.zip"
        ] {
            invalid = good
            invalid["browser_download_url"] = url
            try expect(.url, [invalid])
        }
        let previous = try release("V1.0.3", [])
        precondition(previous.version! < version && !(version > version))
        let errors = [404, 403, 429].compactMap { GitHubMusicRelease.responseError(status: $0) }
        precondition(Set(errors).count == 3 && GitHubMusicRelease.responseError(status: 200) == nil)
    }

    static func archive(for file: URL) throws -> UpdateInstaller.Archive {
        let data = try Data(contentsOf: file)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return .init(url: file, sha256: hash, version: version, size: Int64(data.count))
    }

    static func requireError<T>(_ expected: UpdateInstaller.InstallError, _ call: () throws -> T) throws {
        do {
            _ = try call()
            preconditionFailure("Se esperaba el error \(expected)")
        } catch let actual as UpdateInstaller.InstallError {
            precondition(actual == expected, "Se esperaba \(expected), se obtuvo \(actual)")
        }
    }

    static func checkPackages(_ work: URL) throws {
        let files = FileManager.default
        let zip = work.appendingPathComponent("good.zip")
        let valid = try archive(for: zip)
        try UpdateInstaller.verifyChecksum(of: zip, expected: valid.sha256, size: valid.size)
        try requireError(.checksum) { try UpdateInstaller.verifyChecksum(of: zip, expected: digest, size: valid.size) }
        try requireError(.incomplete) { try UpdateInstaller.verifyChecksum(of: zip, expected: valid.sha256, size: valid.size + 1) }
        let prepared = try UpdateInstaller.prepareDownloadedArchive(zip, archive: valid)
        defer { try? files.removeItem(at: prepared) }
        precondition(files.fileExists(atPath: prepared.appendingPathComponent("Wyrm.app/Contents/MacOS/Wyrm").path))
        precondition(files.fileExists(atPath: prepared.appendingPathComponent("Wyrm V1.1.0.zip").path))
        for (name, issue): (String, UpdateInstaller.InstallError) in [
            ("source", .package), ("wrong-id", .signature), ("unsigned", .signature),
            ("unsafe", .unsafe), ("traversal", .unsafe), ("corrupt", .corrupt)
        ] {
            let file = work.appendingPathComponent(name + ".zip")
            try requireError(issue) { try UpdateInstaller.prepareDownloadedArchive(file, archive: archive(for: file)) }
        }
        // Simula la conservación y restauración manual del respaldo tras una preparación fallida.
        let installed = work.appendingPathComponent("installed.app")
        let backup = work.appendingPathComponent("backup.app")
        let executable = "Contents/MacOS/Wyrm"
        let before = try Data(contentsOf: installed.appendingPathComponent(executable))
        let saved = try Data(contentsOf: backup.appendingPathComponent(executable))
        precondition(before == saved)
        try files.moveItem(at: installed, to: work.appendingPathComponent("old.app"))
        try files.copyItem(at: backup, to: installed)
        let restored = try Data(contentsOf: installed.appendingPathComponent(executable))
        precondition(restored == before)
    }
}
