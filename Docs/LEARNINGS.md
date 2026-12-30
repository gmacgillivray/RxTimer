# RxTimer Architecture Improvement - Learnings

## Patterns That Worked Well

### Set-based flag tracking
Replacing individual boolean flags (e.g., `emomCountdown3Emitted`, `emomCountdown2Emitted`, `emomCountdown1Emitted`) with a single `Set<Int>` and using `set.insert(value).inserted` as a combined check-and-mark operation. This reduces the reset surface area and makes the pattern extensible (e.g., adding countdown at 5 seconds requires zero code changes to the tracking mechanism).

### Thin delegation to extracted classes
When extracting `RoundTracker` and `DisplayThrottler`, the ViewModel retains `@Published` properties that sync from the extracted class. This preserves SwiftUI reactivity while moving logic out. The key insight: the ViewModel becomes a coordinator, not an implementer.

### Constructor injection with defaults
Using `init(service: ServiceType = .shared)` preserves the ergonomics of singleton access for production code while enabling test injection. No existing call sites need to change.

### Single navigation state enum
A single `@State navState: AppNavigationState` with associated values eliminates entire categories of bugs: impossible state combinations, stale state from forgotten cleanup, timing issues between multiple state variables.

## Anti-Patterns Avoided

### Over-extracting
Not every piece of code benefits from extraction. The remaining ~650 lines in TimerView are all tightly coupled view-specific code (layout properties, control button configurations) that wouldn't meaningfully benefit from further splitting.

### Breaking the Combine save chain
When removing the autosave timer, it was important to verify that all meaningful save points were already covered by event-driven saves (state transitions, background notification, round completion). The periodic timer was redundant, not essential.

## Architecture Notes

### Round timing reference points

A split is the duration of a round. A cumulative split is the elapsed work time in its set at the round boundary. Workout elapsed can also include actual between-set rest. Preserve those meanings through the live view, finalized result, and history. After a round is logged, the in-progress round clock starts again at zero. Use the two completed splits in the same set for the completion delta, and show a neutral result when they tie at display precision.

### File organization
- **Domain layer** (`Sources/Domain/`): Pure logic, no UIKit/SwiftUI imports. `TimerEngine`, `RoundTracker`, models.
- **UI layer** (`Sources/UI/`): Views, ViewModels, utilities. `TimeFormatter` and `DisplayThrottler` live here since they serve UI concerns.
- **Services** (`Sources/Services/`): Coordinators bridge between domain events and system services.

### Testing surface area
The extracted classes (`RoundTracker`, `DisplayThrottler`, `TimeFormatter`) are all independently unit-testable without any UI framework dependencies. The dependency injection in Rec 9 enables mocking coordinators and services in ViewModel tests.

### Workout timing while inactive
Suspend display updates when the app resigns active. On return, let `TimerEngine` consume elapsed phases at their deadlines and publish the current phase. Keep state updates and finalization enabled during reconciliation, and skip cues and announcements for missed boundaries. Existing cold-launch recovery still opens a saved workout paused.

Use the audio session for foreground cues. The release app ships without background audio or workout notifications. For on-device checks, use the [soak checklist](../QA/SoakTestChecklist.md).

## Active timer handoff

The engine calls the state delegate synchronously. Entering finished can publish the summary, enqueue a durable history write and clear the active snapshot before the initiating action returns. Keep reversible actions upstream of this boundary. The persistence queue already checks the workout UUID across pending files and Core Data. Preserve the original ID through recovery and allocate a fresh one for Repeat.

### Reversing a manual transition

A finish request can synchronously deliver a tick before accepting the action. Distinguish a prepared checkpoint from one containing an accepted transition. Save the pre-tap rounds and precise original deadline together. Restoring from the post-transition round tracker loses the previous set on zero-rest transitions. Reconcile overdue work and rest from their original boundaries with cues suppressed.

### Recording work and rest across model versions

Keep the original Core Data model available for lightweight migration. Resolve new managed objects against the active model explicitly. Loading a legacy SQLite model alongside the current version can make class-based entity lookup ambiguous. Test by creating an old store, reopening it through PersistenceController and writing a new result.

An absent actualRestSeconds means history lacks reliable set timing. A measured zero means the athlete took no rest. Keep those values distinct and never infer work from the final logged split or rest from the configured duration. Ending during recovered rest updates the previous set's rest and ends the session early. Undo must restore the paused rest anchor without adding another working set.

### Keeping workout controls responsive during audio stalls

Keep session activation, deactivation, player creation and playback on the same serial audio queue. Timer events must return without waiting for the audio server. A blocked rest cue used to consume the entire Finish Set undo window. When checking this path, enable sound and measure from the tap itself, since UI automation can wait for the app to become idle before it starts looking for Undo.

Skip cues still waiting to start after one second so delayed countdowns cannot play in a burst. Even a dropped or failed completion cue must release the session if the workout is still idle.

### Live elapsed time and calendar dates

TimerEngine anchors a continuous clock once per engine. Its live instants use Date arithmetic, but only differences between instants from the same engine measure elapsed time. Use the engine's live clock for visual throttling, time limits and undo deadlines. On Darwin, CLOCK_MONOTONIC advances through sleep, allowing foreground reconciliation to consume the correct deadlines.

Store calendar dates for history and recovery. Use transitionForRecovery to convert a pending finish before encoding it. On relaunch, a saved calendar timestamp determines the initial age, then the live clock takes over. A backwards clock correction while terminated can restart the five-second window but cannot extend it past five seconds from recovery. A forward correction while terminated can expire it. Tests should drive the two clocks independently and reload through WorkoutStateManager.

Both Get Ready states are transient. Discard them before checking stale-workout expiry. If the persistent store fails to open, gate recovery and pending writes until retry succeeds against the same store.
