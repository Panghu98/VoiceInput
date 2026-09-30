import AVFoundation
import Foundation

// Compile with Sources/VoiceInput/CompletionSoundPlayer.swift, then pass the installed WAV.
@main struct SoundIntegration {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else { exit(2) }
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let file = try AVAudioFile(forReading: url)
        guard file.processingFormat.sampleRate == 48_000,
              abs(Double(file.length) / file.processingFormat.sampleRate - 0.38) < 0.001 else { exit(3) }
        let start = Date()
        let player = CompletionSoundPlayer()
        var finished: Bool?
        player.didFinish = { finished = $0 }
        guard player.play(url: url) else {
            print("API-201 失败：系统未启动播放")
            exit(4)
        }
        while finished == nil && Date().timeIntervalSince(start) < 3 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        guard finished == true else {
            print("API-201 失败：未收到成功结束回调")
            exit(5)
        }
        print(String(format: "API-201 通过：正式资源48000Hz/0.38s，真实系统播放完成，耗时%.3fs", Date().timeIntervalSince(start)))
    }
}
