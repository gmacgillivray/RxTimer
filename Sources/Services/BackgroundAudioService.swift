import Foundation
import AVFoundation
import MediaPlayer

final class BackgroundAudioService {
    static let shared = BackgroundAudioService()

    private var sessionNeeded = false
    private var sessionActive = false
    private let audioSession = AVAudioSession.sharedInstance()

    private init() {}

    func start() {
        do {
            try audioSession.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try audioSession.setActive(true)
            sessionActive = true
            sessionNeeded = true

        } catch {
            print("Failed to activate workout audio: \(error)")
        }
    }

    func stop(keepingSessionActive: Bool = false) {
        sessionNeeded = false
        if !keepingSessionActive { deactivateIfIdle() }
    }

    func deactivateIfIdle() {
        guard sessionActive && !sessionNeeded else { return }
        try? audioSession.setActive(false, options: .notifyOthersOnDeactivation)
        sessionActive = false
    }

    func updateNowPlaying(timerType: String, elapsed: String, set: String?) {
        var nowPlayingInfo = [String: Any]()
        nowPlayingInfo[MPMediaItemPropertyTitle] = "\(timerType) Workout"
        nowPlayingInfo[MPMediaItemPropertyArtist] = "Elapsed: \(elapsed)"
        if let set = set {
            nowPlayingInfo[MPMediaItemPropertyAlbumTitle] = set
        }
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = 1.0

        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }

    func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
