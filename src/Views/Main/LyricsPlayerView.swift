import AppKit
import Combine
import SwiftUI

struct LyricsPlayerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let track: Track
    let clock: PlaybackClock
    @ObservedObject var accent: AccentModel
    let isPlaying: Bool
    let position: () -> Double
    let seek: (Double) -> Void
    var compact = false
    @AppStorage("lyricsAnimate") private var animate = true
    @AppStorage("lyricsScrollMetadata") private var scrollMetadata = false

    @State private var result: LyricsStore.Result?
    @State private var error: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if compact {
                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        ArtworkView(url: track.url, size: 32, corner: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(track.title).font(.headline).lineLimit(1)
                            if !track.artist.isEmpty {
                                Text(track.artist).font(.callout).foregroundColor(.secondary).lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    Divider()
                    lyricsPane()
                }
            } else {
                fullLayout
            }
        }
        .background(LinearGradient(colors: [accent.shown.color.opacity(0.08), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .task(id: [track.id, track.title, track.artist, track.album, String(track.mtime), String(attempt)]) {
            await loadLyrics()
        }
    }

    private var fullLayout: some View {
        GeometryReader { geometry in
            let coverSize = max(1, min(360, geometry.size.width * 0.26, geometry.size.height * 0.55))
            let columnWidth = min(420, geometry.size.width * 0.37)
            let fontSize = min(38, max(23, geometry.size.height / 22))
            HStack(spacing: 0) {
                VStack(spacing: 16) {
                    ArtworkView(url: track.url, size: coverSize, large: true, corner: 10)
                        .shadow(color: .black.opacity(0.16), radius: 10, y: 5)
                    VStack(spacing: 4) {
                        LyricsMetadataLabel(value: track.title, width: coverSize, scrolls: scrollMetadata)
                            .font(.title2.weight(.bold))
                            .id(track.title)
                        if !track.artist.isEmpty {
                            LyricsMetadataLabel(value: track.artist, width: coverSize, scrolls: scrollMetadata)
                                .foregroundColor(.secondary)
                                .id(track.artist)
                        }
                    }
                }
                .frame(width: columnWidth)
                .frame(maxHeight: .infinity)
                Divider()
                lyricsPane(fontSize: fontSize)
            }
        }
    }

    @ViewBuilder
    private func lyricsPane(fontSize: CGFloat = 23) -> some View {
        if let result = result {
            switch result {
            case let .lyrics(lyrics) where lyrics.hasTiming:
                SyncedLyricsView(lyrics: lyrics, trackID: track.id, clock: clock, accent: accent.shown.color,
                                 isPlaying: isPlaying, position: position, seek: seek, fontSize: fontSize)
            case let .lyrics(lyrics):
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Letra sin marcas de tiempo").font(.callout).foregroundColor(.secondary)
                        Text(lyrics.plainText).font(.title3.weight(.medium)).lineSpacing(8).textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
            case .instrumental:
                VStack(spacing: 12) {
                    Image(systemName: "music.note").font(.system(size: 36, weight: .medium))
                        .foregroundColor(.secondary)
                        .accessibilityHidden(true)
                    Text("Pista instrumental").font(.headline)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .unavailable:
                message("No se encontró la letra de esta canción.", showSearchButton: true, searchAction: { attempt += 1 })
            case .missingMetadata:
                message("Se necesita el título y el artista para buscar la letra en línea.")
            }
        } else if let error = error {
            message(error, retry: true)
        } else {
            ProgressView("Buscando la letra…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func message(_ text: String, retry: Bool = false, showSearchButton: Bool = false, searchAction: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "text.quote")
                .font(.system(size: 32, weight: .medium))
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            Text(text).foregroundColor(.secondary).multilineTextAlignment(.center)
            if retry || showSearchButton {
                HStack(spacing: 8) {
                    if retry {
                        Button("Volver a buscar") { attempt += 1 }
                    }
                    if showSearchButton {
                        Button(action: searchAction) {
                            Label("Buscar letras", systemImage: "magnifyingglass")
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @MainActor
    private func loadLyrics() async {
        result = nil
        error = nil
        do {
            let duration = clock.duration > 0 ? clock.duration : track.duration
            let loaded = try await LyricsStore.shared.lyrics(for: track, duration: duration, refresh: attempt > 0)
            try Task.checkCancellation()
            withAnimation(reduceMotion || !animate ? nil : .easeInOut(duration: 0.25)) {
                result = loaded
            }
        } catch {
            guard !Task.isCancelled else { return }
            self.error = (error as? LyricsStore.LookupError)?.localizedDescription
                ?? "No se pudo consultar la letra. Comprueba la conexión."
        }
    }
}

private struct LyricsMetadataLabel: View {
    let value: String
    let width: CGFloat
    let scrolls: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var textWidth: CGFloat = 0
    @State private var scrollStart = Date()

    var body: some View {
        let label = Text(value.split(whereSeparator: \.isNewline).joined(separator: " ")).lineLimit(1)
        let overflow = textWidth - width
        let canScroll = scrolls && !reduceMotion
        label
            .truncationMode(.tail)
            .frame(width: width)
            .opacity(canScroll && overflow > 0 ? 0 : 1)
            .overlay(alignment: .leading) {
                if canScroll {
                    label.fixedSize()
                        .hidden()
                        .background(GeometryReader { geometry in
                            Color.clear.preference(key: LyricsMetadataWidth.self, value: geometry.size.width)
                        })
                }
            }
            .overlay(alignment: .leading) {
                if canScroll && overflow > 0 {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
                        let elapsed = context.date.timeIntervalSince(scrollStart)
                        label.fixedSize()
                            .offset(x: -scrollOffset(overflow: overflow, elapsed: elapsed))
                    }
                    .fixedSize()
                    .onAppear { scrollStart = Date() }
                    .onChange(of: overflow) { _ in scrollStart = Date() }
                }
            }
            .clipped()
            .onPreferenceChange(LyricsMetadataWidth.self) { textWidth = $0 }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(value)
            .help(value)
    }

    private func scrollOffset(overflow: CGFloat, elapsed: TimeInterval) -> CGFloat {
        let travel = Double(overflow) / 32
        let pause: TimeInterval = 1.5
        let leg = travel + pause
        let phase = max(0, elapsed).truncatingRemainder(dividingBy: 2 * leg)
        let progress = min(1, max(0, (phase.truncatingRemainder(dividingBy: leg) - pause) / travel))
        return overflow * CGFloat(phase < leg ? progress : 1 - progress)
    }
}

private struct LyricsMetadataWidth: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct SyncedLyricsView: View {
    let lyrics: Lyrics
    let trackID: String
    let clock: PlaybackClock
    let accent: Color
    let isPlaying: Bool
    let position: () -> Double
    let seek: (Double) -> Void
    let fontSize: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @AppStorage("lyricsFollow") private var follow = true
    @AppStorage("lyricsAnimate") private var animate = true
    @AppStorage("lyricsWords") private var showWords = true
    @AppStorage("lyricsActiveTextAccent") private var useTextAccent = true
    @AppStorage("lyricsSuspendOnScroll") private var suspendOnScroll = true
    @AppStorage("lyricsOffsets") private var offsets = Data()
    @AppStorage("lyricsShowOffsetControls") private var showOffsetControls = true

    @State private var browsedLine: Int?
    @State private var visible = false
    @State private var steps = 0
    @State private var currentLine: Int?
    @State private var currentWord: Int?
    @State private var wordStep = 0
    @State private var offsetAmount: Double = 0 // En segundos
    private let stepSize: Int = 1 // 0.25 s por paso = 4 pasos por segundo

    private var centerLine: Int { browsedLine ?? currentLine ?? -1 }
    private var canAnimate: Bool { animate && !reduceMotion }

    // Mostrar solo la línea actual y las dos siguientes.
    // El historial ya cantado no ocupa espacio en la vista de reproducción.
    private var visibleLines: Range<Int> {
        let first = max(0, centerLine)
        return first..<min(lyrics.lines.count, first + 3)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showOffsetControls {
                controls
                Divider()
            }
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(visibleLines, id: \.self) { index in
                            lyricRow(at: index).equatable()
                                .transition(.opacity)
                        }
                    }
                    .animation(canAnimate ? .easeOut(duration: 0.18) : nil, value: centerLine)
                    .frame(maxWidth: 800)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
                }
            }
            Divider()
            navigation
        }
        .background(LyricsVisibilityObserver(onVisibility: { visible = $0 }))
        .onAppear {
            steps = LyricsOffsets.steps(in: offsets, trackID: trackID)
            offsetAmount = Double(steps) / 4
            updateHighlight()
            if !follow { browsedLine = centerLine }
        }
        .onChange(of: offsets) { data in
            let saved = LyricsOffsets.steps(in: data, trackID: trackID)
            guard saved != steps else { return }
            steps = saved
            offsetAmount = Double(steps) / 4
            updateHighlight()
        }
        .onChange(of: offsetAmount) { newAmount in
            // Convertir segundos a pasos (0.25 s por paso)
            changeOffset(Int(newAmount * 4))
        }
        .onChange(of: currentLine) { _ in
            if follow && !suspendOnScroll { browsedLine = nil }
        }
        .onChange(of: follow) { enabled in
            browsedLine = enabled ? nil : centerLine
        }
        .onChange(of: visible) { shown in
            if shown { updateHighlight() }
        }
        .onChange(of: showWords) { _ in updateHighlight() }
        .onChange(of: canAnimate) { _ in updateHighlight() }
        .onChange(of: isPlaying) { _ in updateHighlight() }
        .onReceive(clock.$progress.removeDuplicates()) { _ in
            if visible { updateHighlight() }
        }
        .task(id: visible && isPlaying) {
            guard visible && isPlaying else { return }
            while !Task.isCancelled {
                let delay = updateHighlight()
                try? await Task.sleep(nanoseconds: delay)
            }
        }
    }

    private var navigation: some View {
        HStack(spacing: 12) {
            Button { browsedLine = max(0, centerLine - 1) } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(centerLine <= 0)
            .accessibilityLabel("Línea anterior")
            .help("Línea anterior")

            Button { browsedLine = centerLine + 1 } label: {
                Image(systemName: "chevron.down")
            }
            .disabled(centerLine >= lyrics.lines.count - 1)
            .accessibilityLabel("Línea siguiente")
            .help("Línea siguiente")

            Spacer()
            if browsedLine != nil || !follow {
                Button("Volver a la línea actual") {
                    browsedLine = nil
                    follow = true
                    updateHighlight()
                }
            }
        }
        .controlSize(.small)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                Text("-4:00")
                    .font(.caption.monospacedDigit())
                    .accessibilityLabel("Desfase mínimo")
                    .opacity(steps <= -240 ? 0.3 : 1)
                Slider(value: $offsetAmount, in: -240...240, step: 0.25)
                    .accessibilityLabel("Desfase de letras")
                    .help("Arrastra para ajustar el desfase de las letras sincronizadas")
                Text("+4:00")
                    .font(.caption.monospacedDigit())
                    .accessibilityLabel("Desfase máximo")
                    .opacity(steps >= 240 ? 0.3 : 1)
                Text("\(String(format: "%.2f", offsetAmount)) s")
                    .font(.callout.weight(.semibold).monospacedDigit())
                    .accessibilityLabel("Desfase actual en segundos")
                    .foregroundColor(.primary)
                    .frame(minWidth: 56, alignment: .trailing)
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 16)

            HStack(spacing: 8) {
                // Botones grandes (+/- 1 segundo)
                Button { changeOffset(steps - 4) } label: { Image(systemName: "minus.circle.fill") }
                    .disabled(steps <= -240)
                    .help("Adelantar la letra 1s")
                    .accessibilityLabel("Adelantar la letra 1 segundo")

                Button { changeOffset(steps - 1) } label: { Image(systemName: "minus") }
                    .disabled(steps <= -240)
                    .help("Adelantar la letra 0,25 s")
                    .accessibilityLabel("Adelantar la letra 0.25 segundos")

                // Restablecer
                Button { changeOffset(0) } label: { Image(systemName: "arrow.counterclockwise") }
                    .disabled(steps == 0)
                    .help("Restablecer el desfase")
                    .accessibilityLabel("Restablecer el desfase")

                // Botones de retroceso (+1 segundo y +0.25 segundo)
                Button { changeOffset(steps + 1) } label: { Image(systemName: "plus") }
                    .disabled(steps >= 240)
                    .help("Atrasar la letra 0,25 s")
                    .accessibilityLabel("Atrasar la letra 0.25 segundos")

                Button { changeOffset(steps + 4) } label: { Image(systemName: "plus.circle.fill") }
                    .disabled(steps >= 240)
                    .help("Atrasar la letra 1s")
                    .accessibilityLabel("Atrasar la letra 1 segundo")

                // Pie de página informativo
                VStack(spacing: 2) {
                    Text("− antes · + después").font(.caption).foregroundColor(.secondary)
                    Text("Pasos de 0,25 s").font(.caption).foregroundColor(.secondary)
                }
            }
            .controlSize(.small)
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
    }

    private func changeOffset(_ value: Int) {
        guard steps != value else { return }
        steps = value
        offsetAmount = Double(value) / 4
        offsets = LyricsOffsets.updating(offsets, trackID: trackID, steps: value)
        updateHighlight()
    }

    private func lyricRow(at index: Int) -> LyricRow {
        let line = lyrics.lines[index]
        let active = currentLine == index
        let target = min(max(0, line.time + Double(steps) / 4), max(0, clock.duration))
        return LyricRow(line: line, active: active,
                        neighbor: contrast != .increased && centerLine >= 0 && index != centerLine,
                        showWords: active && showWords, currentWord: active ? currentWord : nil,
                        wordStep: active ? wordStep : 0, target: target, accent: accent, useTextAccent: useTextAccent, seek: seek, fontSize: fontSize)
    }

    @discardableResult
    private func updateHighlight() -> UInt64 {
        let time = position() - Double(steps) / 4
        let index = lyrics.lineIndex(at: time)
        let line = index.map { lyrics.lines[$0] }
        let word = showWords ? line?.wordIndex(at: time) : nil
        var step = 0
        var delay = 0.25
        if let line = line, let word = word {
            let segment = line.words[word]
            if let end = segment.end, end > segment.start, canAnimate {
                step = min(4, Int(max(0, min(1, (time - segment.start) / (end - segment.start))) * 4))
                if step < 4 {
                    let nextStep = segment.start + (end - segment.start) * Double(step + 1) / 4
                    delay = min(delay, max(0.04, nextStep - time))
                }
            } else {
                step = 4
            }
        }
        if currentLine != index { currentLine = index }
        if currentWord != word { currentWord = word }
        if wordStep != step { wordStep = step }

        let nextLine = (index ?? -1) + 1
        if lyrics.lines.indices.contains(nextLine) {
            delay = min(delay, lyrics.lines[nextLine].time - time)
        }
        if showWords, let line = line, !line.words.isEmpty {
            let nextWord = (word ?? -1) + 1
            if line.words.indices.contains(nextWord) {
                delay = min(delay, line.words[nextWord].start - time)
            }
        }
        return UInt64(max(0.015, delay) * 1_000_000_000)
    }

}

private struct LyricRow: View, Equatable {
    let line: Lyrics.Line
    let active: Bool
    let neighbor: Bool
    let showWords: Bool
    let currentWord: Int?
    let wordStep: Int
    let target: Double
    let accent: Color
    let useTextAccent: Bool
    let seek: (Double) -> Void
    let fontSize: CGFloat

    private var activeTextColor: Color { useTextAccent ? accent : .primary }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.active == rhs.active && lhs.neighbor == rhs.neighbor && lhs.showWords == rhs.showWords
            && lhs.currentWord == rhs.currentWord && lhs.wordStep == rhs.wordStep && lhs.target == rhs.target
            && lhs.fontSize == rhs.fontSize && lhs.accent == rhs.accent && lhs.useTextAccent == rhs.useTextAccent && lhs.line == rhs.line
    }

    var body: some View {
        let softened = neighbor && !active
        Button { seek(target) } label: {
            Group {
                if line.isInstrumental {
                    Image(systemName: "music.note")
                } else if active && showWords && !line.words.isEmpty {
                    wordText(line)
                } else {
                    Text(line.text)
                }
            }
            .font(.system(size: fontSize, weight: .bold))
            .foregroundColor(active ? activeTextColor : .secondary)
            .blur(radius: softened ? min(0.8, fontSize * 0.035) : 0)
            .opacity(softened ? 0.85 : 1)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(active && !useTextAccent ? 0.06 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(line.isInstrumental ? "Tramo instrumental" : line.text)
        .accessibilityAddTraits(active ? .isSelected : [])
        .help("Saltar a \(fmt(target))")
    }

    private func wordText(_ line: Lyrics.Line) -> Text {
        guard let index = currentWord else { return Text(line.text).foregroundColor(.secondary) }
        let sung = line.words.prefix(index).map(\.text).joined()
        let upcoming = line.words.dropFirst(index + 1).map(\.text).joined()
        return Text(line.prefix).foregroundColor(.secondary)
            + Text(sung).foregroundColor(activeTextColor)
            + Text(line.words[index].text).foregroundColor(activeTextColor.opacity(0.73 + Double(wordStep) * 0.0675))
            + Text(upcoming).foregroundColor(.secondary)
    }

}

private struct LyricsVisibilityObserver: NSViewRepresentable {
    let onVisibility: (Bool) -> Void

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.onVisibility = onVisibility
    }

    final class ObserverView: NSView {
        var onVisibility: ((Bool) -> Void)?
        private var visibilityObserver: NSObjectProtocol?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer = visibilityObserver { NotificationCenter.default.removeObserver(observer) }
            visibilityObserver = nil
            if let window = window {
                visibilityObserver = NotificationCenter.default.addObserver(
                    forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
                ) { [weak self] _ in self?.publishVisibility() }
            }
            publishVisibility()
        }

        deinit {
            if let observer = visibilityObserver { NotificationCenter.default.removeObserver(observer) }
        }

        private func publishVisibility() {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.onVisibility?(self.window?.occlusionState.contains(.visible) == true)
            }
        }
    }
}
