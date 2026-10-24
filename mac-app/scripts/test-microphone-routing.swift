import CoreAudio
import Foundation

@main
struct MicrophoneRoutingChecks {
    static func main() throws {
        let started = Date()
        let microphone: AudioDeviceID = 97
        let output: AudioDeviceID = 91
        let otherMicrophone: AudioDeviceID = 98
        let aggregate: AudioDeviceID = 148
        let nested: AudioDeviceID = 149
        var failures: [String] = []
        var count = 0

        func check(_ name: String, current: AudioDeviceID = 148, selected: AudioDeviceID = 97,
                   members: [AudioDeviceID: [AudioDeviceID]] = [:],
                   channels: [AudioDeviceID: UInt32] = [:], expected: Bool) {
            count += 1
            let actual = MicrophoneDevices.inputRouteMatches(current, selected: selected,
                activeSubdevices: { members[$0] }, inputChannels: { channels[$0] })
            if actual != expected { failures.append(name) }
        }

        check("selected direct device is preserved", current: microphone, expected: true)
        check("different direct device requires selection", current: otherMicrophone, expected: false)
        check("default aggregate already uses HyperX input", members: [aggregate: [microphone, output]],
              channels: [aggregate: 1, microphone: 1, output: 0], expected: true)
        check("aggregate member order does not affect routing", members: [aggregate: [output, microphone]],
              channels: [aggregate: 1, microphone: 1, output: 0], expected: true)
        check("different aggregate input requires selection", members: [aggregate: [otherMicrophone, output]],
              channels: [aggregate: 1, otherMicrophone: 1, output: 0], expected: false)
        check("mixed microphone aggregate is rejected", members: [aggregate: [microphone, otherMicrophone]],
              channels: [aggregate: 2, microphone: 1, otherMicrophone: 1], expected: false)
        check("missing member channel query is rejected", members: [aggregate: [microphone, output]],
              channels: [aggregate: 1, microphone: 1], expected: false)
        check("missing aggregate member query is rejected", channels: [aggregate: 1, microphone: 1], expected: false)
        check("output-only aggregate is rejected", members: [aggregate: [output]],
              channels: [aggregate: 0, microphone: 1, output: 0], expected: false)
        check("empty aggregate is rejected", members: [aggregate: []],
              channels: [aggregate: 1, microphone: 1], expected: false)
        check("additional aggregate channels are rejected", members: [aggregate: [microphone, output]],
              channels: [aggregate: 2, microphone: 1, output: 0], expected: false)
        check("nested input aggregate is conservatively rejected",
              members: [aggregate: [nested, output], nested: [microphone]],
              channels: [aggregate: 1, nested: 1, microphone: 1, output: 0], expected: false)
        check("aggregate self-reference is rejected", members: [aggregate: [aggregate, microphone]],
              channels: [aggregate: 1, microphone: 1], expected: false)
        check("duplicate input membership is rejected", members: [aggregate: [microphone, microphone]],
              channels: [aggregate: 1, microphone: 1], expected: false)
        check("unknown device cannot match unknown selection", current: 0, selected: 0, expected: false)

        let result: [String: Any] = [
            "case": "REG-MIC-ROUTE-01", "checks": count, "failures": failures,
            "audio_capture_started": false, "system_default_changed": false,
            "duration_seconds": Date().timeIntervalSince(started), "passed": failures.isEmpty
        ]
        print(String(data: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), encoding: .utf8)!)
        if !failures.isEmpty { exit(1) }
    }
}
