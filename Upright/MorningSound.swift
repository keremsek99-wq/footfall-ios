import AVFoundation

/// The one sound Footfall plays itself: a short chord that settles when a mission is done.
/// Ambient, so the ring/silent switch and other audio are respected. Not an alarm.
@MainActor
enum MorningSound {
    private static var player: AVAudioPlayer?

    static func playResolve() {
        guard let url = Bundle.main.url(forResource: "footfall-resolve", withExtension: "wav") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.volume = 0.8
        player?.play()
    }
}
