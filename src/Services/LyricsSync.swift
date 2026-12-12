import Combine
import Foundation

@MainActor
final class LyricsSync: ObservableObject {
    // MARK: - Tipos de datos estructurados

    struct Progress {
        let total: Int
        var checked = 0
        var available = 0
        var failed = 0
        var pending: Int { total - checked }

        var percent: Double {
            total > 0 ? Double(checked) / Double(total) * 100 : 0
        }

        /// Información detallada para cada pista procesada
        var details: [String: TrackStatus] = [:]

        struct TrackStatus {
            enum State {
                case pending, success, failed, offlineCopy, skipped
            }
            let state: State
            let message: String?
            let duration: Double?
        }
    }

    struct SyncResult {
        let total: Int
        let success: Int
        let failed: Int
        let offline: Int
        let skipped: Int
        let pending: Int

        var summaryMessage: String {
            if total == 0 { return "No hay pistas para sincronizar." }
            var parts: [String] = []
            if success > 0 { parts.append("\(success) de \(total) letras descargadas") }
            if offline > 0 { parts.append("\(offline) letras offline") }
            if skipped > 0 { parts.append("\(skipped) omitidas (ya tienen letras)") }
            if failed > 0 { parts.append("\(failed) fallidas") }
            let message = parts.joined(separator: ", ")
            if failed > 0 || (pending > 0 && success == 0 && offline == 0) {
                return "Sincronización terminada con fallos: \(message). Vuelve a intentar."
            }
            return "Sincronización terminada: \(message)."
        }
    }

    // MARK: - Propiedades públicas

    @Published private(set) var progress: Progress?
    @Published private(set) var isRunning = false
    @Published private(set) var completion: String?
    @Published private(set) var result: SyncResult?
    @Published private(set) var rateLimited = false
    @Published private(set) var currentTrackID: String?
    @Published private(set) var currentTrackTitle: String?

    private(set) var failedTracks: [String: String] = [:]
    private(set) var skippedTracks: Set<String> = []
    private var task: Task<Void, Never>?
    private let store: LyricsStore

    // MARK: - Inicialización

    init(store: LyricsStore = .shared) {
        self.store = store
    }

    // MARK: - Control público

    /// Iniciar sincronización por lotes con mejor gestión de errores
    func start(_ tracks: [Track]) {
        guard !isRunning, !tracks.isEmpty else { return }

        progress = Progress(total: tracks.count, details: [:])
        completion = nil
        rateLimited = false
        failedTracks.removeAll()
        skippedTracks.removeAll()
        result = nil
        isRunning = true
        task = Task { await synchronize(tracks) }
    }

    /// Cancelar la sincronización actual
    func cancel() {
        task?.cancel()
    }

    // MARK: - Sincronización por lotes mejorada

    private func synchronize(_ tracks: [Track]) async {
        defer {
            task = nil
            isRunning = false
        }

        var current = Progress(total: tracks.count, details: [:])
        var successCount = 0
        var offlineCount = 0
        var failedCount = 0
        var skippedCount = 0

        // Procesar en lotes pequeños para respetar rate limiting
        let batchSize = 4
        let batches = stride(from: 0, to: tracks.count, by: batchSize).map {
            Array(tracks[$0..<min($0 + batchSize, tracks.count)])
        }

        for batch in batches {
            if Task.isCancelled { break }

            // Procesar lote con concurrencia limitada
            let results = await processBatch(batch)

            for (index, result) in results.enumerated() {
                if Task.isCancelled { break }
                guard index < batch.count else { continue }
                let track = batch[index]
                current.checked += 1

                switch result.status {
                case .success:
                    successCount += 1
                    current.details[track.id] = .init(state: .success, message: result.message, duration: track.duration)
                case .offlineCopy:
                    offlineCount += 1
                    current.details[track.id] = .init(state: .offlineCopy, message: result.message, duration: track.duration)
                case .skipped:
                    skippedCount += 1
                    current.details[track.id] = .init(state: .skipped, message: result.message, duration: track.duration)
                    skippedTracks.insert(track.id)
                case .failed:
                    failedCount += 1
                    failedTracks[track.id] = result.message
                    current.details[track.id] = .init(state: .failed, message: result.message, duration: track.duration)
                    if result.isRateLimited { rateLimited = true }
                case .pending:
                    current.details[track.id] = .init(state: .pending, message: result.message, duration: track.duration)
                }

                current.available = successCount + offlineCount
                current.failed = failedCount
                progress = current
            }

            // Actualizar progreso intermedio
            await Task.yield()
        }

        // Calcular resultado final
        if Task.isCancelled {
            completion = "Sincronización cancelada. Puedes continuar cuando quieras."
            result = SyncResult(total: tracks.count, success: successCount, failed: failedCount,
                               offline: offlineCount, skipped: skippedCount, pending: 0)
        } else {
            result = SyncResult(total: tracks.count, success: successCount, failed: failedCount,
                               offline: offlineCount, skipped: skippedCount, pending: current.pending)

            if failedCount > 0 || rateLimited {
                completion = result?.summaryMessage ?? "Sincronización terminada con fallos: \(failedCount) fallidas. Vuelve a intentar."
            } else {
                completion = "Sincronización terminada: \(successCount) letras descargadas, \(offlineCount) offline, \(skippedCount) omitidas."
            }
        }
    }

    // MARK: - Procesamiento concurrente controlado

    private struct LookupResult {
        let status: Status
        let message: String?
        let isRateLimited: Bool

        enum Status {
            case success, offlineCopy, skipped, failed, pending
        }
    }

    /// Procesa un lote de pistas con concurrencia limitada
    private func processBatch(_ tracks: [Track]) async -> [LookupResult] {
        var results: [(Int, LookupResult)] = []

        await withTaskGroup(of: (Int, LookupResult).self) { group in
            for (index, track) in tracks.enumerated() {
                if Task.isCancelled { break }
                group.addTask {
                    let result = await self.lookupWithDetails(track)
                    return (index, result)
                }
            }

            for await indexedResult in group {
                results.append(indexedResult)
            }
        }

        // Ordenar resultados por índice original para mantener el orden de las pistas
        return results.sorted { $0.0 < $1.0 }.map { $0.1 }
    }

    /// Lookup con detalles de estado
    private func lookupWithDetails(_ track: Track) async -> LookupResult {
        currentTrackID = track.id
        currentTrackTitle = "\(track.artist) - \(track.title)"

        do {
            // Intentar primero con caché local/offline
            let loaded = try await store.lyrics(for: track, duration: track.duration)

            switch loaded {
            case .lyrics:
                return LookupResult(status: .success, message: nil, isRateLimited: false)
            case .instrumental:
                return LookupResult(status: .skipped, message: "Pista instrumental", isRateLimited: false)
            case .unavailable, .missingMetadata:
                // .unavailable indica que no hay letras (cache o miss reciente)
                // No se cuenta como éxito ni fallo en la sincronización por lotes
                return LookupResult(status: .skipped, message: "Sin letras disponibles", isRateLimited: false)
            }
        } catch {
            if Task.isCancelled { return LookupResult(status: .pending, message: "Cancelado", isRateLimited: false) }

            let errorDesc = (error as? LyricsStore.LookupError)?.localizedDescription ?? "Error desconocido"

            if (error as? LyricsStore.LookupError) == .rateLimited {
                return LookupResult(status: .failed, message: errorDesc, isRateLimited: true)
            }

            return LookupResult(status: .failed, message: errorDesc, isRateLimited: false)
        }
    }
}
