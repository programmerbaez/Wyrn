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

private struct LibraryBrowserView: View {
    private struct Entry: Identifiable {
        let id: LibraryGroup
        let tracks: [Track]
    }

    let kind: LibraryGroup.Kind
    let folder: URL?
    let selection: LibraryGroup?
    let select: (LibraryGroup?) -> Void
    private let entries: [Entry]

    init(kind: LibraryGroup.Kind, tracks: [Track], folder: URL?, selection: LibraryGroup?,
         select: @escaping (LibraryGroup?) -> Void) {
        self.kind = kind
        self.folder = folder
        self.selection = selection
        self.select = select
        let groups = Dictionary(grouping: tracks) { LibraryGroup(kind: kind, track: $0) }
        entries = groups.map { Entry(id: $0.key, tracks: $0.value) }.sorted {
            let order = $0.id.title.localizedStandardCompare($1.id.title)
            if order != .orderedSame { return order == .orderedAscending }
            return $0.id.artistTitle.localizedStandardCompare($1.id.artistTitle) == .orderedAscending
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(kind.title).font(.title2.weight(.semibold))
                Spacer()
                Button("Quitar filtro") { select(nil) }
                    .disabled(selection == nil)
            }
            .padding(18)
            Divider()
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 16)], spacing: 16) {
                    ForEach(entries) { entry in
                        card(entry)
                    }
                }
                .padding(18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func card(_ entry: Entry) -> some View {
        let group = entry.id
        return Button { select(group) } label: {
            VStack(spacing: 7) {
                if kind == .artist {
                    ArtistPhotoView(trackURLs: entry.tracks.map(\.url), folder: folder)
                } else {
                    let urls = entry.tracks.map(\.url)
                    ArtworkView(url: urls.first, size: 126, large: true, corner: 9,
                                fallbackURLs: Array(urls.dropFirst()))
                        .accessibilityHidden(true)
                }
                Text(group.title).font(.headline).lineLimit(2)
                if kind == .album {
                    Text(group.artistTitle).font(.caption).foregroundColor(.secondary).lineLimit(1)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.opacity(selection == group ? 0.12 : 0.045)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(kind == .album ? "\(group.title) · \(group.artistTitle)" : group.title)
    }
}

private struct ArtistPhotoView: View {
    let trackURLs: [URL]
    let folder: URL?
    @State private var photo: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(Color.primary.opacity(0.08))
            if let photo = photo {
                Image(nsImage: photo).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 38))
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: 126, height: 126)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .accessibilityHidden(true)
        .task {
            if photo == nil {
                let lookup = Task.detached(priority: .utility) {
                    Self.loadPhoto(trackURLs: trackURLs, folder: folder)
                }
                let image = await withTaskCancellationHandler {
                    await lookup.value
                } onCancel: {
                    lookup.cancel()
                }
                if !Task.isCancelled { photo = image }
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
                       let photo = ArtworkStore.decode(data, maxPixel: 300) {
                        return photo
                    }
                }
            }
        }
        return nil
    }
}
