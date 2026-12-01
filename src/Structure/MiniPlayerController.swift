// Música Local — MiniPlayerController
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import SwiftUI
import AVFoundation
import AppKit
import ImageIO
import MediaPlayer
import QuartzCore

// MARK: - Mini reproductor flotante (macOS 12+)

/// Dos presentaciones para un único NSPanel. El audio, el reloj y la carátula
/// proceden de las mismas instancias usadas por la ventana principal.
final class MiniPlayerController: NSObject, ObservableObject, NSWindowDelegate {
    @Published var expanded: Bool = UserDefaults.standard.bool(forKey: "miniExpanded") {
        didSet {
            UserDefaults.standard.set(expanded, forKey: "miniExpanded")
            updateSize(animated: true)
        }
    }
    @Published var alwaysOnTop: Bool = UserDefaults.standard.bool(forKey: "miniAlwaysOnTop") {
        didSet {
            UserDefaults.standard.set(alwaysOnTop, forKey: "miniAlwaysOnTop")
            let level: NSWindow.Level = alwaysOnTop ? .floating : .normal
            panel?.level = level
            lyricsPanel?.level = level
        }
    }

    private var panel: NSPanel?
    @Published private var lyricsPanel: NSPanel?
    var showsLyrics: Bool { lyricsPanel != nil }
    private weak var mainWindow: NSWindow?
    private var windowSwitchID: UUID?
    private var resizeSequence = 0
    private weak var player: Player?
    private weak var accent: AccentModel?

    private var targetSize: NSSize {
        expanded ? NSSize(width: 520, height: 334) : NSSize(width: 410, height: 178)
    }

    func configure(player: Player, accent: AccentModel) {
        self.player = player
        self.accent = accent
    }

    func show() {
        guard windowSwitchID == nil, let player = player, let accent = accent else { return }
        if let existing = panel {
            NSApp.activate(ignoringOtherApps: true)
            if existing.isMiniaturized { existing.deminiaturize(nil) }
            existing.makeKeyAndOrderFront(nil)
            return
        }

        // Mantener la referencia a la ventana base sin destruir su SwiftUI state.
        if let window = NSApp.keyWindow, !(window is NSPanel), window.title == "Wyrm" {
            mainWindow = window
        } else if let window = NSApp.windows.first(where: {
            !($0 is NSPanel) && $0.title == "Wyrm"
        }) {
            mainWindow = window
        }

        let size = targetSize
        let win = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered, defer: false)
        win.title = "Mini reproductor"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        // Controles dibujados dentro de SwiftUI, sin semáforos nativos duplicados.
        for kind in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            win.standardWindowButton(kind)?.isHidden = true
        }
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.hidesOnDeactivate = false
        win.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        win.isOpaque = false
        win.backgroundColor = .clear
        win.level = alwaysOnTop ? .floating : .normal
        win.delegate = self
        win.minSize = size
        win.maxSize = size

        let view = MiniPlayerView(player: player, clock: player.clock,
                                  accent: accent, controller: self)
            .appAccent(accent)
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(origin: .zero, size: size)
        win.contentView = hosting
        // La superficie del NSPanel también recorta sus cuatro esquinas.
        // Esto evita las esquinas inferiores cuadradas del marco de AppKit.
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 22
        hosting.layer?.masksToBounds = true
        win.hasShadow = true

        // Colocarlo cerca de la esquina superior derecha de la pantalla visible.
        if let screen = mainWindow?.screen ?? NSScreen.main {
            let rect = screen.visibleFrame
            win.setFrameOrigin(NSPoint(x: rect.maxX - size.width - 24,
                                       y: rect.maxY - size.height - 24))
        } else {
            win.center()
        }
        panel = win
        switchWindow(from: mainWindow, to: win) {
            // La ventana principal conserva su Space al abrir el mini en pantalla completa.
            if let main = self.mainWindow, !main.styleMask.contains(.fullScreen) {
                main.orderOut(nil)
            }
        }
    }

    func toggle() {
        if panel != nil { returnToMain() } else { show() }
    }

    func toggleLyrics() {
        if let lyrics = lyricsPanel {
            lyrics.close()
        } else {
            showLyrics()
        }
    }

    func showLyrics() {
        guard let mini = panel, !mini.isMiniaturized,
              let player = player, player.nowPlaying != nil, let accent = accent,
              lyricsPanel == nil else { return }
        let lyrics = NSPanel(contentRect: .zero, styleMask: [.titled, .closable],
                             backing: .buffered, defer: false)
        lyrics.title = "Letras"
        lyrics.isReleasedWhenClosed = false
        lyrics.isMovable = false
        lyrics.hidesOnDeactivate = false
        lyrics.level = mini.level
        lyrics.collectionBehavior = mini.collectionBehavior
        lyrics.delegate = self
        lyrics.contentView = NSHostingView(rootView: MiniLyricsView(player: player, accent: accent)
            .appAccent(accent))
        lyricsPanel = lyrics
        positionLyrics(keepingOnScreen: true)
        mini.addChildWindow(lyrics, ordered: .above)
    }

    private func positionLyrics(keepingOnScreen: Bool = false) {
        guard let mini = panel, let lyrics = lyricsPanel else { return }
        let visible = (mini.screen ?? NSScreen.main)?.visibleFrame
        var miniFrame = mini.frame
        let size: NSSize
        if expanded {
            size = NSSize(width: min(370, max(1, (visible?.width ?? .infinity) - miniFrame.width)),
                          height: miniFrame.height)
        } else {
            size = NSSize(width: miniFrame.width,
                          height: min(320, max(1, (visible?.height ?? .infinity) - miniFrame.height)))
        }

        if keepingOnScreen, let visible = visible {
            let width = miniFrame.width + (expanded ? size.width : 0)
            let minY = visible.minY + (expanded ? 0 : size.height)
            let x = max(visible.minX, min(miniFrame.minX, visible.maxX - width))
            let y = max(minY, min(miniFrame.minY, visible.maxY - miniFrame.height))
            let origin = NSPoint(x: x, y: y)
            if miniFrame.origin != origin {
                mini.setFrameOrigin(origin)
                miniFrame = mini.frame
            }
        }

        let origin = expanded
            ? NSPoint(x: miniFrame.maxX, y: miniFrame.maxY - size.height)
            : NSPoint(x: miniFrame.minX, y: miniFrame.minY - size.height)
        lyrics.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    func windowDidResize(_ notification: Notification) {
        guard notification.object as? NSWindow === panel else { return }
        positionLyrics()
    }

    func windowWillMiniaturize(_ notification: Notification) {
        guard let mini = notification.object as? NSWindow, mini === panel,
              let lyrics = lyricsPanel else { return }
        mini.removeChildWindow(lyrics)
        lyrics.orderOut(nil)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        guard let mini = notification.object as? NSWindow, mini === panel,
              let lyrics = lyricsPanel else { return }
        positionLyrics(keepingOnScreen: true)
        mini.addChildWindow(lyrics, ordered: .above)
    }

    func minimizePanel() {
        panel?.miniaturize(nil)
    }

    func returnToMain() {
        guard windowSwitchID == nil else { return }
        guard let win = panel else {
            focus(mainWindow ?? findMainWindow())
            return
        }
        lyricsPanel?.close()
        switchWindow(from: win, to: mainWindow ?? findMainWindow()) {
            win.delegate = nil
            win.close()
            self.panel = nil
        }
    }

    private func findMainWindow() -> NSWindow? {
        NSApp.windows.first(where: {
            !($0 is NSPanel) && $0.title == "Wyrm"
        })
    }

    private func focus(_ window: NSWindow?) {
        guard let window = window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func switchWindow(from outgoing: NSWindow?, to incoming: NSWindow?,
                              finish: @escaping () -> Void) {
        guard let outgoing = outgoing, let incoming = incoming,
              outgoing.isVisible, !outgoing.isMiniaturized, !incoming.isMiniaturized,
              !outgoing.styleMask.contains(.fullScreen), !incoming.styleMask.contains(.fullScreen),
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            finish()
            focus(incoming)
            return
        }

        let id = UUID()
        windowSwitchID = id
        // La ventana entrante recibe las teclas desde el comienzo de la transición.
        incoming.alphaValue = 0
        focus(incoming)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            incoming.animator().alphaValue = 1
            outgoing.animator().alphaValue = 0
        } completionHandler: {
            guard self.windowSwitchID == id else { return }
            finish()
            self.windowSwitchID = nil
            outgoing.alphaValue = 1
            incoming.alphaValue = 1
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow else { return }
        if closing === lyricsPanel {
            closing.parent?.removeChildWindow(closing)
            lyricsPanel = nil
            return
        }
        guard closing === panel else { return }
        lyricsPanel?.close()
        windowSwitchID = nil
        panel = nil
        let window = mainWindow ?? findMainWindow()
        window?.alphaValue = 1
        focus(window)
    }

    private func updateSize(animated: Bool) {
        guard let win = panel else { return }
        let size = targetSize
        var frame = win.frame
        // Fijar el borde superior para que la tarjeta crezca hacia abajo.
        frame.origin.y += frame.height - size.height
        frame.size = size
        win.minSize = NSSize(width: 1, height: 1)
        win.maxSize = NSSize(width: 10000, height: 10000)
        resizeSequence += 1
        let sequence = resizeSequence
        guard animated, win.isVisible, !win.isMiniaturized,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            win.setFrame(frame, display: true)
            win.minSize = size
            win.maxSize = size
            self.positionLyrics(keepingOnScreen: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            win.animator().setFrame(frame, display: true)
        } completionHandler: {
            guard self.panel === win, self.resizeSequence == sequence else { return }
            win.minSize = size
            win.maxSize = size
            self.positionLyrics(keepingOnScreen: true)
        }
    }
}

/// NSVisualEffectView sigue automáticamente la apariencia clara/oscura en Monterey.
