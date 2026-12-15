import AVFoundation
import AudioToolbox
import UIKit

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

    private override init() {
        super.init()
        for cue in WorkoutCue.allCases {
            guard let data = NSDataAsset(name: cue.rawValue)?.data,
                  let player = try? AVAudioPlayer(data: data) else { continue }
            player.delegate = self
            cuePlayers[cue] = player
        }
    }

    func stopCues() {
        for player in cuePlayers.values { player.stop() }
        finishCompletionCue()
    }

    func play(sound: String) {
        if let systemSoundID = systemSoundMap[sound] {
            AudioServicesPlaySystemSound(systemSoundID)
        }
    }

    func play(_ cue: WorkoutCue, onFinished: (() -> Void)? = nil) {
        if cue == .complete {
            completionHandler = onFinished
        }
        if let player = cuePlayers[cue] {
            player.currentTime = 0
            if player.play() { return }
        }
        if cue == .complete { finishCompletionCue() }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        if player === cuePlayers[.complete] { finishCompletionCue() }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        if player === cuePlayers[.complete] { finishCompletionCue() }
    }

    private func finishCompletionCue() {
        let handler = completionHandler
        completionHandler = nil
        handler?()
    }
}
