import AVFoundation
import Foundation

/// One stopped engine, owned by AudioRecorder and accessed only on its lifecycle queue.
/// Every capture still creates its own sink, bridge, converter, buffers and callbacks.
final class RecorderEngineCache {
    private var cached: RecorderEngineResource?

    func take(for device: MicrophoneDevice) -> RecorderEngineResource? {
        let resource = cached
        cached = nil
        guard let resource, resource.matches(device) else { return nil }
        return resource
    }

    func store(_ resource: RecorderEngineResource) -> Bool {
        guard !resource.engine.isRunning, resource.isValid else { return false }
        cached = resource
        return true
    }

    func discard() { cached = nil }
}

final class RecorderEngineResource {
    let engine: AVAudioEngine
    private let device: MicrophoneDevice
    private let format: AVAudioFormat
    private let lock = NSLock()
    private var invalidated = false
    private var observer: NSObjectProtocol?

    init(engine: AVAudioEngine, device: MicrophoneDevice, format: AVAudioFormat) {
        self.engine = engine
        self.device = device
        self.format = format
        // This observer survives a normal stop. In particular it never starts,
        // stops or releases an engine on Core Audio's notification thread.
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.lock.lock()
            self.invalidated = true
            self.lock.unlock()
        }
    }

    var isValid: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !invalidated
    }

    func checkConfiguration() throws {
        if !isValid { throw AudioRecorderStartupError.configurationChanged }
    }

    func matches(_ requested: MicrophoneDevice) -> Bool {
        guard device.id == requested.id, device.audioDeviceID == requested.audioDeviceID,
              !engine.isRunning, isValid else { return false }
        let input = engine.inputNode
        guard format.isEqual(input.inputFormat(forBus: 0)), let unit = input.audioUnit else { return false }
        var current: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                                  kAudioUnitScope_Global, 0, &current, &size) == noErr,
              size == MemoryLayout<AudioDeviceID>.size,
              MicrophoneDevices.inputRouteMatches(current, selected: requested.audioDeviceID) else { return false }
        return isValid
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }
}
