import Foundation
import AVFoundation
import Observation

/// カードの窓だけを試聴する（#393）。
@MainActor
@Observable
final class ShareCardPlayer {
    private(set) var isPlaying = false
    private var player: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    func toggle(url: URL, range: ClosedRange<Double>) {
        if isPlaying {
            stop()
            return
        }
        play(url: url, range: range)
    }

    func play(url: URL, range: ClosedRange<Double>) {
        stop()
        guard range.upperBound > range.lowerBound else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.currentTime = range.lowerBound
            player.prepareToPlay()
            guard player.play() else { return }
            self.player = player
            isPlaying = true
            let seconds = max(0.1, range.upperBound - range.lowerBound)
            stopTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        } catch {
            stop()
        }
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil
        player?.stop()
        player = nil
        isPlaying = false
    }
}
