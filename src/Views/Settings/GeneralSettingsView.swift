// Ajustes → General: actualizaciones, créditos y documentos legales.
import SwiftUI
import AppKit

struct GeneralSettingsView: View {
    @ObservedObject var updates: UpdateChecker

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                UpdatePanel(updates: updates)
                Divider()
                credits
                Divider()
                legal
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var credits: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("Créditos").font(.headline)
                Text("Wyrm · \(AppVersion.label)")
                Text("Diseño y desarrollo: Andrés Báez")
                Text("Reproductor de música local, gratuito y de código abierto.")
                    .foregroundColor(.secondary)
                Text("Servicios y tecnologías de terceros, según las funciones que uses: LRCLIB (letras), Wikidata, Wikimedia Commons y TIDAL (fotos de artistas), AcoustID, Chromaprint, MusicBrainz y Cover Art Archive (reconocimiento y portadas).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("© 2026 Andrés Báez")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var legal: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Términos y condiciones").font(.headline)
            Text("Consulta las condiciones de uso, la licencia y el tratamiento de tus datos.")
                .foregroundColor(.secondary)
            HStack(spacing: 10) {
                Button("Términos y condiciones") { LegalDocuments.open("TERMINOS_Y_CONDICIONES") }
                Button("Licencia MIT") { LegalDocuments.open("LICENSE") }
                Button("Privacidad") { LegalDocuments.open("PRIVACIDAD") }
            }
        }
    }
}
