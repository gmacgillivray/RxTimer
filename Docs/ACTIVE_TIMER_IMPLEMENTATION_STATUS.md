# Active timer delivery and learning log

Read the [implementation plan](ACTIVE_TIMER_IMPLEMENTATION_PLAN.md) before starting a phase. Each phase records the decision, evidence, and handoff for the next change. Update the linked architecture or UX learnings when a finding applies beyond this change. Record merge identifiers in the next phase after GitHub confirms them.

| Phase | Scope | State |
| --- | --- | --- |
| 1 | Baseline and regression tests | Passed |
| 2 | Reversible engine transitions | Passed |
| 3 | Persistence and recovery | Passed |
| 4 | Clock and Performance | Passed |
| 5 | Running and paused actions | Passed |
| 6 | Round pacing and cap indicators | Passed |
| 7 | Rest and EMOM | Passed |
| 8 | Integration and polish | Passed |

## 1. Baseline

- Main b64dc7f uses different paths for early termination and set completion. The finished delegate synchronously finalizes the result. Introduce a reversible phase before that callback. Undo must never depend on deleting history.
- Treat skipped rest as actual elapsed time. The deterministic two-set fixture expects 15 + 3 + 6 seconds, including exactly three seconds of rest.
- Use the shared scheme for domain checks and WorkoutTimerSmoke for UI checks. Capture evidence on one iPad Air 11-inch (M4) simulator, sequentially. Physical iPad, locked-screen audio, music and VoiceOver interaction remain separate checks.

### Reproduction and handoff

- The initial 169-test suite passed. The first smoke run passed foreground recovery but failed all three repeat or rotation cases. The visible End Early action and missing Complete Set 1 of 2 showed that the tests inherited a different set count.
- For Time setup reads LastUsedConfig.FT. Override only that launch preference in repeat tests so each begins at one set without deleting the recovery snapshot under test. The final-set selector also incorporates the button-specific fix from PR #26. Replace the slider interaction when the new finish action ships.
- The simulator build already emits AppIntents metadata and XCTest deployment-target linker warnings. Compare subsequent logs with this baseline.
- Rerun passed the focused test, all 170 shared tests and all four smoke tests. The UI suite retained portrait, landscape, split and rest screenshots in its result bundle.

## 2. Reversible engine transitions

- Baseline merged as #27 at c87ad49. The new engine entry point remains disconnected from the production buttons until persistence and rendering are ready.
- A manual finish captures set, durations, pause state and a subsecond timestamp. Only the deadline publishes terminal completion. A pending final finish uses the paused state with an active display link, so presentation must check pendingTransition before rendering ordinary pause actions.
- Undo restores pre-tap work plus time since the tap for a running set. A paused termination remains paused. Rest starts at the tap and can already have advanced to the next set when Undo arrives.
- Handoff to persistence: save the prior round checkpoint before requesting the synchronous transition. Restore it before an Undo drives delegate callbacks. Preserve fractions in the timestamp because ISO 8601 snapshots currently encode dates at second precision.
- Verification: 21 focused engine and 172 shared tests passed. No UI changes.

## 3. Transition recovery

- Engine work merged as #28 at 6ff32e0. The first real-reload test restored set 1 with zero rounds instead of reaching set 2 and allowing Undo back to one logged round.
- Cause: requestFinish advances the engine before it decides whether a natural deadline takes precedence. The synchronous tick discarded a newly prepared checkpoint. Only discard a checkpoint after it has held an actual manual transition and that transition has ended.
- Save one pre-tap snapshot with the original transition timestamp and replay from it on recovery. Never create a new five-second deadline. Suppress recovery cues. A restored result may already exist at view appearance.
- Core Data set durations now prefer recorded work over the last logged round boundary. Use explicit taps for logged splits. A partially completed final round is not a logged split.
- Verification: All 20 restoration tests and 173 shared tests passed, including failed history save retry and legacy snapshots.

## 4. Clock and Performance

- Recovery merged as #29 at b5fc6af. The settings key uses the workout type, so capped and uncapped For Time share a preference.
- Keep one view model during rotation. The same header, metrics and clock reflow with available space. The iPad walkthrough exercised both layouts and rotation while the same set was running.
- Retain the existing finish gesture until the next phase replaces it. The clock and bottom row are separate regions so a tap gesture can be scoped to the open area.
- Verification: 9 settings, 174 shared and 4 smoke tests passed. Inspected portrait and both landscape variants.

## 5. Active actions

- Layouts merged as #30 at 872c4f2. The timing region owns the pause gesture. Header switches, feedback, split details and actions are siblings, so they can never trigger a parent pause tap.
- The header hint doubles as the accessible Pause workout button. A pending terminal finish replaces ordinary pause actions until expiry. A SwiftUI timeline displays the engine deadline and cannot finalize a result.
- After a manual set change, Skip Rest, a new log or an explicit pause accepts the new set. Display-only changes leave the deadline intact. Test the original tap time after backgrounding and on Repeat.
- Verification: 19 focused, 174 shared and 4 smoke tests passed. Screenshots show equal targets, a clear toast above the row with Splits expanded, and rest Undo.

## 6. Round pacing and cap indicators

- Controls merged as #31 at 86ee292. Compare only completed splits from the same set. Keep the previous round number visible in both the temporary toast and Performance detail. Omit the comparison after a set change until two rounds have been logged.
- Six logged rounds at 07:12 in a 15-minute For Time set correspond to 48% time progress. The same six rounds produce no progress indicator with an uncapped configuration. Never use the round count as a denominator.
- During a pending final finish the frozen reading is set elapsed, including for countdown modes. This keeps the manual tap time distinct from the five-second recovery deadline.
- Verification: 17 focused and 175 shared tests passed. All four smoke tests passed. Inspected the second-round toast and verified Undo restored round one.

## 7. Rest and automatic intervals

- Pacing merged as #32 at cd03da8. EMOM has three different time references. Interval progress uses the configured interval length, the next boundary uses set elapsed, and between-set recovery uses the configured rest time. The focused fixture uses 30-second intervals to expose hard-coded minute arithmetic.
- Suppress manual logging in the view model as well as the UI. Existing stored rounds remain readable. Show the preceding set's actual working time and distinguish manual early termination during rest.
- The automatic transition fixture checks 45 seconds into a 90-second set, followed by natural completion and a skipped 10-second rest after three actual seconds.
- The first shared run caught a Quick Start fixture that depended on manual EMOM rounds. The corrected fixture verifies rejected logging, advances to set two, then checks that the next launch starts at set one.
- Verification: 20 focused view-model tests, corrected Quick Start fixture, 176 shared and five UI tests passed. Inspected automatic EMOM and rest screenshots.

## 8. Integration and polish

- Automatic intervals and rest merged as #33 at d5ac624. Summary and history now share work, actual rest and per-set outcome details. Older rows retain their original totals and omit unavailable details.
- The legacy SQLite fixture initially omitted the required completion flag. Adding it exposed ambiguous class lookup while both model versions were loaded. Resolve inserts on the active model and keep the legacy model intact.
- The migration rehearsal verifies 75 seconds of work plus 4 seconds before Skip Rest and 10 seconds of scheduled rest. The first timed set ended early. The saved result retains the single logged split and 89 seconds elapsed.
- A separate restored-rest rehearsal ends, undoes and ends again. The single result contains one 60-second set and 10 seconds of actual rest. The paused Undo window contributes no elapsed time.
- Reviewed the 16 running combinations across both orientations. The uncapped For Time screen omits progress in both layouts. EMOM has a single full-width finish action. The other modes have equal-width controls.
- Hardware audio over music, locked-screen behavior and hands-on VoiceOver checks remain open. Use QA/SoakTestChecklist.md for device testing.
- Verification: 22 focused recovery tests, 178 shared tests and six UI tests passed sequentially on iPad Air 11-inch M4. Xcode reported a simctl lookup failure during supplementary diagnostic collection after testing. Results and screenshot attachments were available.
