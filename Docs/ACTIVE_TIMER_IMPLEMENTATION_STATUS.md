# Active timer delivery and learning log

Read the [implementation plan](ACTIVE_TIMER_IMPLEMENTATION_PLAN.md) before starting a phase. Each phase records the decision, evidence, and handoff for the next change. Update the linked architecture or UX learnings when a finding applies beyond this change. Record merge identifiers in the next phase after GitHub confirms them.

| Phase | Scope | State |
| --- | --- | --- |
| 1 | Baseline and regression tests | Passed |
| 2 | Reversible engine transitions | Passed |
| 3 | Persistence and recovery | Pending |
| 4 | Clock and Performance | Pending |
| 5 | Running and paused actions | Pending |
| 6 | Round pacing and cap indicators | Pending |
| 7 | Rest and EMOM | Pending |
| 8 | Integration and polish | Pending |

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
