import Foundation

public enum RecordingEscapeCancellationPolicy {
    public static let escapeKeyCode: UInt16 = 53

    public static func shouldCancel(
        isRecording: Bool,
        keyCode: UInt16,
        isRepeat: Bool
    ) -> Bool {
        isRecording && keyCode == escapeKeyCode && !isRepeat
    }
}
