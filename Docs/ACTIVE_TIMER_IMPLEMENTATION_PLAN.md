# RxTimer active workout implementation plan

The athlete can switch between Clock and Performance without interrupting a workout, log rounds without obscuring the clock, and finish a set or workout with one tap. A mistaken finish can be undone for five seconds. The workout produces one result even if the app closes during that window.

This plan covers the active timer, transitions, recovery, and the result data they affect. Keep setup, navigation, existing workout configurations, and history browsing intact. The approved automatic EMOM mockup is the visual reference. Its preview controls, simulated splits, three sets, one-minute rest, and 15-minute cap are examples only. This plan supersedes conflicting active-screen proposals in [Timer UX follow-up](TIMER_UX_FOLLOWUP.md).

## Screen contract

| Mode | Initial view and accent | Main clock and progress | Supporting information | Running controls |
| --- | --- | --- | --- | --- |
| AMRAP | Performance, orange | Set remaining. Progress is set elapsed divided by set duration. | Rounds logged | Log Round, Finish |
| For Time with cap | Performance, blue | Set elapsed. Label the cap and use elapsed divided by the cap. | Rounds logged, no target | Log Round, Finish |
| For Time without cap | Performance, blue | Set elapsed, explicitly uncapped. Omit both ring and bar. | Rounds logged, no target | Log Round, Finish |
| EMOM | Clock, violet | Current interval remaining. Progress resets at each configured interval boundary. | Current interval out of total | Full-width Finish only |

“Finish” in the table means **Finish Set** on intermediate sets and **Finish Workout** on the last or only set. Neither For Time variant knows a target round count. EMOM advances automatically. Do not add Mark Done, round logging, or round Undo to EMOM. Preserve historical EMOM data.

- **Clock** uses high-contrast monospaced digits, a portrait ring when duration is known, and a centred landscape clock with a thin bar. Centre Rounds Logged in the header in both orientations and layouts. Keep the EMOM interval counter in the landscape Clock header. Use the approved reduced digit size as the visual reference. Keep the uncapped clock centred without an empty progress placeholder.
- **Performance** adds This Round, Last Round and the latest completed split comparison for AMRAP and For Time. For EMOM show Set Elapsed, Set Remaining and the next boundary in set time. Stack details below the clock in portrait and place them to the right in landscape. Use interval terminology when the configured interval differs from one minute.
- **Shared controls** keep the mode, set position and layout switch visible. The top-right icon names the destination for VoiceOver, such as “Switch to Clock”. Switch in place while running or paused. Remember the choice across rotation, relaunch and recovery. Preserve timing and round collection in either view. Use equal-width accent and subdued buttons for Log Round and Finish. Keep both stationary during feedback.
- **Tap to pause** applies to the clock and open workout surface. Exclude controls, overlays and their hit areas. Expose the tappable surface as Pause workout to assistive technology without a visible pause hint. Paused state freezes time and identifies Paused. Resume via the play overlay on the clock or the header hint. Keep End Workout as the only paused action below the clock. Round Undo belongs only in the five-second logging toast and disappears on pause. Omit separate Resume and Restart buttons.
- **Round feedback** lasts five seconds above the controls. Show round number, completed split, comparison with the preceding completed split in this set and Undo. Omit the first delta. Show ties neutrally and express faster or slower in words. A new log replaces the previous toast. Undo restores the current round start and prior split comparison. Never use the newly started round as a comparison operand.

## Set and finish behaviour

| Trigger | Immediate response | Afterward |
| --- | --- | --- |
| Finish Set | Freeze the set at the tap and begin configured rest immediately. Offer Undo for five seconds. | Show rest remaining, previous set duration and outcome, next set number and Skip Rest. Advance automatically at the deadline. |
| Natural AMRAP or EMOM end, or cap reached | Use the exact scheduled boundary. | Retain existing automatic progression and cap outcome policy. No manual Undo prompt. |
| Skip Rest | Record actual rest and start the next set immediately. | Reset set-local metrics. Preserve completed sets and workout identity. |
| Finish Workout | Freeze at the tap. Show total work excluding rest, recent set times and a full-width Undo button with a five-second countdown. | Commit once on expiry. Present the existing summary and retain Done and Repeat. |
| End Workout while paused | End the whole session early, including when sets remain. | Allow five-second Undo back to paused state. Exclude paused time. |
| Undo manual finish | Restore the prior set, splits, counters and clock anchors. Remove provisional rest and pending result. | For a running set, include the intervening seconds as work. Reconcile any natural boundary crossed while waiting. |

Manual For Time completion is a normal finish. A manually shortened AMRAP or EMOM set is early. Keep this distinction in the set record and result presentation. Label total work separately from elapsed workout time including actual rest. A finish never fabricates a logged round.

### Proposed edge-case policies to confirm before implementation

- Store one view preference per workout type. Both For Time variants share it. An explicit selection overrides the first-use default. The prototype’s individual test selections are not product defaults.
- If rest is zero or shorter than five seconds, advance on schedule and carry Undo into the next set until its original deadline. Explicit Skip Rest or a new workout action such as logging a round commits the preceding transition. Layout changes and rotation never commit it. Keep only one actionable finish Undo.
- Derive an early workout result if a timed set was manually shortened, even if later sets finish normally. Preserve per-set detail. Keep legacy outcomes unchanged. Confirm this aggregate rule against product expectations before changing history semantics.
- At exactly five seconds the finish wins. Resolve a natural deadline that has already passed before accepting a manual tap. Repeated taps must never advance two sets or create two results.

## Delivery sequence

### 1. Capture the baseline and lock down existing behaviour

Walk Quick Start, configured start and restored workout through the current timer. Record both orientations on one installed iPad simulator. Capture the existing controls, timing labels, set transitions, split toast, final summary and reopened history. Include a single-set run and a multi-set run with skipped rest. Record observed friction separately from anticipated risks.

Add deterministic characterization tests before changing semantics. In [TimerEngine](../Sources/Domain/Engine/TimerEngine.swift), finish() currently ends early and completeSet() can complete the workout. In [TimerViewModel](../Sources/UI/ViewModels/TimerViewModel.swift), the finished callback drives finalizeWorkout, including completeFinalRound and persistence. Verify what is counted and saved on each path. Keep the baseline green and add failing tests for the new requirements in the corresponding change.

### 2. Implement reversible transitions and recovery together

- Keep transition decisions in TimerEngine. Model a pending manual transition with its type, tap time, deadline, frozen outcome and pre-action state. Make the remaining Undo time a clock-derived value. Reuse the existing timing and foreground reconciliation paths. Do not make a SwiftUI timer responsible for committing a result.
- Keep round checkpoints and restoration in [RoundTracker](../Sources/Domain/RoundTracker.swift). Have TimerViewModel coordinate restoration with the engine. Audit set-change callbacks that save or reset rounds. Restore exactly once without replaying finish cues. Leave audio and haptic policy in their coordinators.
- Extend [WorkoutState](../Sources/Domain/Models/TimerState.swift) with backward-compatible optional transition data and recoverable time anchors. Save immediately on manual finish, Undo, skip, pause, resume, round log or correction, set change and backgrounding. Persist the frozen result inputs before publishing a terminal state.
- Update [WorkoutStateManager](../Sources/Services/WorkoutStateManager.swift) to reconcile a pending action before its normal stale-workout archive path. On reload, restore only the remaining window or commit an expired transition once. Reconcile actual elapsed rest and subsequent boundaries. Exercise a real save, object teardown and reload with isolated storage.
- Defer irreversible history writes and final summary publication until manual Undo expires. Make the existing workout ID the idempotency key across retries, including a crash after a successful write but before snapshot removal. Retain recoverable state on write failure. Verify that summary and Core Data share identity, outcome, work, actual rest and logged splits. Inspect existing serialization before deciding whether a lightweight migration is needed for per-set outcomes.

**Exit check** — An injected clock proves that Undo at 4.999 seconds restores the right set and expiry at 5.000 seconds commits once. Repeat the check after reload, during rest, across a cap, and with repeated taps. Natural completion still works without delay.

### 3. Build shared SwiftUI layouts and interactions

- In [TimerView](../Sources/UI/Screens/TimerView.swift) extract shared header, clock, metric group, action row and feedback regions. Use a single view model and the existing navigation path. Adapt placement using available geometry. Keep touch targets at least 44 points and reserve space for transient feedback.
- Add persisted Clock and Performance preferences through [SettingsManager](../Sources/Services/SettingsManager.swift). Bind the switch to presentation only. Drive the clock label, fraction, round count and interval position from the engine and view model. Reuse latestCompletedRoundDelta and existing time formatting.
- Wire Log Round, toast-only round Undo, pause surface, contextual Finish, rest countdown, Skip Rest and final recovery to the tested actions. Remove EMOM logging affordances and guard unsupported actions below the view. Keep the five-second split toast separate from finish recovery. Replace stale feedback when changing sets.
- Reuse the current summary and history screens. Check that Repeat starts a fresh identity and Done returns to Home without exposing the previous timer. Show missing legacy data honestly.

**Exit check** — Compare before and after at the same workout times. Rotate while paused, while Undo is visible, during rest and during pending finish. Verify no accidental pause on control taps, clipping, shifted buttons or duplicated navigation.

### 4. Verify and prepare review

| Check | Expected evidence |
| --- | --- |
| All four screen variants × two views × two orientations | Sixteen running captures or equivalent walkthrough evidence. Both For Time variants show only completed rounds. At 07:12 of 15:00, capped progress is 48%. Uncapped has no indicator. |
| Round logging | Splits of 45, 50, 48 and 48 seconds show no delta, 5s slower, 2s faster and a tie. Undo and re-log, then start a new set and verify no carryover. |
| Three-set rehearsal for every mode | Finish Set, Undo, finish again, wait through rest, skip the second rest, Finish Workout, Undo and finish again. Verify single-set wording, zero rest, short rest and timed automatic boundaries separately. |
| Recovery and results | Kill and reload before and after expiry, restore old snapshots, simulate a failed write and retry. Check one history row and matching summary. Check pause, background, round and set save triggers independently. |
| Accessibility and device behaviour | Check VoiceOver labels and focus, Dynamic Type, contrast, control reach and cue timing. On hardware verify VoiceOver interaction, audibility over music, haptics and locked-screen recovery. Record outstanding device checks explicitly. |

Extend TimerEngineExtendedTests, TimerViewModelTests, TimerViewModelExtendedTests, RoundTrackerTests, SettingsManagerTests and StateRestorationTests. Extend TimerControlsTests, WorkoutForegroundRecoveryUITests and WorkoutRepeatUITests for the real entry points. Update [acceptance scenarios](../Specs/ACCEPTANCE_TESTS.feature) and the [QA plan](../Specs/QA_PLAN.md) alongside the changes.

Choose one installed iPad from `xcrun simctl list devices available`. Run focused tests, the shared suite and separate UI walkthrough sequentially on that same simulator. Wait for each run to finish. Use the shared command below, adding `-only-testing:WorkoutTimerTests/<TestClass>/<testMethod>` for a focused case.

```sh
xcodebuild -project WorkoutTimer.xcodeproj -scheme WorkoutTimer \
  -destination 'platform=iOS Simulator,id=<simulator-udid>' \
  -parallel-testing-enabled NO test
```

For review, include before and after captures, exact test results, unverified device behaviour and any deviations from the mockup. Record durable implementation findings in [architecture learnings](LEARNINGS.md) or [UX learnings](UX_LEARNINGS.md). Keep local reproduction details in the PR.

## Handoff between phases

Update the [delivery and learning log](ACTIVE_TIMER_IMPLEMENTATION_STATUS.md) in each PR. Record the observed behaviour, decision and rationale, tests or walkthrough evidence, and remaining risks for the next agent. Promote reusable findings into the architecture or UX learnings. Read the latest entry before implementing the next phase.
