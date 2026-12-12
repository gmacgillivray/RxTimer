import Foundation
import Combine

class AudioCoordinator {
    private let audio: AudioService
    private let backgroundAudio: BackgroundAudioService
    private let settings: SettingsManager

    init(audioService: AudioService = .shared, backgroundAudioService: BackgroundAudioService = .shared, settings: SettingsManager = .shared) {
        self.audio = audioService
        self.backgroundAudio = backgroundAudioService
        self.settings = settings
    }
    
    // Store configuration to handle Now Playing updates
    private var timerType: TimerType?
    private var numSets: Int = 0
    private var currentSet: Int = 1
    
    func configure(timerType: TimerType, numSets: Int) {
        self.timerType = timerType
        self.numSets = numSets
        self.currentSet = 1
    }

    func suspend() {
        audio.stopCues()
        backgroundAudio.stop()
        backgroundAudio.clearNowPlaying()
    }

    func reset() {
        backgroundAudio.stop()
        backgroundAudio.clearNowPlaying()
        self.currentSet = 1
    }
    
    func handleEvent(_ event: TimerEvent, workoutCompleted: Bool = true) {
        switch event {
        case .start, .resume:
            if settings.audioEnabled { backgroundAudio.start() }
        case .pause:
            backgroundAudio.stop()
        case .finish:
            let playsCompletionCue = timerType == .emom && settings.audioEnabled && workoutCompleted
            backgroundAudio.stop(keepingSessionActive: playsCompletionCue)
            backgroundAudio.clearNowPlaying()
            if playsCompletionCue {
                audio.play(.complete, onFinished: backgroundAudio.deactivateIfIdle)
            }
        case .restStart:
            // Update Now Playing for rest
            backgroundAudio.updateNowPlaying(
                timerType: "Rest",
                elapsed: "00:00", // Will be updated by ticks
                set: "Between Sets"
            )
        case .setStart:
             // Update Now Playing for work
             if let type = timerType {
                 let setInfo = numSets > 1 ? "Set \(currentSet) of \(numSets)" : nil
                 backgroundAudio.updateNowPlaying(
                     timerType: type.displayName,
                     elapsed: "00:00",
                     set: setInfo
                 )
             }
        case .setComplete:
            currentSet += 1
        default:
            break
        }
        playAudioForEvent(event)
    }
    
    // Called by ViewModel on every tick to update Now Playing center
    func updateNowPlaying(timeText: String, isResting: Bool, restText: String) {
        if isResting {
            backgroundAudio.updateNowPlaying(
                timerType: "Rest",
                elapsed: restText,
                set: "Between Sets"
            )
        } else if let type = timerType {
            let setInfo = numSets > 1 ? "Set \(currentSet) of \(numSets)" : nil
            backgroundAudio.updateNowPlaying(
                timerType: type.displayName,
                elapsed: timeText,
                set: setInfo
            )
        }
    }
    
    private func playAudioForEvent(_ event: TimerEvent) {
        guard settings.audioEnabled else { return }

        switch event {
        case .countdown(let seconds):
            guard settings.countdownSoundsEnabled else { return }
            switch seconds {
            case 3: audio.play(sound: "three")
            case 2: audio.play(sound: "two")
            case 1: audio.play(sound: "one")
            default: break
            }
        case .start:
            if timerType == .emom {
                audio.play(.go)
            } else {
                audio.play(sound: "go")
            }
        case .intervalTick, .setStart:
            if timerType == .emom { audio.play(.go) }
        case .restStart where timerType == .emom:
            audio.play(.rest)
        default:
            break
        }
    }
}
