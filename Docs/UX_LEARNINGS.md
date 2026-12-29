# RxTimer UX Improvement - Learnings

## Workout mode colours

Carry the mode accent from selection and setup through countdown, the active timer, rest, and results. For Time uses blue, AMRAP uses orange, and EMOM uses violet. Use the accent for clock framing and routine controls. Keep the primary clock digits high contrast. Reserve outcome colours for compact indicators with explicit labels, such as a green checkmark beside “Workout Complete”. Check contrast in portrait and landscape.

## Patterns That Worked Well

### Shared extracted views for orientation support
Extracting `timeDisplayContent` and `secondaryInfoView` as computed properties lets portrait and landscape layouts reuse identical logic while differing only in layout structure (VStack vs HStack). This avoids code duplication while keeping each layout definition clear and readable.

### Settings gating via coordinator injection
Adding `settings: SettingsManager = .shared` to coordinators rather than checking settings at the ViewModel level keeps the gating logic close to the side effect (audio/haptic playback) and preserves testability. The coordinator is the right abstraction level — it's already the "should I do this thing?" decision point.

### DispatchWorkItem for cancellable timers
Using `DispatchWorkItem` for the undo toast auto-dismiss is cleaner than tracking Timer objects. The `cancel()` method provides clean teardown when a new toast arrives before the old one expires.

### Set-based undo via array operations
`RoundTracker.undoLastRound()` uses `removeLast()` on the array and restores state from the new last element (or defaults if empty). This is simpler than maintaining a parallel undo stack and leverages the rounds array as its own history.

### Optional callbacks for backward compatibility
Making `onRepeat` optional in `WorkoutSummaryView` means existing call sites (like the pending workout summary) can adopt the feature incrementally without breaking.

## Anti-Patterns Avoided

### Not duplicating orientation-specific code
The initial impulse was to have separate VStack-based and HStack-based views with copy-pasted content. Instead, shared components (`timeDisplayContent`) keep the views DRY while `isLandscape` conditionals in size properties handle the dimensional differences.

### Not over-engineering settings
A simple `UserDefaults`-backed `@Published` property pattern is sufficient. No need for a Codable settings struct or CoreData persistence for 3 boolean toggles. The `didSet` pattern keeps persistence automatic and invisible.

### Not adding settings checks everywhere
Rather than sprinkling `if settings.audioEnabled` throughout the ViewModel, the check lives in one place per coordinator. The ViewModel doesn't even know settings exist — it just calls `handleEvent()` as before.

## Testing compound controls

Query the accessibility button directly when a SwiftUI control contains text with the same label. Searching all descendants can match both the label and its parent, preventing XCTest from reaching the gesture. Validate the action by checking the resulting state as well as the control's existence.

### Active layout changes

Use Clock as the starting view for every mode unless Settings → Default clock view is set to Performance. Key an in-workout layout choice by workout UUID so recovery keeps the choice and Repeat starts fresh. The old per-mode toggles represented the last view used and should not override the new default. Keep the workout view model outside the layout branch. Use the actual available geometry after safe-area insets and splits. Test the clock and round button for vertical separation in either orientation rather than fixing the button to a particular side of the clock.

### Comparing the iPad timer with the approved design

Compare both orientations at the same set time and with completed rounds. An empty split history hides the pace comparison and makes the panel look shorter. Measure primary control height relative to the available screen, and check it again with splits open. Stack the two Performance metrics on the right in wide iPad windows. Keep them side by side when the split table needs the vertical space.

Use minute labels only for 60-second EMOM intervals. The main countdown is interval-relative, while the next boundary and total elapsed use set time. On the dark active screen the lighter mode accents support both coloured text and black text on filled controls.

### Paused clock and pending finish

TimerEngine uses the paused state for both a user pause and a provisional workout finish. Offer the clock play target and header resume action only during a user pause. Keep the finish reading bright and return to the pre-finish state when the athlete chooses “Oops, I’m not done”. Keep the play icon centred on the digits so it covers the separator without hiding the numbers.

### Screen space and expected usage

Before reserving space for a persistent control, estimate how often athletes will use that specific control in that state. Compare its footprint in portrait and landscape with what it displaces, especially clock legibility and access to primary actions. Consider urgency, discoverability, accessibility and the cost of a missed or accidental tap. Record assumptions separately from measured usage. For low-value controls, evaluate a contextual action or secondary menu.

The previous paused screen devoted two thirds of the action row to Resume and Restart. Resuming is common, but the clock and header already offer an accessible resume action. Restart was expected to be infrequent and risks losing progress. These are design estimates. Keep only a compact End Workout button below the paused clock. Round Undo belongs exclusively in the five-second round log toast. Dismiss it on pause and do not revive it on resume. Finish Undo has its own independent deadline. Do not expand the destructive action to fill the vacated space.

### Between-set rest

Group the rest countdown, remaining-rest bar, next set and previous work duration together. Keep the previous set outcome explicit for shortened timed sets. During the reversible window, Undo and Skip Rest share the action row equally. Undo shows seconds until the finish becomes final. Skip Rest expands when Undo expires. Check that the two progress indicators use their own deadlines and that the clock and actions fit with splits open.

### Five-second workout finish

Show total work during the Undo window. Read completed working times and the frozen final set from the pending transition. A finish during recovered rest already has that set in the checkpoint. Never append a second copy or include rest in the work clock. Show up to three recent set times and keep the full breakdown in the saved summary.

Both layouts share two equal finish actions. “Oops, I’m not done” is available immediately. “I’m really done” occupies the same area as Finish Workout, so a second tap could otherwise save the workout by mistake. TimerEngine rejects confirmation for the first 650 ms and SwiftUI reflects that guard. Use the original transition timestamp across recovery. Confirmation and automatic expiry commit the same frozen work exactly once. Keep Undo Finish Set and round Undo independent.

### Active timer typography

Use rounded, monospaced digits for the main timer, split times and supporting clocks. Keep action labels in the standard system face. Uncapped For Time can use more width without a ring. In portrait, raise the reserved round area as a unit so feedback never moves the clock. With splits expanded, preserve vertical clearance above the controls.

### Active timer header

Keep Rounds Logged centred against the full screen in Clock and Performance. Equal-width outer columns prevent the mode or set label from pushing the counter off-centre. Narrow windows place the count on its own centred header line. EMOM keeps its interval reference.

### Workout summary comparisons

RoundTracker reserves space for planned sets. Show selectors for recorded sets, including those with no rounds, and hide the selector for a single recorded set. Keep workout totals independent of the selection. Compute the average from completed splits, since the last logged round can precede the end of work. Start each set with no prior split.

For EMOM, count full intervals separately in each set. Show partial time in that set's bar. Time elapsed cannot tell us whether the athlete completed the prescribed movements.

On iPhone, combining set duration and round count in the selector keeps the first five sample splits visible on an iPhone 17e. Check the actual recorded duration when selecting an AMRAP set, since it may exceed the cumulative time of its last split. Exercise a second set with a different pace and verify that only the selected set’s metrics change. Keep Repeat and Done outside the scrolling results.

### Home screen rotation

Let the grid choose its column count from the width SwiftUI offers it. Reading UIScreen.main.bounds in the home view left the initial column count in place after rotation. Rehearse a landscape launch, rotate to portrait, then rotate to the other landscape orientation. Check all three titles and the descriptions beneath them.

### Browsing saved workouts

Use the recorded configuration for History → Repeat, including the original number of planned sets. Open the configuration screen before starting. A saved result may have fewer recorded sets than planned. Full intervals require the original interval length and actual work in each set. Keep elapsed-only history readable when that timing is unavailable.

Use the Core Data object ID to keep selection stable across layout changes. Keep selection separate from the automatic first-row preview so rotating an untouched list does not push a portrait detail screen.

### Settings previews

The clock cards illustrate one sample workout. Exclude example times from accessibility labels so each card announces its name and selection. Check the last switch by tapping it after rotation. A partly clipped switch can still be reported as hittable by UI automation.

### Closing a round

For AMRAP and For Time, Finish Set and Finish Workout close the interval from the last logged split (or set start) to the tap. Ending paused work uses the frozen work time. Ignore a second tap within 0.1 seconds of logging a round. Undo restores the pre-finish splits. Automatic expiry can leave a partial round, so retain only logged splits there. Rest and EMOM never add rounds.

### In-place round feedback

Reserve the last-round slot from the start of an AMRAP or For Time set. Log Round replaces its contents for five seconds, or replaces the comparison panel in Performance. A separate row above the actions moved the iPad portrait clock by about 117 points on the first log. Compare the clock midpoint and height and both action frames before, during and after confirmation. Keep Undo above the pause hit area. The first split has no comparison. New logs restart the window, and pausing or leaving the set clears it.

Check the gap above the actions with the progress ring visible and with splits expanded. The ring brings the iPad portrait confirmation closer to the buttons than an uncapped timer does. Move the confirmation within its reserved area when space is tight. Keep the round count readable from a distance without changing the 50/50 action split.

### Live splits and landscape spacing

Use the active set number to limit the selector to sets already reached. RoundTracker reserves slots for future sets. Keep each change relative to the previous completed split in the selected set. Keep row headings fixed, show the latest columns when opening the table, and return to the active set on a new log or Undo. Recheck the seventh round on iPad and fifth on iPhone to exercise horizontal scrolling.

In landscape Clock view, the uncapped For Time display has space between the digits and the round slot. Move the whole reserved slot up so the last split and confirmation stay together. With a progress bar, reserve space below the stack instead to avoid covering the bar. Verify both states with the table open and closed.
