// Música Local — AudioOutputMonitor
// Código extraído sin alterar la lógica de MusicaLocal.swift.
import Foundation
import CoreAudio

/// Salida de audio actual del sistema, detectada con CoreAudio (API pública, macOS 10.7+).
struct AudioOutputInfo: Equatable {
    enum Kind: Equatable {
        case bluetooth
        case auriculares
        case parlantesIntegrados
        case integrado
        case externo
        case desconocido
    }

    var kind: Kind
    var deviceName: String?

    /// Etiqueta corta para la barra del reproductor.
    var label: String {
        switch kind {
        case .bluetooth:
            return (deviceName?.isEmpty == false) ? deviceName! : "Bluetooth"
        case .auriculares:
            return "Auriculares"
        case .parlantesIntegrados:
            return "Parlantes del equipo"
        case .integrado:
            return deviceName ?? "Salida integrada"
        case .externo:
            return deviceName ?? "Dispositivo externo"
        case .desconocido:
            return "Sin salida de audio"
        }
    }

    /// Etiqueta detallada para Ajustes → Audio.
    var detailLabel: String {
        switch kind {
        case .bluetooth:
            return "Bluetooth — \(deviceName ?? "dispositivo Bluetooth")"
        case .auriculares:
            return "Auriculares"
        case .parlantesIntegrados:
            return "Parlantes del equipo"
        case .integrado:
            return deviceName ?? "Salida integrada"
        case .externo:
            return deviceName ?? "Dispositivo externo"
        case .desconocido:
            return "No detectada"
        }
    }

    var icon: String {
        switch kind {
        case .bluetooth: return "bluetooth"
        case .auriculares: return "headphones"
        case .parlantesIntegrados: return "speaker.wave.2.fill"
        case .integrado: return "speaker.fill"
        case .externo: return "hifispeaker.fill"
        case .desconocido: return "speaker.slash.fill"
        }
    }
}

/// Observa el dispositivo de salida por defecto y publica su tipo y nombre.
/// Singleton con vida de aplicación: registra listeners de CoreAudio una sola vez
/// y relee el estado ante cambios (con debouncing, porque conectar un equipo
/// Bluetooth genera ráfagas de notificaciones).
final class AudioOutputMonitor: ObservableObject {
    static let shared = AudioOutputMonitor()

    @Published private(set) var output = AudioOutputInfo(kind: .desconocido, deviceName: nil)

    private var deviceID: AudioObjectID = 0
    private var refreshWork: DispatchWorkItem?

    private init() {
        refresh()
        installSystemListeners()
    }

    // MARK: - Lectura del estado actual

    private func refresh() {
        let (info, id) = AudioOutputMonitor.readCurrent()
        if info != output { output = info }
        updateDeviceListeners(id)
    }

    private static func readCurrent() -> (AudioOutputInfo, AudioObjectID) {
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard let device = getUInt32(system, kAudioHardwarePropertyDefaultOutputDevice), device != 0 else {
            return (AudioOutputInfo(kind: .desconocido, deviceName: nil), 0)
        }
        let name = getString(device, kAudioObjectPropertyName)
        guard let transport = getUInt32(device, kAudioDevicePropertyTransportType) else {
            return (AudioOutputInfo(kind: .externo, deviceName: name), device)
        }

        if transport == kAudioDeviceTransportTypeBluetooth
            || transport == kAudioDeviceTransportTypeBluetoothLE {
            return (AudioOutputInfo(kind: .bluetooth, deviceName: name), device)
        }

        if transport == kAudioDeviceTransportTypeBuiltIn {
            // Con auriculares en el jack minijack el dispositivo sigue siendo el
            // integrado; la señal pública disponible es el jack conectado y el
            // nombre de la fuente de datos activa («Internal Speakers» /
            // auriculares), igual que usa Audio MIDI Setup.
            let dataSource = selectedDataSourceName(device)?.lowercased()
            let jack = getUInt32(device, kAudioDevicePropertyJackIsConnected,
                                 scope: kAudioObjectPropertyScopeOutput, element: 0)
            let isHeadphones = (dataSource?.contains("headphone") ?? false)
                || (dataSource?.contains("auricular") ?? false)
                || (dataSource?.contains("audífono") ?? false)
                || (dataSource?.contains("audifono") ?? false)
                || jack == 1
            if isHeadphones {
                return (AudioOutputInfo(kind: .auriculares, deviceName: name), device)
            }
            let isInternal = (dataSource?.contains("internal") ?? false)
                || (dataSource?.contains("interno") ?? false)
                || jack == 0
            if isInternal {
                return (AudioOutputInfo(kind: .parlantesIntegrados, deviceName: name), device)
            }
            return (AudioOutputInfo(kind: .integrado, deviceName: name), device)
        }

        return (AudioOutputInfo(kind: .externo, deviceName: name), device)
    }

    // MARK: - Listeners de CoreAudio

    private func installSystemListeners() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(system, &address, DispatchQueue.main) { [weak self] _, _ in
                self?.scheduleRefresh()
            }
        }
    }

    private func updateDeviceListeners(_ id: AudioObjectID) {
        guard id != deviceID else { return }
        let old = deviceID
        deviceID = id
        if old != 0 {
            removeDeviceListeners(old)
        }
        guard id != 0 else { return }
        for selector in [kAudioDevicePropertyDataSource, kAudioDevicePropertyJackIsConnected] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: 0)
            AudioObjectAddPropertyListenerBlock(id, &address, DispatchQueue.main) { [weak self] _, _ in
                self?.scheduleRefresh()
            }
        }
    }

    private func removeDeviceListeners(_ id: AudioObjectID) {
        for selector in [kAudioDevicePropertyDataSource, kAudioDevicePropertyJackIsConnected] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeOutput,
                mElement: 0)
            AudioObjectRemovePropertyListenerBlock(id, &address, DispatchQueue.main) { _, _ in }
        }
    }

    private func scheduleRefresh() {
        refreshWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        refreshWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    // MARK: - Helpers de lectura CoreAudio

    private static func getUInt32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                  scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                  element: AudioObjectPropertyElement = 0) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var value: UInt32 = 0
        let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value)
        return status == noErr ? value : nil
    }

    private static func getString(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                  scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                                  element: AudioObjectPropertyElement = 0) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
        var size = UInt32(MemoryLayout<CFString>.size)
        var value: CFString?
        let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value)
        guard status == noErr, let value = value else { return nil }
        return value as String
    }

    private static func selectedDataSourceName(_ device: AudioObjectID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSource,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: 0)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return nil }
        var ids = [UInt32](repeating: 0, count: Int(size) / MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &ids) == noErr,
              let dataSourceID = ids.first else { return nil }

        var inID = dataSourceID
        var outCF: CFString?
        var nameAddress = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDataSourceNameForIDCFString,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: 0)
        var nameSize = UInt32(MemoryLayout<AudioValueTranslation>.size)
        let status = withUnsafeMutablePointer(to: &inID) { input in
            withUnsafeMutablePointer(to: &outCF) { output in
                var translationIn = AudioValueTranslation(
                    mInputData: input, mInputDataSize: UInt32(MemoryLayout<UInt32>.size),
                    mOutputData: output, mOutputDataSize: UInt32(MemoryLayout<CFString?>.size))
                var translationOut = translationIn
                return AudioObjectGetPropertyData(device, &nameAddress, nameSize, &translationIn, &nameSize, &translationOut)
            }
        }
        guard status == noErr, let outCF = outCF else { return nil }
        return outCF as String
    }
}
