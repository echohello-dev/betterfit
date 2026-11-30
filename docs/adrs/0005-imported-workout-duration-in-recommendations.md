---
date: 2026-11-30
status: Proposed
---

# 0005: Imported Workout Duration in Recommendations

## Context

BetterFit can recommend a planned workout using available equipment and recent
muscle regions from its own workout history. Apple Health exports can include
activity outside BetterFit. The library already aggregates that activity by
week, but recommendation callers have no way to present it alongside a
planned workout.

## Decision

Use recorded workout duration from the previous calendar week as the first
imported signal. Duration gives callers a common unit across activities and
can be compared directly with a training-time target supplied by the user.

Add an opt-in recommendation entry point on `BetterFit`. It takes weekly
summaries from one export snapshot, a weekly target in seconds, an explicit
calendar matching the summary calendar, and an evaluation date. It uses the
existing catalogue-based recommendation, including muscle-region substitution
when requested. The result pairs the workout with an optional comparison
containing the week start, recorded seconds, target seconds and whether the
target was met. If the existing rules yield no workout, return no recommendation.
The result can help users decide whether to proceed with the planned workout.

Select the summary whose `weekStart` matches the immediately preceding
calendar week. Use calendar arithmetic so time zones and daylight saving
transitions follow the same rules as the aggregation. A finite, non-negative
`WeeklyTrainingSummary.totalDuration` meets the target at or above a finite,
positive target. A measured zero stays zero. If the matching week is absent,
the duration is missing or invalid, or the target is invalid, return the
usual recommendation without comparison data.

Keep week selection and comparison in `Sources/BetterFit`. Apps may display
the returned context. The export command continues to use the existing
reporting APIs.

## Alternatives considered

- **Sleep duration.** Daily summaries group sleep by its start date. An
  overnight signal would first need a consistent definition of which sleep
  belongs to the recommendation date.
- **Resting heart rate.** Interpreting a reading would require a personal
  baseline and enough observations to establish it.

## Consequences

- The comparison describes recorded training time. A partial export can
  undercount activity, and duplicate workouts in a snapshot can overcount it.
  The first implementation uses one snapshot and keeps the comparison advisory.
- Existing equipment and muscle-region rules continue to determine the workout
  and its exercise targets. BetterFit history still feeds those rules through
  its existing path, independently of the imported duration.
- The next slice implements the library entry point and tests the export-to-
  recommendation path, including calendar boundaries, the exact target,
  measured zero, missing duration and invalid input.
- A separate app slice can supply the user's target and show the comparison
  with its week and source, once the library API is available.

## References

- [Package boundaries](0004-package-boundaries-and-command-targets.md)
- [Weekly training summaries](../api.md#weekly-training-summary-export)
- [Workout analytics epic](https://github.com/echohello-dev/betterfit/issues/7)
- [Recommendation decision issue](https://github.com/echohello-dev/betterfit/issues/117)
