// Música Local — ArtworkView
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

struct ArtworkView: View {
    let url: URL?
    var size: CGFloat
    var large: Bool = false
    var corner: CGFloat = 5
    var fallbackURLs: [URL] = []

    @State private var image: NSImage?
    @State private var token: ArtworkStore.Token = 0
    @State private var loadID = UUID()

    var body: some View {
        ZStack {
            if let image = image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(Color(nsColor: .quaternaryLabelColor))
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.4))
                    .foregroundColor(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
        .onAppear { load(sources) }
        .onDisappear { cancelLoad() }
        .onChange(of: sources) { new in
            image = nil
            load(new)
        }
        .onReceive(NotificationCenter.default.publisher(for: ArtworkStore.didInvalidateArtwork)) { event in
            let path = event.object as? String
            if path == nil || sources.contains(where: { $0.path == path }) { load(sources) }
        }
    }

    private var sources: [URL] { url.map { [$0] + fallbackURLs } ?? [] }

    private func cancelLoad() {
        ArtworkStore.shared.cancel(token)
        token = 0
        loadID = UUID()
    }

    /// Conserva la imagen actual mientras recarga la misma fuente, para que no parpadee.
    private func load(_ urls: [URL]) {
        cancelLoad()
        guard let first = urls.first else { image = nil; return }
        request(first, remaining: urls.dropFirst(), id: loadID)
    }

    private func request(_ url: URL, remaining: ArraySlice<URL>, id: UUID) {
        guard id == loadID else { return }
        token = ArtworkStore.shared.request(url: url, large: large, medium: size > 60) { result in
            guard id == loadID else { return }
            if let result = result {
                image = result
            } else if let next = remaining.first {
                // La caché puede responder de forma síncrona para varias pistas consecutivas.
                DispatchQueue.main.async {
                    request(next, remaining: remaining.dropFirst(), id: id)
                }
            }
        }
    }
}
