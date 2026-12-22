import AppKit
import SwiftUI

final class LibraryBrowserWindow {
    private var window: NSWindow?

    func show(_ kind: LibraryGroup.Kind, player: Player) {
        let mainWindow = NSApp.keyWindow
        let browser = window ?? NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        if window == nil {
            browser.isReleasedWhenClosed = false
            browser.contentMinSize = NSSize(width: 360, height: 300)
            browser.center()
            window = browser
        }
        browser.title = kind.title
        browser.contentView = NSHostingView(rootView: LibraryBrowserView(
            kind: kind, tracks: player.libraryBrowseTracks, folder: player.folderURL,
            selection: player.libraryFilter
        ) { [weak browser, weak mainWindow, weak player] group in
            player?.setLibraryFilter(group)
            browser?.close()
            mainWindow?.makeKeyAndOrderFront(nil)
        })
        browser.makeKeyAndOrderFront(nil)
    }

    func close() {
        window?.close()
    }
}

struct LibraryBrowserView: View {
    private struct Entry: Identifiable {
        let id: LibraryGroup
        let tracks: [Track]
    }

    let kind: LibraryGroup.Kind
    let folder: URL?
    let selection: LibraryGroup?
    let select: (LibraryGroup?) -> Void
    private let entries: [Entry]
    @AppStorage("downloadArtistPhotos") private var downloadPhotos = true

    init(kind: LibraryGroup.Kind, tracks: [Track], folder: URL?, selection: LibraryGroup?,
         select: @escaping (LibraryGroup?) -> Void) {
        self.kind = kind
        self.folder = folder
        self.selection = selection
        self.select = select
        var groups: [LibraryGroup: [Track]] = [:]
        for track in tracks {
            for group in LibraryGroup.groups(for: track, kind: kind) {
                groups[group, default: []].append(track)
            }
        }
        entries = groups.map { Entry(id: $0.key, tracks: $0.value) }.sorted {
            $0.id.title.localizedStandardCompare($1.id.title) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(kind.title).font(.title2.weight(.bold)).lineLimit(1)
                Spacer(minLength: 0)
                if kind == .artist {
                    Toggle("Fotos en línea", isOn: $downloadPhotos)
                        .help("Busca una foto en páginas oficiales y Wikimedia si falta una imagen local")
                }
                Button("Quitar filtro") { select(nil) }
                    .disabled(selection == nil)
            }
            .controlSize(.small)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Divider()
            ScrollView {
                if entries.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: kind == .artist ? "music.mic" : "square.grid.2x2")
                            .font(.system(size: 34))
                            .foregroundColor(.secondary)
                        Text(kind == .artist ? "No hay artistas en tu biblioteca" : "No hay elementos disponibles")
                            .font(.headline)
                        Text("Añade música a tu biblioteca para que aparezca aquí.")
                            .font(.callout)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 16, alignment: .top)], spacing: 16) {
                        ForEach(entries) { entry in
                            card(entry)
                        }
                    }
                    .padding(20)
                }
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private func card(_ entry: Entry) -> some View {
        let group = entry.id
        let urls = entry.tracks.map(\.url)
        if kind == .artist {
            // Una foto de carpeta de una colaboración no identifica a cada participante.
            let soloURLs = entry.tracks.filter { LibraryGroup.groups(for: $0, kind: .artist).count == 1 }.map(\.url)
            ArtistPhotoView(group: group, trackURLs: soloURLs, folder: folder,
                            downloadsEnabled: downloadPhotos, selected: selection == group) {
                select(group)
            }
        } else if kind == .genre {
            LibraryBrowserCard(title: group.title, selected: selection == group, action: { select(group) }) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
                    .padding(.horizontal, 8)
            }
        } else {
            LibraryBrowserCard(title: group.title, selected: selection == group, action: { select(group) }) {
                ArtworkView(url: urls.first, size: 126, large: true, corner: 6,
                            fallbackURLs: Array(urls.dropFirst()))
                    .shadow(color: .black.opacity(0.12), radius: 3, y: 2)
            }
        }
    }
}

private struct LibraryBrowserCard<Picture: View>: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let picture: () -> Picture
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                picture().accessibilityHidden(true)
                Text(title).font(.body.weight(.medium)).lineLimit(2)
                    .padding(.horizontal, 8)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(hovering ? 0.06 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.accentColor.opacity(selected ? 1 : 0), lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(title)
    }
}

private struct ArtistPhotoView: View {
    let group: LibraryGroup
    let trackURLs: [URL]
    let folder: URL?
    let downloadsEnabled: Bool
    let selected: Bool
    let action: () -> Void

    @State private var localPhoto: NSImage?
    @State private var downloaded: ArtistPhotoStore.Photo?
    @State private var checkedLocal = false

    var body: some View {
        VStack(spacing: 3) {
            LibraryBrowserCard(title: group.title, selected: selected, action: action) {
                ZStack {
                    Circle().fill(Color.primary.opacity(0.06))
                    if let photo = localPhoto ?? (downloadsEnabled ? downloaded?.image : nil) {
                        Image(nsImage: photo).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 38))
                            .foregroundColor(.secondary)
                    }
                }
                .frame(width: 126, height: 126)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
            }
            if downloadsEnabled, let downloaded = downloaded {
                Link(downloaded.credit, destination: downloaded.source)
                    .font(.caption2)
                    .lineLimit(1)
                    .help(downloaded.credit)
            }
        }
        .task(id: downloadsEnabled) {
            if !checkedLocal {
                let lookup = Task.detached(priority: .utility) {
                    Self.loadPhoto(trackURLs: trackURLs, folder: folder)
                }
                let image = await withTaskCancellationHandler {
                    await lookup.value
                } onCancel: {
                    lookup.cancel()
                }
                guard !Task.isCancelled else { return }
                localPhoto = image
                checkedLocal = true
            }
            if downloadsEnabled && localPhoto == nil && downloaded == nil && !group.name.isEmpty {
                let photo = await ArtistPhotoStore.shared.photo(for: group.name)
                if !Task.isCancelled { downloaded = photo }
            }
        }
    }

    private static func loadPhoto(trackURLs: [URL], folder: URL?) -> NSImage? {
        let root = folder?.standardizedFileURL.path
        var checked = Set<URL>()
        for url in trackURLs {
            let directory = url.deletingLastPathComponent().standardizedFileURL
            let parent = directory.deletingLastPathComponent()
            for candidate in [directory, parent] {
                if Task.isCancelled { return nil }
                if let root = root, !candidate.path.hasPrefix(root == "/" ? root : root + "/") { continue }
                guard checked.insert(candidate).inserted else { continue }
                for name in ArtworkStore.artistPhotoNames {
                    let file = candidate.appendingPathComponent(name)
                    if let data = try? Data(contentsOf: file, options: .mappedIfSafe),
                       let photo = ArtworkStore.decode(data, maxPixel: 384) {
                        return photo
                    }
                }
            }
        }
        return nil
    }
}
