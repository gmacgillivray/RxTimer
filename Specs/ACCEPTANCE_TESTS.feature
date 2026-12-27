Feature: Active workout timing, transitions and cues
  Scenario: AMRAP basic countdown
    Given an AMRAP timer set to 15 minutes
    When the user taps Start
    Then the timer counts down from 15:00 to 00:00
    And at 01:00 remaining a "last_minute" cue plays
    And at 00:30 remaining a "30s_left" cue plays
    And from 00:10 to 00:00 a per-second "countdown_10s" cue plays
    And at 00:00 a "finish" cue plays
    And the workout summary persists locally

  Scenario Outline: Active timer switches presentation without changing the workout
    Given a running <mode> workout with one or more sets
    When I change the layout and rotate the iPad
    Then the same workout and set continue without a pause
    And the progress reference is <reference>
    And the running finish action is visible

    Examples:
      | mode              | reference                   |
      | AMRAP             | elapsed fraction of the set |
      | For Time capped   | elapsed fraction of the cap |
      | For Time uncapped | no progress indicator       |
      | EMOM              | elapsed fraction of interval |

  Scenario: Undo a finish across short rest
    Given a running set with 2 seconds of scheduled rest
    When I tap Finish Set and undo after 3 seconds
    Then the original set resumes with all 3 seconds counted as work
    And its logged splits and previous completed sets remain intact

  Scenario: A manual workout finish becomes final once
    Given the final set is running
    When I tap Finish Workout twice and wait 5 seconds
    Then the result uses the first accepted tap time
    And the summary and history show one workout with the same identity and logged splits

  Scenario: EMOM requires no manual logging
    Given a running EMOM with 30 second intervals
    When set elapsed reaches 45 seconds
    Then interval 2 has 15 seconds remaining
    And there is no manual round or Mark Done button

  Scenario: Default clock view persists separately from an in-workout switch
    Given Clock is the initial view for new workouts
    When I select Performance as the default clock view in Settings and relaunch the app
    Then a new workout starts in Performance
    When I switch to Clock and recover that workout after relaunch
    Then the recovered workout uses Clock
    And repeating it starts in Performance
