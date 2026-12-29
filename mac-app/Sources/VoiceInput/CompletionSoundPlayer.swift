import AVFoundation
import Foundation

/// Uses the normal system output route and volume; never opens an input device.
final class CompletionSoundPlayer: NSObject, AVAudioPlayerDelegate {
    private var player: AVAudioPlayer?
    var didFinish: ((Bool) -> Void)?

    @discardableResult
    func play(url: URL? = Bundle.main.url(forResource: "Completion", withExtension: "wav")) -> Bool {
        guard let url else { return false }
        do {
            player?.stop()
            let next = try AVAudioPlayer(contentsOf: url)
            next.delegate = self
            next.numberOfLoops = 0
            next.volume = 1
            player = next
            return next.prepareToPlay() && next.play()
        } catch { return false }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        didFinish?(flag)
        self.player = nil
    }
}
