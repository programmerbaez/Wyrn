import SwiftUI
import AppKit

/// Ventana de información compacta, independiente de la ventana del reproductor.
enum AboutMusicaLocal {
    private static var window: NSWindow?

    static func show() {
        if let window = window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let size = NSSize(width: 440, height: 380)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Acerca de Wyrm"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = size
        window.maxSize = size
        window.contentView = NSHostingView(rootView: AboutMusicaLocalView())
        window.setContentSize(size)
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct AboutMusicaLocalView: View {
    private var icon: NSImage? {
        guard let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png") else { return nil }
        return NSImage(contentsOf: url)
    }

    var body: some View {
        VStack(spacing: 16) {
            Group {
                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: 96, height: 96)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 46, weight: .medium))
                        .frame(width: 96, height: 96)
                }
            }
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Wyrm")
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(AppVersion.label)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }

            VStack(spacing: 8) {
                Text("Desarrollado por Andrés Báez")
                    .font(.headline)
                Text("Reproductor de música local, gratuito y de código abierto.")
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("SwiftUI · AppKit · AVFoundation · macOS 12+")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(spacing: 12) {
                HStack(spacing: 16) {
                    Button("Licencia MIT") { LegalDocuments.open("LICENSE") }
                    Button("Términos") { LegalDocuments.open("TERMINOS_Y_CONDICIONES") }
                    Button("Privacidad") { LegalDocuments.open("PRIVACIDAD") }
                }
                .buttonStyle(.link)
                Text("© 2026 Andrés Báez")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

/// Los archivos .md se mantienen en Resources, pero se leen como texto dentro
/// de una ventana de Wyrm. Nunca se envían a NSWorkspace para abrirlos.
enum LegalDocuments {
    private static var window: NSWindow?
    private static let selection = LegalDocumentSelection()

    static func open(_ file: String) {
        selection.selected = LegalDocumentKind(rawValue: file) ?? .license
        if let window = window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 690, height: 560),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Documentos legales · Wyrm"
        window.minSize = NSSize(width: 490, height: 350)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: LegalDocumentsView(selection: selection))
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private enum LegalDocumentKind: String, CaseIterable, Identifiable {
    case license = "LICENSE"
    case terms = "TERMINOS_Y_CONDICIONES"
    case privacy = "PRIVACIDAD"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .license: return "Licencia MIT"
        case .terms: return "Términos"
        case .privacy: return "Privacidad"
        }
    }

    var documentTitle: String {
        switch self {
        case .license: return "Licencia MIT"
        case .terms: return "Términos y condiciones"
        case .privacy: return "Política de privacidad"
        }
    }
}

private final class LegalDocumentSelection: ObservableObject {
    @Published var selected: LegalDocumentKind = .license
}

// Lector de Markdown por bloques. SwiftUI en Monterey no presenta bien los
// encabezados y espacios de un documento completo dentro de un solo Text.
// Separar los bloques conserva la jerarquía visual y evita los párrafos pegados.
private struct LegalTextBlock: Identifiable {
    enum Kind: Equatable { case heading1, heading2, heading3, paragraph, quotation, separator, bullet }

    let id: Int
    let kind: Kind
    let content: String

    static func parse(_ markdown: String) -> [LegalTextBlock] {
        let lines = markdown.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")
        var result: [LegalTextBlock] = []
        var paragraph: [String] = []

        func append(_ kind: Kind, _ content: String) {
            let value = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty || kind == .separator {
                result.append(LegalTextBlock(id: result.count, kind: kind, content: value))
            }
        }
        func flushParagraph() {
            if !paragraph.isEmpty {
                // Los saltos simples en Markdown unen una misma oración;
                // los dos espacios finales crean un salto visual intencionado.
                var text = ""
                var previousHardBreak = false
                for line in paragraph {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty { text += previousHardBreak ? "\n" : " " }
                    text += trimmed
                    previousHardBreak = line.hasSuffix("  ")
                }
                append(.paragraph, text)
                paragraph.removeAll()
            }
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                flushParagraph()
            } else if trimmed == "---" || trimmed == "***" {
                flushParagraph()
                append(.separator, "")
            } else if trimmed.hasPrefix("### ") {
                flushParagraph()
                append(.heading3, String(trimmed.dropFirst(4)))
            } else if trimmed.hasPrefix("## ") {
                flushParagraph()
                append(.heading2, String(trimmed.dropFirst(3)))
            } else if trimmed.hasPrefix("# ") {
                flushParagraph()
                append(.heading1, String(trimmed.dropFirst(2)))
            } else if trimmed.hasPrefix("> ") {
                flushParagraph()
                append(.quotation, String(trimmed.dropFirst(2)))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushParagraph()
                append(.bullet, String(trimmed.dropFirst(2)))
            } else {
                paragraph.append(line)
            }
        }
        flushParagraph()
        return result
    }
}

private struct LegalDocumentsView: View {
    @ObservedObject var selection: LegalDocumentSelection

    private var source: String? {
        guard let url = Bundle.main.url(forResource: selection.selected.rawValue, withExtension: "md"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        // Los enlaces relativos a Markdown se mantienen como texto legible;
        // el cambio de documento se realiza en las pestañas de arriba.
        return contents.replacingOccurrences(
            of: "\\[([^\\]]+)\\]\\(([^)]+\\.md)\\)",
            with: "$1", options: .regularExpression
        )
    }

    private var blocks: [LegalTextBlock] {
        guard let source = source else { return [] }
        return LegalTextBlock.parse(source)
    }

    @ViewBuilder private func richText(_ content: String) -> some View {
        if let formatted = try? AttributedString(markdown: content) {
            Text(formatted)
                .textSelection(.enabled)
        } else {
            Text(content)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder private func blockView(_ block: LegalTextBlock) -> some View {
        switch block.kind {
        case .heading1:
            richText(block.content)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
        case .heading2:
            richText(block.content)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 12)
        case .heading3:
            richText(block.content)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 8)
        case .paragraph:
            richText(block.content)
                .font(.body)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        case .quotation:
            richText(block.content)
                .font(.body)
                .foregroundColor(.secondary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 2)
                }
        case .bullet:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundColor(.secondary)
                richText(block.content)
                    .font(.body)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 8)
        case .separator:
            Divider().padding(.vertical, 8)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Documentación legal")
                        .font(.headline)
                    Text("Consulta las condiciones y políticas de Wyrm")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text(AppVersion.label)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)

            Picker("Documento", selection: $selection.selected) {
                ForEach(LegalDocumentKind.allCases) { document in
                    Text(document.title).tag(document)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 420)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if source != nil {
                        ForEach(blocks) { block in
                            blockView(block)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    } else {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                            Text("No se encontró el documento en los recursos de la aplicación.")
                        }
                        .foregroundColor(.secondary)
                    }
                }
                .padding(20)
                .frame(maxWidth: 660, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .id(selection.selected)
            .background(Color(nsColor: .textBackgroundColor))
        }
        .frame(minWidth: 490, minHeight: 350)
        .background(AppearanceSurface())
    }
}
