import SwiftUI

/// Estado y búsqueda de actualizaciones; se muestra en Ajustes → General.
struct UpdatePanel: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Actualizaciones de Wyrm").font(.headline)
                if let version = updates.installedVersion {
                    Text("Versión actual \(version)").foregroundColor(.secondary)
                } else {
                    Text("Versión actual desconocida").foregroundColor(.secondary)
                }
            }
            Divider()
            updateStatus
            Button("Buscar actualizaciones…") {
                updates.check(manual: false, notifyAvailability: false)
            }
            .disabled(updates.checking || updates.installing)
        }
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
