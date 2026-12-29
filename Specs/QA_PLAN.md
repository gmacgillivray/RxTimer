# QA Plan
- Timing drift ≤ 75ms over 30m (screen on), ≤ 150ms (locked).
- Interruptions: phone call during EMOM resumes at boundary.
- Background: Background audio mode keeps timer accurate within 150ms while locked.
- Accessibility: Dynamic Type XXXL fits; VoiceOver order; contrast ≥ 7:1.
- Performance: CPU ≤ 10% avg on A14/A15 (15m AMRAP).
- Usability: buttons ≥ 52pt; readable at 3–15 ft.

## Active timer verification

Use the [active timer plan](../Docs/ACTIVE_TIMER_IMPLEMENTATION_PLAN.md) for the mode matrix and the [phase log](../Docs/ACTIVE_TIMER_IMPLEMENTATION_STATUS.md) for evidence. Run the shared WorkoutTimer tests and then WorkoutTimerSmoke sequentially on the same simulator with parallel testing disabled. The layout matrix opens configured workouts, rotates through both orientations, exercises both layouts and attaches screenshots.

On hardware, verify the following independently.

1. Run each mode with music playing and lock the device through an interval, rest and final completion. Check audio continuity, actual cue audibility and haptics.
2. With VoiceOver, locate Pause workout, the layout switch, Undo Finish Set, “Oops, I’m not done”, “I’m really done” and the round comparison. Check the summary countdown and both action hints. Double tap Finish Workout and verify the second tap cannot commit the workout within 650 ms. Verify immediate recovery, deliberate confirmation after the guard, and automatic completion after five seconds each in a separate run. Confirm focus returns to the correct set. Test large text, touch targets and contrast in portrait and landscape.
3. Try a short rest on a three-set session, undo near the deadline and check recovery after relaunch. Compare work, actual rest, early termination and explicit rounds in summary and reopened history. Verify older history displays no invented rest values.
