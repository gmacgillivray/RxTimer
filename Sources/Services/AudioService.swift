import AVFoundation
import AudioToolbox
import UIKit

// Session changes and player calls can block in the audio server. Keep them
// ordered together without making the workout clock wait for either one.
enum WorkoutAudio {
    static let queue = DispatchQueue(label: "com.rxtimer.workoutAudio", qos: .userInitiated)
}

protocol WorkoutCuePlaying {
    func play(_ cue: AudioService.WorkoutCue, onFinished: (() -> Void)?)
    func play(sound: String)
    func stopCues()
}

final class AudioService: NSObject, AVAudioPlayerDelegate, WorkoutCuePlaying {
    static let shared = AudioService()

    enum WorkoutCue: String, CaseIterable {
        case go = "EMOMGo"
        case rest = "EMOMRest"
        case complete = "EMOMComplete"
    }

    private var cuePlayers: [WorkoutCue: AVAudioPlayer] = [:]
    private var completionHandler: (() -> Void)?

    // System sound mapping for countdown (Option A: Classic Beep Progression)
    private let systemSoundMap: [String: SystemSoundID] = [
        "three": 1103,  // Low pitch beep (SMS Received 3)
        "two": 1104,    // Medium pitch beep (SMS Received 4)
        "one": 1105     // Higher pitch beep (SMS Received 5)
    ]

    private let makePlayer: (WorkoutCue) -> AVAudioPlayer?

    init(makePlayer: @escaping (WorkoutCue) -> AVAudioPlayer? = { cue in
        guard let data = NSDataAsset(name: cue.rawValue)?.data else { return nil }
        return try? AVAudioPlayer(data: data)
    }) {
        self.makePlayer = makePlayer
        super.init()
    }

    func stopCues() {
        WorkoutAudio.queue.async { [self] in
            for player in cuePlayers.values { player.stop() }
            finishCompletionCue()
        }
    }

    func play(sound: String) {
        guard let id = systemSoundMap[sound] else { return }
        let deadline = DispatchTime.now() + 1
        WorkoutAudio.queue.async {
            if DispatchTime.now() < deadline { AudioServicesPlaySystemSound(id) }
        }
    }

    func play(_ cue: WorkoutCue, onFinished: (() -> Void)? = nil) {
        // A delayed countdown or transition must not replay over a later second.
        let deadline = DispatchTime.now() + 1
        WorkoutAudio.queue.async { [self] in
            guard DispatchTime.now() < deadline else {
                onFinished?()
                return
            }
            if cuePlayers[cue] == nil {
                let player = makePlayer(cue)
                player?.delegate = self
                cuePlayers[cue] = player
            }
            playOnQueue(cue, deadline: deadline, onFinished: onFinished)
        }
    }

    private func playOnQueue(_ cue: WorkoutCue, deadline: DispatchTime, onFinished: (() -> Void)?) {
        if cue == .complete {
            completionHandler = onFinished
        }
        if let player = cuePlayers[cue] {
            player.currentTime = 0
            if DispatchTime.now() < deadline, player.play() { return }
        }
        if cue == .complete { finishCompletionCue() }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        handlePlayerEnd(player)
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        handlePlayerEnd(player)
    }

    private func handlePlayerEnd(_ player: AVAudioPlayer) {
        WorkoutAudio.queue.async { [self] in
            if player === cuePlayers[.complete], !player.isPlaying { finishCompletionCue() }
        }
    }

    private func finishCompletionCue() {
        let handler = completionHandler
        completionHandler = nil
        handler?()
    }
}
