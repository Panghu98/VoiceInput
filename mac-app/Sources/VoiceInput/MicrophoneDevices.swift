import AudioToolbox
import CoreAudio
import Foundation
import VoiceInputCore

struct MicrophoneDevice: Identifiable, Equatable {
    let id: String
    let name: String
    let audioDeviceID: AudioDeviceID
}

struct MicrophoneDeviceSnapshot: Equatable {
    var devices: [MicrophoneDevice] = []
    var defaultUID: String?

    func resolve(_ selectedUID: String?) -> MicrophoneDevice? {
        guard let uid = MicrophoneRouting.resolve(selectedUID: selectedUID,
            availableUIDs: devices.map(\.id), defaultUID: defaultUID) else { return nil }
        return devices.first { $0.id == uid }
    }
}

enum MicrophoneDeviceError: LocalizedError {
    case unavailable, disconnected, queryFailed, routingFailed

    var errorDescription: String? {
        switch self {
        case .unavailable: "未检测到可用麦克风"
        case .disconnected: "所选麦克风未连接，请重新连接或选择其他麦克风"
        case .queryFailed: "无法读取麦克风列表，请稍后重试"
        case .routingFailed: "无法连接所选麦克风，请检查设备后重试"
        }
    }
}

enum MicrophoneDevices {
    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func snapshot() throws -> MicrophoneDeviceSnapshot {
        var property = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr else {
            throw MicrophoneDeviceError.queryFailed
        }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        if size > 0 {
            let status = ids.withUnsafeMutableBytes {
                AudioObjectGetPropertyData(system, &property, 0, nil, &size, $0.baseAddress!)
            }
            guard status == noErr else { throw MicrophoneDeviceError.queryFailed }
            ids = Array(ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.size))
        }
        let devices = ids.compactMap { id -> MicrophoneDevice? in
            guard number(id, selector: kAudioDevicePropertyDeviceIsAlive) == 1,
                  (inputChannelCount(id) ?? 0) > 0,
                  let uid = string(id, selector: kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
            return MicrophoneDevice(id: uid,
                name: string(id, selector: kAudioObjectPropertyName) ?? "未命名麦克风", audioDeviceID: id)
        }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }
        let defaultID = number(system, selector: kAudioHardwarePropertyDefaultInputDevice)
        return MicrophoneDeviceSnapshot(devices: devices,
            defaultUID: devices.first { $0.audioDeviceID == defaultID }?.id)
    }

    static func resolve(_ selectedUID: String?) throws -> MicrophoneDevice {
        guard let device = try snapshot().resolve(selectedUID) else {
            throw selectedUID == nil ? MicrophoneDeviceError.unavailable : .disconnected
        }
        return device
    }

    /// Changes only this engine's input unit. Never changes the system default.
    static func select(_ device: MicrophoneDevice, on unit: AudioUnit) throws {
        var current: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let readStatus = AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0, &current, &size)
        if readStatus != noErr || !inputRouteMatches(current, selected: device.audioDeviceID) {
            var desired = device.audioDeviceID
            guard AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global, 0, &desired, UInt32(MemoryLayout<AudioDeviceID>.size)) == noErr else {
                throw MicrophoneDeviceError.routingFailed
            }
        }
        size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global, 0, &current, &size) == noErr,
            inputRouteMatches(current, selected: device.audioDeviceID) else {
            throw MicrophoneDeviceError.routingFailed
        }
    }

    /// AVAudioEngine can combine the selected input and the system output in a private aggregate.
    /// Rebinding that already-correct route can trigger a configuration change during startup.
    static func inputRouteMatches(_ current: AudioDeviceID, selected: AudioDeviceID,
                                  activeSubdevices: (AudioDeviceID) -> [AudioDeviceID]? = resolvedActiveSubdevices,
                                  inputChannels: (AudioDeviceID) -> UInt32? = inputChannelCount) -> Bool {
        guard current != kAudioObjectUnknown, selected != kAudioObjectUnknown else { return false }
        if current == selected { return true }
        guard let members = activeSubdevices(current), !members.isEmpty,
              let selectedChannels = inputChannels(selected), selectedChannels > 0,
              inputChannels(current) == selectedChannels else { return false }
        var foundSelectedInput = false
        for member in members {
            guard member != current, let channels = inputChannels(member) else { return false }
            if channels > 0 {
                // Require one complete selected input; reject mixed, nested, or duplicate inputs.
                guard member == selected, !foundSelectedInput, channels == selectedChannels else { return false }
                foundSelectedInput = true
            }
        }
        return foundSelectedInput
    }

    private static func resolvedActiveSubdevices(_ id: AudioDeviceID) -> [AudioDeviceID]? {
        var property = address(kAudioAggregateDevicePropertyActiveSubDeviceList)
        var size: UInt32 = 0
        guard AudioObjectHasProperty(id, &property),
              AudioObjectGetPropertyDataSize(id, &property, 0, nil, &size) == noErr,
              size > 0, Int(size) % MemoryLayout<AudioObjectID>.size == 0 else { return nil }
        var members = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        let capacity = size
        let status = members.withUnsafeMutableBytes {
            AudioObjectGetPropertyData(id, &property, 0, nil, &size, $0.baseAddress!)
        }
        guard status == noErr, size <= capacity,
              Int(size) % MemoryLayout<AudioObjectID>.size == 0 else { return nil }

        var devices: [AudioDeviceID] = []
        for member in members.prefix(Int(size) / MemoryLayout<AudioObjectID>.size) {
            // AudioSubDevice objects have no streams. Resolve their UID before reading channels.
            guard let uid = string(member, selector: kAudioDevicePropertyDeviceUID), !uid.isEmpty else { return nil }
            var qualifier = uid as CFString
            var translated: AudioDeviceID = kAudioObjectUnknown
            var translatedSize = UInt32(MemoryLayout<AudioDeviceID>.size)
            var translateProperty = address(kAudioHardwarePropertyTranslateUIDToDevice)
            let translateStatus = withUnsafePointer(to: &qualifier) {
                AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &translateProperty,
                    UInt32(MemoryLayout<CFString>.size), $0, &translatedSize, &translated)
            }
            guard translateStatus == noErr,
                translatedSize == MemoryLayout<AudioDeviceID>.size,
                translated != kAudioObjectUnknown else { return nil }
            devices.append(translated)
        }
        return devices
    }

    private static func number(_ id: AudioObjectID, selector: AudioObjectPropertySelector) -> UInt32? {
        var property = address(selector)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }

    private static func string(_ id: AudioObjectID, selector: AudioObjectPropertySelector) -> String? {
        var property = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &value) == noErr else { return nil }
        // Core Audio returns these CFString properties retained; consume that ownership.
        return value?.takeRetainedValue() as String?
    }

    private static func inputChannelCount(_ id: AudioObjectID) -> UInt32? {
        var property = address(kAudioDevicePropertyStreamConfiguration, scope: kAudioObjectPropertyScopeInput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &property, 0, nil, &size) == noErr,
              size >= MemoryLayout<UInt32>.size else { return nil }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        let capacity = size
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, memory) == noErr,
              size <= capacity, size >= MemoryLayout<UInt32>.size else { return nil }
        let count = memory.load(as: UInt32.self)
        if count == 0 { return 0 }
        let requiredSize = MemoryLayout<AudioBufferList>.size + (Int(count) - 1) * MemoryLayout<AudioBuffer>.stride
        guard Int(size) >= requiredSize else { return nil }
        return UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to: AudioBufferList.self))
            .reduce(0) { $0 + $1.mNumberChannels }
    }
}
