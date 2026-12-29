// Read-only inspection. This does not press keys, create taps or request permissions.
import AppKit
import ApplicationServices
import Carbon.HIToolbox

var taps = [CGEventTapInformation](repeating: CGEventTapInformation(), count: 256)
var count: UInt32 = 0
let status = CGGetEventTapList(UInt32(taps.count), &taps, &count)
let identifiers = ["com.panghu.voiceinput", "com.tencent.inputmethod.wetype"]
var rows: [[String: Any]] = []
for tap in taps.prefix(min(Int(count), taps.count)) {
    guard let bundle = NSRunningApplication(processIdentifier: tap.tappingProcess)?.bundleIdentifier,
          identifiers.contains(bundle) else { continue }
    rows.append([
        "bundle": bundle,
        "pid": tap.tappingProcess,
        "location": tap.tapPoint.rawValue,
        "listen_only": tap.options == .listenOnly,
        "enabled": tap.enabled,
        "flags_changed": (tap.eventsOfInterest & (UInt64(1) << CGEventType.flagsChanged.rawValue)) != 0,
    ])
}
var inputSource = "unknown"
if let input = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
   let raw = TISGetInputSourceProperty(input, kTISPropertyInputSourceID) {
    inputSource = Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
}
let healthy = rows.contains {
    ($0["bundle"] as? String) == "com.panghu.voiceinput"
        && ($0["location"] as? UInt32) == CGEventTapLocation.cghidEventTap.rawValue
        && ($0["listen_only"] as? Bool) == true
        && ($0["enabled"] as? Bool) == true
        && ($0["flags_changed"] as? Bool) == true
}
let output: [String: Any] = [
    "query_status": status.rawValue,
    "input_source": inputSource,
    "secure_input": IsSecureEventInputEnabled(),
    "voiceinput_hid_registered": healthy,
    "taps": rows,
    "physical_fn_verified": false,
]
let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
if status != .success || (CommandLine.arguments.contains("--expect-hid") && !healthy) { exit(1) }
