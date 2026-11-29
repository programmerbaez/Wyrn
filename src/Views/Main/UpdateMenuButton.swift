import SwiftUI

struct UpdateMenuButton: View {
    @EnvironmentObject private var updates: UpdateChecker
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: 27, height: 25)
                .background(RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(isPresented ? 0.14 : 0.07)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Actualizaciones de Wyrm")
        .accessibilityLabel("Actualizaciones de Wyrm")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            updateMenu
        }
    }

    private var updateMenu: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Actualizaciones").font(.headline)
            if let version = updates.installedVersion {
                Text("Versión actual \(version)").foregroundColor(.secondary)
            } else {
                Text("Versión actual desconocida").foregroundColor(.secondary)
            }
            Divider()
            updateStatus
            Button("Buscar actualizaciones…") {
                updates.check(manual: false, notifyAvailability: false)
            }
            .disabled(updates.checking || updates.installing)
        }
        .padding(14)
        .frame(width: 290, alignment: .leading)
    }

    @ViewBuilder
    private var updateStatus: some View {
        if updates.installing {
            progress("Descargando y verificando…")
        } else if updates.checking {
            progress("Buscando actualizaciones…")
        } else {
            switch updates.status {
            case .idle:
                EmptyView()
            case .upToDate:
                Label("Wyrm está al día", systemImage: "checkmark.circle")
            case let .available(archive):
                Label("Versión \(archive.version.archiveVersion) disponible", systemImage: "arrow.down.circle")
                Button("Descargar y verificar") { updates.prepare(archive) }
                    .buttonStyle(.borderedProminent)
                Text("La instalación se completa manualmente.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            case let .missingArchive(version, message):
                Text("Versión \(version.archiveVersion). \(message)")
            case let .failed(message):
                Text(message)
            case let .prepared(directory):
                Button("Mostrar actualización verificada en Finder") { updates.showPreparedUpdate(directory) }
            }
        }
    }

    private func progress(_ title: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(title)
        }
    }
}
