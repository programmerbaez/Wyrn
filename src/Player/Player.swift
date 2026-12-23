// Música Local — Player
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Reproductor

final class Player: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var tracks: [Track] = [] {
        didSet {
            guard !tracks.elementsEqual(oldValue, by: Self.sameTrackContent) else { return }
            if tracks.isEmpty {
                searchKeys.removeAll()
            } else if !searchKeys.isEmpty && !tracks.elementsEqual(oldValue, by: { $0.id == $1.id }) {
                let ids = Set(tracks.map(\.id))
                searchKeys = searchKeys.filter { ids.contains($0.key) }
            }
            rebuildVisible()
        }
    }
    @Published private(set) var visible: [Track] = []
    @Published var query = "" {
        didSet { if oldValue != query { scheduleSearch() } }
    }
    @Published private(set) var libraryFilter: LibraryGroup?
    var libraryBrowseTracks: [Track] { sortedCandidates }

    @Published private(set) var sortKey: SortKey?
    @Published private(set) var ascending = true

    private var pendingSearch: DispatchWorkItem?
    private var appliedQuery = ""
    private var searchLocale = Locale.current
    private var searchKeys: [String: SearchKey] = [:]
    private var sortedCandidates: [Track] = []

    @Published private(set) var playlists = PlaylistStore.load()
    @Published private(set) var activePlaylistID: Playlist.ID?
    @Published private(set) var unavailablePlaylistPaths: [String] = []

    var activePlaylist: Playlist? { playlists.first { $0.id == activePlaylistID } }

    /// Mientras suena un álbum, la secuencia son solo sus canciones, se navegue donde se navegue.
    @Published private(set) var playingAlbum: Album?
    private var sequence: [Track] { playingAlbum?.tracks ?? visible }

    func playAlbum(_ album: Album, startingAt track: Track? = nil) {
        guard let first = track ?? (shuffle ? album.tracks.randomElement() : album.tracks.first) else { return }
        playingAlbum = album
        shufflePlayed = [first.id]
        rebuildShufflePlan()
        play(first)
    }

    func endAlbumPlayback() {
        guard playingAlbum != nil else { return }
        playingAlbum = nil
        shufflePlayed = nowPlaying.map { [$0.id] } ?? []
        rebuildShufflePlan()
    }

    /// Reproducción elegida desde la biblioteca o una lista: abandona el álbum.
    func playFromLibrary(_ track: Track) {
        endAlbumPlayback()
        play(track)
    }

    /// Posición en la secuencia; si suena algo ajeno (cola manual), la última posición conocida.
    private func sequenceIndex(in list: [Track]) -> Int? {
        guard let current = nowPlaying else { return nil }
        if let index = list.firstIndex(where: { $0.id == current.id }) { return index }
        guard playingAlbum != nil else { return nil }
        return history.reversed().lazy.compactMap { id in list.firstIndex { $0.id == id } }.first
    }

    @Published var selectedID: String?
    @Published private(set) var scrollRequest: ScrollRequest?

    @Published private(set) var nowPlaying: Track? {
        didSet {
            if oldValue?.id != nowPlaying?.id { onTrackChange?(nowPlaying) }
            bridge?.scheduleRefresh()
        }
    }
    @Published private(set) var isPlaying = false {
        didSet { bridge?.scheduleRefresh() }
    }
    @Published private(set) var folderURL: URL?
    @Published private(set) var folderName = ""
    @Published private(set) var missingFolder: String?
    @Published private(set) var isScanning = false
    @Published private(set) var metaDone = 0
    @Published private(set) var metaTotal = 0

    @Published var volume: Double = 0.8 {
        didSet {
            player?.volume = Float(volume)
            enhanced?.setVolume(volume)
            UserDefaults.standard.set(volume, forKey: "volume")
            if volume > 0.01 {
                lastNonZeroVolume = volume
                UserDefaults.standard.set(volume, forKey: "lastVolume")
            }
        }
    }

    @Published var shuffle = false {
        didSet {
            UserDefaults.standard.set(shuffle, forKey: "shuffle")
            shufflePlayed = nowPlaying.map { [$0.id] } ?? []
            rebuildShufflePlan()
        }
    }

    @Published var repeatMode: RepeatMode = .off {
        didSet { UserDefaults.standard.set(repeatMode.rawValue, forKey: "repeatMode") }
    }

    @Published var audioEnhancementEnabled = false {
        didSet {
            UserDefaults.standard.set(audioEnhancementEnabled, forKey: "audioEnhancementEnabled")
            if oldValue != audioEnhancementEnabled { switchAudioBackend() }
        }
    }
    @Published var audioProfile: AudioProfile = .balanced {
        didSet {
            UserDefaults.standard.set(audioProfile.rawValue, forKey: "audioProfile")
            enhanced?.setProfile(audioProfile)
        }
    }

    let clock = PlaybackClock()
    var isSeeking = false
    var onTrackChange: ((Track?) -> Void)?

    var currentPosition: Double { enhanced?.currentTime ?? player?.currentTime ?? 0 }

    private var metadataWriteURL: URL?
    private var pendingMetadataPlayback: (Track, Bool)?
    private var player: AVAudioPlayer?
    private var enhanced: AudioEnhancementEngine?
    @Published private(set) var audioEngineWarning: String?
    private var timer: Timer?
    private var cache: LibraryCache?
    private let libraryCacheWriteQueue = DispatchQueue(label: "musicalocal.library-cache", qos: .utility)
    private var failures = 0
    @Published private(set) var upcomingQueue: [Track] = []
    private(set) var history: [String] = []
    private var shufflePlayed = Set<String>()
    /// Orden aleatorio ya decidido: la cola visual y el botón Siguiente consumen la misma secuencia.
    @Published private(set) var shufflePlan: [Track] = []
    private var shufflePlanIDs = Set<String>()
    private var lastNonZeroVolume = 0.8
    private var scrollNonce = 0
    private var bridge: NowPlayingBridge?

    private var generation = 0
    private let genLock = NSLock()
    private let libraryScanQueue = DispatchQueue(label: "com.local.musicalocal.library-scan", qos: .background)

    static let exts: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf"]

    private var cacheEnabled: Bool {
        UserDefaults.standard.bool(forKey: "cacheEnabled")
    }

    override init() {
        super.init()
        let ud = UserDefaults.standard
        ud.register(defaults: [
            "cacheEnabled": true,
            "theme": AppTheme.system.rawValue,
            "volume": 0.8,
            "lastVolume": 0.8,
            "shuffle": false,
            "repeatMode": RepeatMode.off.rawValue
        ])
        lastNonZeroVolume = max(ud.double(forKey: "lastVolume"), 0.1)
        volume = ud.double(forKey: "volume")
        shuffle = ud.bool(forKey: "shuffle")
        repeatMode = RepeatMode(rawValue: ud.string(forKey: "repeatMode") ?? "") ?? .off
        // Por seguridad, el motor experimental está desactivado por defecto.
        audioProfile = AudioProfile(rawValue: ud.string(forKey: "audioProfile") ?? "") ?? .balanced
        audioEnhancementEnabled = ud.bool(forKey: "audioEnhancementEnabled")
        bridge = NowPlayingBridge(player: self)
        ShortcutManager.shared.start(player: self)
        if ud.bool(forKey: "setupCompleted") { restoreLastFolder() }
    }

    // MARK: Generación (cancelación de escaneos antiguos)

    private func bumpGeneration() -> Int {
        genLock.lock(); defer { genLock.unlock() }
        generation += 1
        return generation
    }

    private func isCurrent(_ g: Int) -> Bool {
        genLock.lock(); defer { genLock.unlock() }
        return generation == g
    }

    // MARK: Carpeta

    private func restoreLastFolder() {
        if let saved = SettingsStore.load()?.folderPath {
            var exists: ObjCBool = false
            if FileManager.default.fileExists(atPath: saved, isDirectory: &exists), exists.boolValue {
                loadFolder(URL(fileURLWithPath: saved, isDirectory: true))
                return
            }
        }
        guard cacheEnabled, let c = CacheStore.load() else { return }
        cache = c
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: c.folderPath, isDirectory: &isDir), isDir.boolValue {
            loadFolder(URL(fileURLWithPath: c.folderPath, isDirectory: true))
        } else {
            missingFolder = c.folderPath
        }
    }

    /// Reinicia únicamente la selección de biblioteca durante el asistente inicial.
    func resetLibraryForSetup() {
        stopPlayback()
        _ = bumpGeneration()
        playingAlbum = nil
        libraryFilter = nil
        folderURL = nil
        folderName = ""
        missingFolder = nil
        cache = nil
        ArtworkStore.shared.setLibraryTracks([])
        tracks = []
        history = []
        upcomingQueue = []
        shufflePlan = []
        shufflePlanIDs = []
        shufflePlayed = []
        selectedID = nil
        isScanning = false
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Elegir"
        panel.message = "Selecciona la carpeta con tu música"
        panel.directoryURL = folderURL
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadFolder(url)
    }

    func reload() {
        guard let u = folderURL else { return }
        ArtworkStore.shared.reset(clearDisk: true)
        loadFolder(u, useCache: false)
    }

    func loadFolder(_ url: URL, useCache: Bool = true) {
        stopPlayback()
        let g = bumpGeneration()
        playingAlbum = nil
        libraryFilter = nil
        folderURL = url
        SettingsStore.shared.scheduleSave()
        folderName = url.lastPathComponent
        missingFolder = nil
        history = []
        upcomingQueue = []
        shufflePlan = []
        shufflePlanIDs = []
        shufflePlayed = []
        selectedID = nil
        ArtworkStore.shared.reset(clearDisk: false)
        ArtworkStore.shared.setLibraryTracks([])
        tracks = []
        isScanning = true
        metaDone = 0
        metaTotal = 0

        let usable = useCache && cacheEnabled
            && cache?.folderPath == url.path
            && cache?.version == LibraryCache.currentVersion
        let cached: [String: CachedTrack] = usable ? (cache?.entries ?? [:]) : [:]

        libraryScanQueue.async { [weak self] in
            guard let self = self, self.isCurrent(g) else { return }

            var initial: [Track] = []
            var pending: [Track] = []
            let keys: [URLResourceKey] = [.contentModificationDateKey]

            if let en = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) {
                for case let file as URL in en {
                    guard self.isCurrent(g) else { return }
                    guard Player.exts.contains(file.pathExtension.lowercased()) else { continue }
                    let mtime = (try? file.resourceValues(forKeys: Set(keys)))?
                        .contentModificationDate?.timeIntervalSince1970 ?? 0
                    if let c = cached[file.path], c.mtime == mtime {
                        initial.append(Track(url: file, title: c.title, artist: c.artist,
                                             album: c.album, genre: c.genre ?? "", albumArtist: c.albumArtist ?? "",
                                             duration: c.duration,
                                             mtime: mtime, loaded: true))
                    } else {
                        let parsed = FilenameParser.parse(file.deletingPathExtension().lastPathComponent)
                        let t = Track(url: file,
                                      title: parsed.title,
                                      artist: parsed.artist ?? "",
                                      album: "", duration: 0,
                                      mtime: mtime, loaded: false)
                        initial.append(t)
                        pending.append(t)
                    }
                }
            }

            initial.sort { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
            let pendingCount = pending.count

            DispatchQueue.main.sync {
                guard self.isCurrent(g) else { return }
                self.tracks = initial
                self.metaTotal = pendingCount
                self.saveCache()
                if pendingCount == 0 {
                    self.refreshAlbumArtwork()
                    self.isScanning = false
                }
            }
            if pendingCount == 0 { return }

            // Los lotes cortos permiten reajustar la prioridad al reproducir o pausar.
            let chunkSize = 8
            let workerCount = 2
            var start = 0
            var buffered: [Track] = []
            var nextUpdate = DispatchTime.now() + .milliseconds(250)
            while start < pending.count {
                guard self.isCurrent(g) else { return }
                let qos: DispatchQoS.QoSClass = DispatchQueue.main.sync {
                    self.isPlaying ? .background : .utility
                }
                let end = min(start + chunkSize, pending.count)
                let chunk = Array(pending[start..<end])
                let workers = min(workerCount, chunk.count)
                let group = DispatchGroup()
                let results = MetadataBatch()
                for worker in 0..<workers {
                    DispatchQueue.global(qos: qos).async(group: group) {
                        var updated: [Track] = []
                        for index in stride(from: worker, to: chunk.count, by: workers) {
                            guard self.isCurrent(g) else { return }
                            updated.append(autoreleasepool { Player.readTrack(chunk[index]) })
                        }
                        results.append(updated)
                    }
                }
                group.wait()
                guard self.isCurrent(g) else { return }
                buffered.append(contentsOf: results.tracks)
                start = end

                let finished = end == pendingCount
                guard finished || DispatchTime.now() >= nextUpdate else {
                    continue
                }
                // Esperar la publicación evita acumular actualizaciones si la ventana está ocupada.
                DispatchQueue.main.sync {
                    guard self.isCurrent(g) else { return }
                    self.apply(buffered)
                    self.metaDone = end
                    if finished {
                        self.refreshAlbumArtwork()
                        self.isScanning = false
                        self.saveCache()
                    }
                }
                buffered.removeAll(keepingCapacity: true)
                nextUpdate = DispatchTime.now() + .milliseconds(250)
            }
        }
    }

    private final class MetadataBatch {
        private let lock = NSLock()
        private var results: [Track] = []

        var tracks: [Track] {
            lock.lock()
            defer { lock.unlock() }
            return results
        }

        func append(_ tracks: [Track]) {
            lock.lock()
            defer { lock.unlock() }
            results.append(contentsOf: tracks)
        }
    }

    // MARK: Metadatos

    static func readTrack(_ t: Track) -> Track {
        var r = t
        let asset = AVURLAsset(url: t.url)
        let md = asset.commonMetadata

        func str(_ key: AVMetadataKey) -> String {
            let items = AVMetadataItem.metadataItems(from: md, withKey: key, keySpace: .common)
            return (items.first?.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let flacTags = t.url.pathExtension.lowercased() == "flac" ? MetadataWriter.flacLibraryTags(for: t.url) : [:]
        func tag(_ tag: MusicTag, fallback key: AVMetadataKey) -> String {
            if let text = flacTags[tag]?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                return text
            }
            return str(key)
        }
        var title = tag(.title, fallback: .commonKeyTitle)
        let commonArtists = AVMetadataItem.metadataItems(from: md, withKey: AVMetadataKey.commonKeyArtist, keySpace: .common)
            .compactMap(\.stringValue)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let flacArtist = flacTags[.artist]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var artist = flacArtist.isEmpty ? commonArtists.joined(separator: " / ") : flacArtist
        let parsed = FilenameParser.parse(t.url.deletingPathExtension().lastPathComponent)

        if title.isEmpty {
            title = parsed.title
            if artist.isEmpty, let a = parsed.artist { artist = a }
        } else if artist.isEmpty, let a = parsed.artist,
                  parsed.title.caseInsensitiveCompare(title) == .orderedSame {
            artist = a                                   // archivo "Artista - Título" con etiqueta de título
        }

        r.title = title
        r.artist = artist
        r.album = tag(.album, fallback: .commonKeyAlbumName)
        let metadata = asset.metadata
        r.albumArtist = flacTags[.albumArtist]?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? Self.metadataText(in: metadata, identifiers: [.iTunesMetadataAlbumArtist, .id3MetadataBand])
        if let genre = flacTags[.genre] {
            r.genre = genre.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            let identifiers: [AVMetadataIdentifier] = [
                .id3MetadataContentType, .iTunesMetadataUserGenre, .iTunesMetadataPredefinedGenre,
                .quickTimeMetadataGenre, .quickTimeUserDataGenre
            ]
            r.genre = Self.metadataText(in: metadata, identifiers: identifiers)
        }
        let d = asset.duration.seconds
        r.duration = d.isFinite ? d : 0
        r.loaded = true
        return r
    }

    private static func metadataText(in items: [AVMetadataItem], identifiers: [AVMetadataIdentifier]) -> String {
        identifiers.lazy
            .flatMap { AVMetadataItem.metadataItems(from: items, filteredByIdentifier: $0) }
            .compactMap { $0.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
    }

    private func apply(_ updated: [Track]) {
        var copy = tracks
        var index: [String: Int] = [:]
        for (i, t) in copy.enumerated() { index[t.id] = i }
        for u in updated {
            if let i = index[u.id] { copy[i] = u }
        }
        tracks = copy
        if let id = nowPlaying?.id, let u = updated.first(where: { $0.id == id }) {
            nowPlaying = u
        }
    }

    func isOpenForPlayback(_ url: URL) -> Bool {
        guard let current = nowPlaying?.url else { return false }
        return current.resolvingSymlinksInPath() == url.resolvingSymlinksInPath()
    }

    func closePlaybackForMetadata(_ url: URL) {
        if isOpenForPlayback(url) { stopPlayback() }
    }

    func beginMetadataReplacement(_ url: URL) throws {
        guard metadataWriteURL == nil, !isOpenForPlayback(url), !isScanning else {
            throw MetadataError("Detén esta canción o espera a que finalice la lectura de la biblioteca.")
        }
        metadataWriteURL = url.resolvingSymlinksInPath()
    }

    private func refreshAlbumArtwork() {
        ArtworkStore.shared.setLibraryTracks(tracks)
        if nowPlaying != nil { onTrackChange?(nowPlaying) }
        bridge?.refreshArtwork()
    }

    func finishMetadataReplacement(_ updated: Track?) {
        if let updated = updated {
            apply([updated])
            refreshAlbumArtwork()
            upcomingQueue = upcomingQueue.map { $0.id == updated.id ? updated : $0 }
            shufflePlan = shufflePlan.map { $0.id == updated.id ? updated : $0 }
            playingAlbum?.tracks = playingAlbum?.tracks.map { $0.id == updated.id ? updated : $0 } ?? []
            saveCache()
        }
        metadataWriteURL = nil
        if let (track, recordHistory) = pendingMetadataPlayback {
            pendingMetadataPlayback = nil
            play(updated?.id == track.id ? updated ?? track : track, recordHistory: recordHistory)
        }
    }

    // MARK: Listas de reproducción

    func createPlaylist(named name: String) throws {
        let playlist = try PlaylistStore.create(named: name)
        playlists.append(playlist)
        playlists.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        selectPlaylist(playlist.id)
    }

    func selectPlaylist(_ id: Playlist.ID?) {
        guard activePlaylistID != id else { return }
        libraryFilter = nil
        activePlaylistID = id
        selectedID = nil
        if playingAlbum == nil { shufflePlayed = nowPlaying.map { [$0.id] } ?? [] }
        rebuildVisible(resetShuffle: true)
    }

    func addToPlaylist(_ track: Track, playlistID: Playlist.ID) throws {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }),
              !playlists[index].trackPaths.contains(track.id) else { return }
        var playlist = playlists[index]
        playlist.trackPaths.append(track.id)
        try updatePlaylist(playlist, at: index)
    }

    func removeFromActivePlaylist(path: String) throws {
        guard let index = playlists.firstIndex(where: { $0.id == activePlaylistID }) else { return }
        var playlist = playlists[index]
        playlist.trackPaths.removeAll { $0 == path }
        try updatePlaylist(playlist, at: index)
        if selectedID == path { selectedID = nil }
    }

    private func updatePlaylist(_ playlist: Playlist, at index: Int) throws {
        try PlaylistStore.save(playlist)
        let pathsChanged = playlists[index].trackPaths != playlist.trackPaths
        playlists[index] = playlist
        if pathsChanged && playlist.id == activePlaylistID { rebuildVisible() }
    }

    // MARK: Lista visible (filtro + orden)

    private struct SearchText {
        let original: String
        let normalized: String?

        init(_ text: String, locale: Locale) {
            original = text
            // Una búsqueda literal sobre texto plegado puede encontrar solo parte de un
            // carácter expandido (por ejemplo, «s» en «ß»). Conservamos la comparación
            // localizada de Foundation cuando la cadena sale del ASCII imprimible.
            normalized = text.utf8.allSatisfy { (32...126).contains($0) }
                ? text.folding(options: .caseInsensitive, locale: locale) : nil
        }

        func contains(_ query: SearchText) -> Bool {
            if let normalized = normalized, let needle = query.normalized {
                return normalized.range(of: needle, options: .literal) != nil
            }
            return original.localizedCaseInsensitiveContains(query.original)
        }
    }

    private struct SearchKey {
        let title: SearchText
        let artist: SearchText
        let album: SearchText

        init(_ track: Track, locale: Locale) {
            title = SearchText(track.title, locale: locale)
            artist = SearchText(track.artist, locale: locale)
            album = SearchText(track.album, locale: locale)
        }

        func describes(_ track: Track) -> Bool {
            title.original == track.title && artist.original == track.artist && album.original == track.album
        }

        func contains(_ query: SearchText) -> Bool {
            title.contains(query) || artist.contains(query) || album.contains(query)
        }
    }

    private static func sameTrackContent(_ a: Track, _ b: Track) -> Bool {
        // Track.== compara solo la identidad. Las filas también dependen de sus metadatos.
        a.id == b.id && a.title == b.title && a.artist == b.artist && a.album == b.album
            && a.genre == b.genre && a.albumArtist == b.albumArtist && a.duration == b.duration && a.mtime == b.mtime && a.loaded == b.loaded
    }

    private func scheduleSearch() {
        pendingSearch?.cancel()
        pendingSearch = nil
        let text = query.trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            applySearch(text)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            self?.pendingSearch = nil
            self?.applySearch(text)
        }
        pendingSearch = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200), execute: work)
    }

    private func applySearch(_ text: String) {
        let locale = Locale.current
        let previous = SearchText(appliedQuery, locale: locale)
        let next = SearchText(text, locale: locale)
        let sameQuery = text == appliedQuery
            || (next.normalized != nil && next.normalized == previous.normalized)
        appliedQuery = text
        guard locale != searchLocale || !sameQuery else { return }
        rebuildVisible(refreshCandidates: false)
    }

    private func refreshSortedCandidates() {
        var list = tracks
        var unavailable: [String] = []
        if let playlist = activePlaylist {
            let paths = Set(playlist.trackPaths)
            let matching = tracks.filter { paths.contains($0.id) }
            let byID = Dictionary(matching.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            list = playlist.trackPaths.compactMap { byID[$0] }
            unavailable = playlist.trackPaths.filter { byID[$0] == nil }
        }
        if unavailablePlaylistPaths != unavailable { unavailablePlaylistPaths = unavailable }
        if let key = sortKey {
            let asc = ascending
            list.sort { a, b in
                let r: ComparisonResult
                switch key {
                case .title:  r = a.title.localizedCaseInsensitiveCompare(b.title)
                case .artist: r = a.artist.localizedCaseInsensitiveCompare(b.artist)
                case .album:  r = a.album.localizedCaseInsensitiveCompare(b.album)
                case .genre:  r = a.genre.localizedCaseInsensitiveCompare(b.genre)
                case .duration:
                    r = a.duration < b.duration ? .orderedAscending
                      : (a.duration > b.duration ? .orderedDescending : .orderedSame)
                }
                if r == .orderedSame {
                    return a.url.path.localizedStandardCompare(b.url.path) == .orderedAscending
                }
                return asc ? r == .orderedAscending : r == .orderedDescending
            }
        }
        sortedCandidates = list
    }

    private func rebuildVisible(resetShuffle: Bool = false, refreshCandidates: Bool = true) {
        if refreshCandidates { refreshSortedCandidates() }
        let locale = Locale.current
        if searchLocale != locale {
            searchKeys.removeAll()
            searchLocale = locale
        }
        let query = SearchText(appliedQuery, locale: locale)
        let candidates = libraryFilter.map { group in
            sortedCandidates.filter { group.matches($0) }
        } ?? sortedCandidates
        let list = appliedQuery.isEmpty ? candidates : candidates.filter { track in
            if let key = searchKeys[track.id], key.describes(track) {
                return key.contains(query)
            }
            let key = SearchKey(track, locale: locale)
            searchKeys[track.id] = key
            return key.contains(query)
        }

        guard !list.elementsEqual(visible, by: Self.sameTrackContent) else {
            if resetShuffle && playingAlbum == nil { rebuildShufflePlan() }
            return
        }
        visible = list
        if playingAlbum != nil { return }
        let ids = Set(list.map { $0.id })
        if resetShuffle || ids != shufflePlanIDs {
            rebuildShufflePlan()
        } else if shuffle && !shufflePlan.isEmpty {
            // Al cargar metadatos, conservar el orden previsto y actualizar su información.
            let byID = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
            let updatedPlan = shufflePlan.compactMap { byID[$0.id] }
            if !updatedPlan.elementsEqual(shufflePlan, by: Self.sameTrackContent) {
                shufflePlan = updatedPlan
            }
        }
    }

    func setLibraryFilter(_ group: LibraryGroup?) {
        guard libraryFilter != group else { return }
        libraryFilter = group
        rebuildVisible(refreshCandidates: false)
        selectFirstIfNeeded()
    }

    func toggleSort(_ key: SortKey) {
        if sortKey == key {
            if ascending { ascending = false } else { sortKey = nil; ascending = true }
        } else {
            sortKey = key
            ascending = true
        }
        rebuildVisible()
    }

    // MARK: Selección y desplazamiento

    private func requestScroll(id: String, center: Bool, revealLibrary: Bool = false) {
        scrollNonce += 1
        scrollRequest = ScrollRequest(id: id, center: center, nonce: scrollNonce, revealLibrary: revealLibrary)
    }

    /// Lleva la lista hasta la canción que está sonando.
    func revealCurrent(revealLibrary: Bool = true) {
        guard let id = nowPlaying?.id, visible.contains(where: { $0.id == id }) else { return }
        requestScroll(id: id, center: true, revealLibrary: revealLibrary)
    }

    func moveSelection(_ delta: Int) {
        let list = visible
        guard !list.isEmpty else { return }
        let idx: Int
        if let sel = selectedID, let i = list.firstIndex(where: { $0.id == sel }) {
            idx = min(max(i + delta, 0), list.count - 1)
        } else if let cur = nowPlaying, let i = list.firstIndex(where: { $0.id == cur.id }) {
            idx = i
        } else {
            idx = 0
        }
        let id = list[idx].id
        selectedID = id
        requestScroll(id: id, center: false)
    }

    func playSelected() {
        guard let sel = selectedID, let t = visible.first(where: { $0.id == sel }) else { return }
        playFromLibrary(t)
    }

    func selectFirstIfNeeded() {
        if selectedID == nil || !visible.contains(where: { $0.id == selectedID }) {
            selectedID = visible.first?.id
        }
    }

    // MARK: Caché

    func saveCache() {
        guard cacheEnabled, let folder = folderURL else { return }
        var entries: [String: CachedTrack] = [:]
        for t in tracks where t.loaded {
            entries[t.url.path] = CachedTrack(title: t.title, artist: t.artist,
                                              album: t.album, genre: t.genre, albumArtist: t.albumArtist,
                                              duration: t.duration, mtime: t.mtime)
        }
        let c = LibraryCache(folderPath: folder.path, entries: entries,
                             version: LibraryCache.currentVersion)
        cache = c
        libraryCacheWriteQueue.async { CacheStore.save(c) }
    }

    func clearCache() {
        cache = nil
        CacheStore.clear()
        ArtworkDisk.clear()
    }

    // MARK: Cola de reproducción manual (compartida entre todas las ventanas)

    /// Inserta una pista en la posición inmediatamente siguiente.
    func playNext(_ track: Track) {
        upcomingQueue.insert(track, at: 0)
    }

    /// Agrega una pista al final de la cola manual.
    func addToQueue(_ track: Track) {
        upcomingQueue.append(track)
    }

    func removeFromQueue(at index: Int) {
        guard upcomingQueue.indices.contains(index) else { return }
        upcomingQueue.remove(at: index)
    }

    func moveQueueItem(from source: Int, to destination: Int) {
        guard upcomingQueue.indices.contains(source),
              upcomingQueue.indices.contains(destination), source != destination else { return }
        let item = upcomingQueue.remove(at: source)
        upcomingQueue.insert(item, at: destination)
    }

    func clearQueue() { upcomingQueue.removeAll() }

    func sortManualQueue(ascending: Bool) {
        let order: ComparisonResult = ascending ? .orderedAscending : .orderedDescending
        upcomingQueue.sort { $0.title.localizedStandardCompare($1.title) == order }
    }

    /// Reproduce el elemento de la cola manual seleccionado y conserva los posteriores.
    func playQueued(at index: Int) {
        guard upcomingQueue.indices.contains(index) else { return }
        let t = upcomingQueue.remove(at: index)
        play(t)
    }

    /// Salta a una canción de la cola automática sin insertar una copia manual.
    /// En aleatorio, descarta las canciones anteriores al elemento elegido,
    /// conservando el orden de las que quedan a continuación.
    func playAutomaticQueued(at index: Int) {
        let sequence = automaticUpcomingQueue
        guard sequence.indices.contains(index) else { return }
        let selected = sequence[index]
        if shuffle && repeatMode != .one {
            shufflePlan.removeFirst(min(index + 1, shufflePlan.count))
        }
        play(selected)
        revealCurrent(revealLibrary: false)
    }

    /// Plan estable generado una vez, no en cada render de SwiftUI.
    private func rebuildShufflePlan() {
        shufflePlanIDs = Set(sequence.map { $0.id })
        guard shuffle else {
            shufflePlan = []
            return
        }
        shufflePlan = sequence.filter {
            $0.id != nowPlaying?.id && !shufflePlayed.contains($0.id)
        }.shuffled()
    }

    /// Secuencia automática visible. El historial manual tiene prioridad, pero nunca
    /// modifica la secuencia futura hasta que realmente empieza a sonar una canción.
    var automaticUpcomingQueue: [Track] {
        let list = sequence
        guard !list.isEmpty else { return [] }
        if repeatMode == .one, let current = nowPlaying { return [current] }
        if shuffle {
            // Cuando no quedan pistas, no se inventa un sorteo distinto al reproducir.
            return shufflePlan
        }
        let index = sequenceIndex(in: list) ?? -1
        let tail = Array(list.dropFirst(index + 1))
        if repeatMode == .all && index >= 0 {
            return tail + Array(list.prefix(index + 1))
        }
        return tail
    }

    var automaticNextTrack: Track? { automaticUpcomingQueue.first }

    // MARK: Reproducción

    // Cambia de motor conservando canción, posición y estado de pausa.
    private func switchAudioBackend() {
        guard let track = nowPlaying else { return }
        let position = currentPosition
        let wasPlaying = isPlaying
        if audioEnhancementEnabled {
            do {
                let candidate = AudioEnhancementEngine()
                try candidate.load(url: track.url, profile: audioProfile, volume: volume, position: position)
                if wasPlaying {
                    guard candidate.resume() else { throw audioResumeError }
                }
                player?.stop()
                player = nil
                enhanced?.stop()
                enhanced = candidate
                audioEngineWarning = nil
            } catch {
                // El original sigue intacto si falla un formato o dispositivo.
                audioEngineWarning = "Motor experimental no disponible para esta pista: \(error.localizedDescription). Se usa audio original."
                audioEnhancementEnabled = false
            }
        } else {
            do {
                let original = try AVAudioPlayer(contentsOf: track.url)
                original.delegate = self
                original.volume = Float(volume)
                original.isMeteringEnabled = true
                original.prepareToPlay()
                original.currentTime = position
                if wasPlaying { original.play() }
                enhanced?.stop()
                enhanced = nil
                player = original
            } catch {
                audioEngineWarning = "No se pudo restaurar la salida original: \(error.localizedDescription)"
            }
        }
        clock.progress = position
        clock.audioLevel = 0
        isPlaying = wasPlaying
        startTimer()
    }

    func play(_ track: Track, recordHistory: Bool = true) {
        if let url = metadataWriteURL, track.url.resolvingSymlinksInPath() == url {
            pendingMetadataPlayback = (track, recordHistory)
            return
        }
        pendingMetadataPlayback = nil
        do {
            // Siempre conservar AVAudioPlayer como ruta fiable para archivos no compatibles.
            var original: AVAudioPlayer? = nil
            var processing: AudioEnhancementEngine? = nil
            if audioEnhancementEnabled {
                do {
                    let candidate = AudioEnhancementEngine()
                    try candidate.load(url: track.url, profile: audioProfile, volume: volume)
                    guard candidate.resume() else { throw audioResumeError }
                    processing = candidate
                    audioEngineWarning = nil
                } catch {
                    audioEngineWarning = "Procesamiento omitido para \(track.title): \(error.localizedDescription)"
                }
            }
            if processing == nil {
                let p = try AVAudioPlayer(contentsOf: track.url)
                p.delegate = self
                p.volume = Float(volume)
                p.isMeteringEnabled = true
                p.prepareToPlay()
                p.play()
                original = p
            }
            player?.stop()
            enhanced?.stop()
            player = original
            enhanced = processing
            if recordHistory, let cur = nowPlaying, cur.id != track.id {
                history.append(cur.id)
                if history.count > 300 { history.removeFirst() }
            }
            shufflePlayed.insert(track.id)
            if shuffle {
                shufflePlan.removeAll { $0.id == track.id }
                if shufflePlan.isEmpty && repeatMode == .all {
                    // Comienza un nuevo ciclo de aleatorio sin repetir de inmediato la pista actual.
                    shufflePlayed = [track.id]
                    rebuildShufflePlan()
                }
            }
            clock.duration = processing?.duration ?? original?.duration ?? 0
            clock.progress = 0
            clock.audioLevel = 0
            failures = 0
            isPlaying = true
            nowPlaying = track
            startTimer()
        } catch {
            failures += 1
            nowPlaying = track
            if failures < max(visible.count, 1) {
                next()
            } else {
                failures = 0
                stopPlayback()
            }
        }
    }

    func togglePlay() {
        guard player != nil || enhanced != nil else {
            if shuffle { next() } else if let first = visible.first { play(first) }
            return
        }
        if isPlaying { pause() } else { resume() }
    }

    func pause() {
        guard isPlaying else { return }
        enhanced?.pause()
        player?.pause()
        clock.progress = currentPosition
        isPlaying = false
        clock.audioLevel = 0
    }

    func resume() {
        guard player != nil || enhanced != nil else { togglePlay(); return }
        if !isPlaying {
            if let enhanced = enhanced, !enhanced.resume() {
                audioEngineWarning = audioResumeError.localizedDescription
                return
            }
            player?.play()
            isPlaying = true
            startTimer()
        }
    }

    private var audioResumeError: NSError {
        NSError(domain: "MusicaLocal.Audio", code: 2,
                userInfo: [NSLocalizedDescriptionKey: "No se pudo reanudar el motor experimental"])
    }

    /// Avanza a la siguiente canción. `auto` indica que la pista terminó sola:
    /// en ese caso se respeta el modo Repetir (canción / lista / desactivado).
    func next(auto: Bool = false) {
        let list = sequence

        // Una cola explícita tiene prioridad sobre la biblioteca y los modos de repetición.
        if !upcomingQueue.isEmpty {
            let queued = upcomingQueue.removeFirst()
            play(queued)
            if !auto { revealCurrent(revealLibrary: false) }
            return
        }

        guard !list.isEmpty else {
            if auto && activePlaylistID != nil { finishQueue() }
            return
        }

        if auto && repeatMode == .one, let cur = nowPlaying {
            play(cur, recordHistory: false)
            return
        }

        if shuffle {
            if shufflePlan.isEmpty {
                if auto && repeatMode == .off { finishQueue(); return }
                shufflePlayed = nowPlaying.map { [$0.id] } ?? []
                rebuildShufflePlan()
            }
            guard !shufflePlan.isEmpty else {
                if auto { finishQueue() }
                return
            }
            let pick = shufflePlan.removeFirst()
            play(pick)
            if !auto { revealCurrent(revealLibrary: false) }
            return
        }

        let idx = sequenceIndex(in: list) ?? -1
        if auto && repeatMode == .off && idx >= 0 && idx + 1 >= list.count {
            finishQueue()
            return
        }
        play(list[(idx + 1) % list.count])
        if !auto { revealCurrent(revealLibrary: false) }
    }

    func previous() {
        let list = sequence
        guard !list.isEmpty else { return }

        if currentPosition > 3 {
            seek(0)
            return
        }

        if shuffle {
            let candidates = activePlaylistID == nil && playingAlbum == nil ? tracks : list
            while let id = history.popLast() {
                if let t = candidates.first(where: { $0.id == id }) {
                    let forward = nowPlaying
                    play(t, recordHistory: false)
                    if let forward = forward, forward.id != t.id,
                       (activePlaylistID == nil && playingAlbum == nil) || list.contains(forward) {
                        shufflePlan.removeAll { $0.id == forward.id }
                        shufflePlan.insert(forward, at: 0)
                    }
                    revealCurrent(revealLibrary: false)
                    return
                }
            }
            seek(0)
            return
        }

        let idx = sequenceIndex(in: list) ?? 0
        play(list[(idx - 1 + list.count) % list.count])
        revealCurrent(revealLibrary: false)
    }

    func seek(_ time: Double) {
        guard time.isFinite else { return }
        if let enhanced = enhanced {
            enhanced.seek(time)
            if isPlaying && !enhanced.isPlaying {
                isPlaying = false
                clock.audioLevel = 0
                audioEngineWarning = audioResumeError.localizedDescription
            }
            clock.progress = enhanced.currentTime
        } else {
            player?.currentTime = time
            clock.progress = time
        }
        bridge?.scheduleRefresh()
    }

    func toggleMute() {
        if volume > 0.01 { volume = 0 } else { volume = max(lastNonZeroVolume, 0.1) }
    }

    /// Fin de la cola (Repetir desactivado): se detiene y deja la última canción lista para volver a sonar.
    private func finishQueue() {
        enhanced?.pause()
        enhanced?.seek(0)
        player?.stop()
        player?.currentTime = 0
        timer?.invalidate()
        timer = nil
        clock.progress = 0
        clock.audioLevel = 0
        isPlaying = false
    }

    private func stopPlayback() {
        enhanced?.stop()
        enhanced = nil
        player?.stop()
        player = nil
        timer?.invalidate()
        timer = nil
        isPlaying = false
        nowPlaying = nil
        clock.progress = 0
        clock.duration = 0
        clock.audioLevel = 0
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self = self, !self.isSeeking else { return }
            self.clock.progress = self.currentPosition
            if let enhanced = self.enhanced {
                self.clock.audioLevel = self.isPlaying ? enhanced.level : 0
                if self.isPlaying && enhanced.reachedEnd { self.next(auto: true) }
            } else if let p = self.player, p.isPlaying {
                p.updateMeters()
                let power = (0..<max(1, p.numberOfChannels))
                    .map { Double(p.averagePower(forChannel: $0)) }
                    .max() ?? -80
                self.clock.audioLevel = min(1, max(0, (power + 50) / 50))
            } else {
                self.clock.audioLevel = 0
            }
        }
    }

    func audioPlayerDidFinishPlaying(_ finished: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            guard finished === self.player else { return }
            self.next(auto: true)
        }
    }
}

