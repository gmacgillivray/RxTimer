# RxTimer engineering harness

## Architecture

- Keep workout timing, state transitions, and set progression in `TimerEngine`. SwiftUI renders state and sends actions. Keep round accounting in `RoundTracker` and audio and haptic policy in their coordinators.
- Produce one finalized result per workout. Summary and Core Data history must agree on workout identity, outcome, elapsed time, and logged splits. Check repeated finish actions for duplicate results.
- Preserve the active workout across recovery. Cover the real save/reload boundary when changing persistence, and keep older snapshots readable. Verify affected save triggers, including pause, backgrounding, set transitions, and round logging.
- Reuse existing navigation and controls across portrait and landscape. Inject the clock and storage for focused checks. See [architecture learnings](Docs/LEARNINGS.md) and [UX learnings](Docs/UX_LEARNINGS.md).
- Give each displayed timing metric an explicit reference point. Compare completed rounds using completed splits from the same set. Verify the clock and primary controls stay visible and tappable when timing details or transient feedback appear.
- Weigh each persistent control’s footprint against its expected use and the value it adds beyond existing actions. See [screen space and expected usage](Docs/UX_LEARNINGS.md#screen-space-and-expected-usage).

## Verification loops

Start by stating the user-visible outcome and how you will verify it. Pick the smallest loop that can show the outcome, and use its feedback to iterate.

| Change | Loop | Evidence |
| --- | --- | --- |
| Bug | Reproduce, fix, rerun the same check | Capture what failed and what passed. Prefer a deterministic clock for timing and isolated storage for persistence. |
| UX | Walk the baseline, capture the friction, make the change, repeat the walkthrough | Use the actual entry point. Capture before/after when layout changes. Check relevant orientations, accessibility labels, and controls while overlays are visible. |
| Device behavior | Rehearse in Simulator, then exercise the behavior on a device when available | State what was actually verified. Audibility over music, VoiceOver interaction, and locked-screen behavior need their own checks. See [QA scenarios](QA/SoakTestChecklist.md). |

If the check fails, identify whether the failure is in the app, the test, or the environment. Fix the cause and rerun. Keep any unverified behavior explicit in the PR.

## Build and review

Use the checked-in `WorkoutTimer.xcodeproj` and shared `WorkoutTimer` scheme. Choose an installed iPad simulator from `xcrun simctl list devices available`.

```sh
xcodebuild -project WorkoutTimer.xcodeproj -scheme WorkoutTimer \
  -destination 'platform=iOS Simulator,id=<simulator-udid>' test
```

Add `-only-testing:WorkoutTimerTests/<TestClass>/<testMethod>` for a focused test, then run the shared suite before requesting review. Report any separate UI walkthrough and its coverage. [Acceptance scenarios](Specs/ACCEPTANCE_TESTS.feature) and the [QA plan](Specs/QA_PLAN.md) provide examples. Use the current project and scheme for build instructions.

When asked to implement and open a PR, start from current `origin/main` on a scoped `codex/` branch. Keep unrelated changes out. Include the user-visible change, before/after evidence where relevant, test results, and device checks still open. Leave the PR open for merge approval.

Close the loop by asking what the next agent needs to know. Add a durable rule here only if it will guide future changes. Put local reproductions and screenshots in the PR, and longer rationale in the existing project docs.
