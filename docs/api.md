# BetterFit API Reference

Looking to run the iOS app on Simulator? Start here: [README.md](README.md).

## Core Class

### `BetterFit`

The main entry point for the BetterFit library.

```swift
public class BetterFit
```

#### Properties

- `planManager: PlanManager` - Manages training plans
- `templateManager: TemplateManager` - Manages workout templates
- `equipmentSwapManager: EquipmentSwapManager` - Handles equipment swaps
- `bodyMapManager: BodyMapManager` - Tracks recovery status
- `socialManager: SocialManager` - Manages social features
- `notificationManager: SmartNotificationManager` - Handles notifications
- `autoTrackingService: AutoTrackingService` - Processes Watch sensor data
- `aiAdaptationService: AIAdaptationService` - AI-powered plan adaptation
- `imageService: EquipmentImageService` - Equipment image management

#### Methods

##### `startWorkout(_:)`
```swift
public func startWorkout(_ workout: Workout)
```
Starts a workout and enables auto-tracking.

##### `completeWorkout(_:)`
```swift
@discardableResult
public func completeWorkout(
    _ workout: Workout, saveToHealthKit: Bool = true, workoutDraftScope: String? = nil
) -> Bool
```
Completes a workout, updating history, recovery, streaks, and AI analysis.

##### `getWorkoutHistory() -> [Workout]`
```swift
public func getWorkoutHistory() -> [Workout]
```
Returns all completed workouts.

##### `getRecommendedWorkout() -> Workout?`
```swift
public func getRecommendedWorkout() -> Workout?
```
Creates the first planned workout using generated equipment alternatives.

##### `getRecommendedWorkout(from:) -> Workout?`
```swift
public func getRecommendedWorkout(from catalogue: [Exercise]) -> Workout?
```
Creates the first scheduled template in the active plan's current week. For each
entry requiring unavailable equipment, uses the first eligible catalogue exercise
with available alternative equipment and the same non-empty set of muscle groups.
Repeated entries are swapped individually. Catalogue order determines preference;
recovery does not rank the results. Supply exercises appropriate for the workout,
as matching muscles alone does not establish movement equivalence.

The result preserves catalogue exercise IDs and metadata, template identity,
workout order and target sets. Stored plans and templates stay unchanged. Entries
without an eligible alternative retain their original exercise, which may still
require unavailable equipment. Returns nil if the first scheduled template cannot
be resolved. The no-argument overload continues to use generated alternatives.

##### `getRecommendedWorkout(from:avoidingRegionsTrainedSince:asOf:) -> Workout?`
```swift
public func getRecommendedWorkout(
    from catalogue: [Exercise],
    avoidingRegionsTrainedSince cutoff: Date,
    asOf date: Date = Date()
) -> Workout?
```
Opt in to recovery adaptation using the facade's workout history. First applies
the existing catalogue equipment swaps, then replaces entries targeting any body
region trained between `cutoff` and `date`, inclusive. Muscle groups use the body
map's regions, so training biceps also avoids triceps and forearms in the arms
region. Future workouts and workouts older than the cutoff are ignored.

The caller chooses the cutoff for the last N days. This window defines which
regions to avoid; the method does not select a rest duration or consult the live
body map's fatigue score. History is read from the current in-memory snapshot,
including persisted workouts after startup loading has completed.

Each affected entry uses the first catalogue exercise with non-empty muscle
groups, available equipment and no avoided region. Entries without a match stay
unchanged and are never dropped. No history or an inverted window leaves the
equipment-adjusted workout unchanged. Unaffected entries, order, targets, stored
plans, templates, history and recovery data are preserved. Existing recommendation
overloads retain their behaviour, including nil for an unresolved first template.

Supply a catalogue suitable for substitution across muscle regions. Catalogue
order determines preference; this method does not establish movement equivalence
or adjust sets, repetitions or loads for a different exercise. No app UI uses
this opt-in overload yet.

##### Workout recommendation with a weekly duration comparison

Pass one export's weekly summaries and the same calendar to compare the
previous calendar week's recorded workout duration with a target in seconds.

```swift
let recommendation = betterFit.getRecommendedWorkout(
    from: exerciseCatalogue,
    weeklySummaries: export.weeklyTrainingSummaries(calendar: calendar),
    weeklyTargetSeconds: weeklyTargetSeconds,
    calendar: calendar,
    asOf: date
)
```

`WorkoutRecommendation` contains the catalogue-based `workout` and optional
`trainingDuration` comparison. Pass `avoidingRegionsTrainedSince:` to apply
the existing recovery substitution using the same evaluation date.
The comparison exposes `weekStart`, `recordedSeconds`, `targetSeconds` and
`metTarget`, which is true at or above the target. A measured zero is
included. A missing week, missing or invalid duration, or non-positive or
non-finite target omits the comparison. If there is no recommended workout,
the method returns nil.

##### `processMotionData(_:) -> TrackingEvent?`
```swift
public func processMotionData(_ data: MotionData) -> TrackingEvent?
```
Processes Apple Watch motion data for auto-tracking.

##### `getTrackingStatus() -> TrackingStatus`
```swift
public func getTrackingStatus() -> TrackingStatus
```
Returns the current auto-tracking status.

## Models

### Apple Health exports

`HealthExportParser.parseExport(data:)` and `parseExport(xml:)` return a
`HealthExport` containing `workouts`, `records`, and `activitySummaries`.
The parser uses Foundation and does not require HealthKit or UI frameworks.

Each `HealthActivitySummary` preserves the exported `dateComponents` day
string (`yyyy-MM-dd`), active energy and goal with their original unit,
exercise time and goal in minutes, and stand hours and goal. Missing or
invalid numeric attributes are nil; measured zero remains zero.
`activeEnergyKilocalories` and `activeEnergyGoalKilocalories` convert kcal,
kJ, and J to kilocalories, returning nil for missing or unsupported units.

Activity summaries remain separate from `dailySummaries(calendar:)`, which
aggregates records. Adding the two energy totals would count the same
activity twice. Older encoded exports without `activitySummaries` decode
with an empty collection.

`[HealthActivitySummary]` supports `csvString()`, `jsonData()`, `writeCSV(to:)`
and `writeJSON(to:)`. Exports preserve array order and duplicate days. CSV
columns are `date`, `active_energy_kcal`, `active_energy_goal_kcal`,
`exercise_minutes`, `exercise_goal_minutes`, `stand_hours` and `stand_goal_hours`.
The date stays as the exported calendar day, without time zone conversion.
Missing values and energy with unsupported units are empty CSV fields;
measured zero remains zero. Text containing commas, quotes or line breaks is
quoted, with embedded quotes doubled. Empty CSV exports contain the header
and a newline.

JSON retains the original energy values and unit, uses sorted keys and
omits missing fields. Decode it with a standard `JSONDecoder` to restore the
same summaries. Empty JSON exports contain an empty array. `jsonData()` throws
on encoding errors, including non-finite numbers. File writers atomically
create or replace their destination and propagate encoding or file errors;
the parent directory must already exist.

```swift
let export = try HealthExportParser.parseExport(data: xmlData)
try export.activitySummaries.writeCSV(to: csvURL)
try export.activitySummaries.writeJSON(to: jsonURL)
let restored = try JSONDecoder().decode(
    [HealthActivitySummary].self, from: export.activitySummaries.jsonData())
```

### Apple Health workout summary exports

`HealthExportParser.parseWorkouts(xml:)` and `parseWorkouts(data:)` return
`[ParsedWorkout]`. This array supports `csvString()`, `jsonData()`,
`writeCSV(to:)` and `writeJSON(to:)` for per-workout summaries.

Both formats keep input order and include undated workouts. They use the existing
summary properties, which prefer supported child statistics and fall back to
workout totals for active energy and distance. Missing metrics become CSV blanks
or omitted JSON fields, while measured zero remains zero. Dates use UTC ISO 8601.
CSV text containing commas, quotes or line breaks is quoted and escaped.

Negative or non-finite durations supplied directly through `ParsedWorkout`
are treated as missing by the per-workout exports and weekly aggregation.

When a workout contains repeated statistics of the same type, each summary metric
uses the first usable value in export order. Entries with unsupported units,
missing or rejected numeric fields, or overflowing distance conversions do not
hide later usable entries. Heart-rate average, minimum and maximum are selected
independently. Values are not added across duplicate statistics. Distance still
prefers walking/running statistics, then cycling statistics, then the workout
total. Raw `statistics` and `statistic(for:)` retain their original order and
values; the latter returns the first matching entry even if unusable in summaries.

Workout duration and distance unit conversions that overflow to infinity are
treated as missing. Child distance statistics retain their raw finite values and
units, while `sumMetres` returns nil on overflow. Distance summaries then fall
back to a supported cycling statistic or workout total as usual. Measured zero
and large values that remain finite after conversion are preserved.

| CSV column | JSON key | Unit or meaning |
| --- | --- | --- |
| `activity_type` | `activityType` | Raw workout activity type |
| `source_name` | `sourceName` | Exported source name |
| `start_date` | `startDate` | Workout start |
| `end_date` | `endDate` | Workout end |
| `duration_seconds` | `durationSeconds` | Seconds |
| `active_energy_kcal` | `activeEnergyKilocalories` | Kilocalories |
| `basal_energy_kcal` | `basalEnergyKilocalories` | Kilocalories |
| `distance_metres` | `distanceMetres` | Metres |
| `average_heart_rate_bpm` | `averageHeartRateBPM` | Beats per minute |
| `minimum_heart_rate_bpm` | `minimumHeartRateBPM` | Beats per minute |
| `maximum_heart_rate_bpm` | `maximumHeartRateBPM` | Beats per minute |
| `step_count` | `stepCount` | Steps |

JSON is a pretty printed array with sorted keys. These exports contain normalised
summaries; use `JSONEncoder` on `[ParsedWorkout]` directly to retain raw child
statistics and full source metadata. File writers replace files atomically and
propagate encoding and file-system errors. Parent directories must already exist.

```swift
let workouts = try HealthExportParser.parseWorkouts(data: exportData)
let csv = workouts.csvString()
let json = try workouts.jsonData()
try workouts.writeCSV(to: directory.appendingPathComponent("workouts.csv"))
try workouts.writeJSON(to: directory.appendingPathComponent("workouts.json"))
```

### `Exercise`

Represents a single exercise.

```swift
public struct Exercise: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `name: String`
- `equipmentRequired: Equipment`
- `muscleGroups: [MuscleGroup]`
- `imageURL: String?`

### `Equipment`

Equipment types for exercises.

```swift
public enum Equipment: String, Codable, CaseIterable
```

#### Cases
- `barbell`, `dumbbell`, `kettlebell`, `machine`, `cable`, `bodyweight`, `bands`, `other`

#### Methods
- `alternatives() -> [Equipment]` - Returns alternative equipment options

### `MuscleGroup`

Muscle groups targeted by exercises.

```swift
public enum MuscleGroup: String, Codable, CaseIterable
```

#### Cases
- `chest`, `back`, `shoulders`, `biceps`, `triceps`, `forearms`
- `abs`, `obliques`, `quads`, `hamstrings`, `glutes`, `calves`, `traps`, `lats`

#### Properties
- `bodyMapRegion: String` - Body map region for recovery tracking

### `ExerciseSet`

Represents a single set in an exercise.

```swift
public struct ExerciseSet: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `reps: Int`
- `weight: Double?`
- `isCompleted: Bool`
- `timestamp: Date?`
- `autoTracked: Bool`

### `Workout`

Represents a workout session.

```swift
public struct Workout: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `name: String`
- `exercises: [WorkoutExercise]`
- `date: Date`
- `duration: TimeInterval?`
- `isCompleted: Bool`
- `templateId: UUID?`

### Unfinished workout checkpoints

`WorkoutDraft` stores an unfinished `Workout`, exercise/set cursor and optional
rest deadline. `WorkoutDraftStore(directory:scope:)` atomically saves and loads
one checkpoint per scope, independently of completed history. Callers must use
distinct scopes for accounts, guests, demo mode and tests. The stored scope is
checked again on load; filenames alone do not establish ownership.
`ownerScope(isGuest:userID:usesLocalPersistence:)` rejects sign-in and sign-out
transitions where the selected identity does not yet match its persistence type.

`save(_:)` rejects completed workouts and invalid set values without replacing
the previous checkpoint. `load(completedWorkoutIDs:)` removes and returns nil
for a checkpoint whose workout is already saved as completed. `clear()` removes
only that scope's checkpoint and is safe to repeat. Storage and decoding errors
are thrown to the caller. The iOS host checkpoints confirmed edits/logged sets
and offers Resume after relaunch; raw text still being typed is not checkpointed.
Finishing uses `BetterFit.completeWorkout(_:)` as the single staging gate. A false
result keeps the active session and checkpoint for retry; the host clears the
checkpoint and announces completion only after a true result.
Restoration checks synchronous completed history, including locally staged cloud
workouts, before remote access, then unions those IDs with remote completions.
An offline relaunch can therefore remove a staged completion's leftover draft
without querying the server or offering the completed workout again.

`loadForRestoration(localCompletedWorkoutIDs:allowOfflineResume:fetchHistory:)`
validates the local checkpoint and completion evidence before accessing history,
and rechecks local evidence and task cancellation afterwards. Cloud callers may
opt into resume on recognised connectivity failures only. Local corruption,
authentication failures, server errors and cancellation remain errors.

The iOS host passes `workoutDraftScope` to `completeWorkout` when a checkpoint
exists. Cloud staging records carry that scope until upload or checkpoint
cleanup. Successful upload retains only a scoped UUID marker before removing
staging, protecting the interval before checkpoint cleanup without retaining
another workout payload. After removing the checkpoint, callers acknowledge it
with `acknowledgeWorkoutDraftCleared(for:draftScope:)`. This clears the marker
and disables protection on still-pending records so later upload cannot recreate
it. An absent checkpoint is also acknowledged after account validation.

### `WorkoutTemplate`

Reusable workout template.

```swift
public struct WorkoutTemplate: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `name: String`
- `description: String?`
- `exercises: [TemplateExercise]`
- `tags: [String]`
- `createdDate: Date`
- `lastUsedDate: Date?`

#### Methods
- `createWorkout() -> Workout` - Converts template to a workout

### `TrainingPlan`

Training plan for structured programming.

```swift
public struct TrainingPlan: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `name: String`
- `description: String?`
- `weeks: [TrainingWeek]`
- `currentWeek: Int`
- `goal: TrainingGoal`
- `createdDate: Date`
- `aiAdapted: Bool`

#### Methods
- `getCurrentWeek() -> TrainingWeek?`
- `advanceWeek()`

### `TrainingGoal`

Training goal types.

```swift
public enum TrainingGoal: String, Codable, CaseIterable
```

#### Cases
- `strength`, `hypertrophy`, `endurance`, `powerlifting`, `generalFitness`, `weightLoss`

#### Properties
- `repRange: ClosedRange<Int>` - Recommended rep range
- `restTime: TimeInterval` - Recommended rest time

### `BodyMapRecovery`

Body map for tracking recovery.

```swift
public struct BodyMapRecovery: Codable, Equatable
```

#### Properties
- `regions: [BodyRegion: RecoveryStatus]`
- `lastUpdated: Date`

#### Methods
- `recordWorkout(_:at:)` - Update each targeted body region once per recorded workout. Multiple muscles or exercises in the same region share one fatigue transition; separate recorded workouts can increase fatigue further. The date defaults to now.
- `updateRecovery(asOf:)` - Update based on time elapsed, using the supplied date or now

### `RecoveryStatus`

Recovery status for muscle groups.

```swift
public enum RecoveryStatus: String, Codable, Equatable
```

#### Cases
- `recovered`, `slightlyFatigued`, `fatigued`, `sore`

#### Properties
- `recommendedRestHours: Double`

### `UserProfile`

User profile for social features.

```swift
public struct UserProfile: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `username: String`
- `currentStreak: Int`
- `longestStreak: Int`
- `totalWorkouts: Int`
- `activeChallenges: [UUID]`

### `Challenge`

Workout challenge.

```swift
public struct Challenge: Identifiable, Codable, Equatable
```

#### Properties
- `id: UUID`
- `name: String`
- `description: String`
- `goal: ChallengeGoal`
- `startDate: Date`
- `endDate: Date`
- `participants: [UUID]`
- `progress: [UUID: Double]`

### `ChallengeGoal`

Challenge goal types.

```swift
public enum ChallengeGoal: Codable, Equatable
```

#### Cases
- `workoutCount(target: Int)`
- `totalVolume(target: Double)`
- `consecutiveDays(target: Int)`
- `specificExercise(exerciseId: UUID, target: Int)`

## Managers

### `PlanManager`

Manages training plans.

```swift
public class PlanManager
```

#### Methods
- `getActivePlan() -> TrainingPlan?`
- `setActivePlan(_:)`
- `addPlan(_:)`
- `updatePlan(_:)`
- `removePlan(_:)`
- `getAllPlans() -> [TrainingPlan]`

### `TemplateManager`

Manages workout templates.

```swift
public class TemplateManager
```

#### Methods
- `getAllTemplates() -> [WorkoutTemplate]`
- `getTemplate(id:) -> WorkoutTemplate?`
- `addTemplate(_:)`
- `updateTemplate(_:)`
- `deleteTemplate(id:)`
- `searchByTag(_:) -> [WorkoutTemplate]`
- `searchByName(_:) -> [WorkoutTemplate]`
- `getRecentTemplates(limit:) -> [WorkoutTemplate]`
- `createWorkout(from:) -> Workout?`
- `createTemplate(from:name:tags:) -> WorkoutTemplate`

### `EquipmentSwapManager`

Manages equipment swaps.

```swift
public class EquipmentSwapManager
```

#### Methods
- `setAvailableEquipment(_:)`
- `isAvailable(_:) -> Bool`
- `findAlternatives(for:) -> [Exercise]`
- `findAlternatives(for:from:) -> [Exercise]` - Select real alternatives from a supplied exercise catalogue
- `suggestSwaps(for:) -> [(original: Exercise, alternatives: [Exercise])]`
- `suggestSwaps(for:from:) -> [(original: Exercise, alternatives: [Exercise])]` - Select catalogue alternatives for a workout
- `suggestEntrySwaps(for:from:) -> [WorkoutSwapSuggestion]` - Select catalogue alternatives with workout entry IDs
- `applySwap(workout:originalExerciseId:newExercise:) -> Bool`
- `applySwap(workout:workoutExerciseId:newExercise:) -> Bool` - Replace a specific workout entry

`findAlternatives(for:from:)` returns catalogue exercises only when the original
equipment is unavailable. Candidates must use available equipment listed by
`Equipment.alternatives()` and have exactly the same non-empty set of muscle
groups. Muscle ordering and repeated groups do not affect matching. The original
exercise ID is excluded, and the first eligible entry for each candidate ID is
returned in catalogue order with its name, ID and image unchanged.

```swift
let swaps = EquipmentSwapManager(availableEquipment: [.dumbbell, .machine])
let alternatives = swaps.findAlternatives(for: barbellPress, from: exerciseCatalogue)
let suggestions = swaps.suggestSwaps(for: workout, from: exerciseCatalogue)
```

`suggestSwaps(for:from:)` applies those matching rules to every workout entry.
Suggestions follow workout order, and alternatives retain catalogue order and
metadata. Entries with available equipment or no eligible alternative are omitted.
Repeated workout entries remain separate suggestions. Neither the workout nor
its sets are changed until the caller applies a selected swap with `applySwap`.

`suggestEntrySwaps(for:from:)` returns a `WorkoutSwapSuggestion` for each eligible
entry, with `workoutExerciseId`, `original` and `alternatives`. It uses the same
catalogue matching rules and preserves workout order, including separate results
for repeated exercise definitions. Available equipment and entries without an
eligible alternative are omitted. The workout is unchanged.

Pass the suggestion's entry ID to apply a selected alternative to that occurrence.
The ID continues to target the same entry if the workout is reordered.

```swift
if let suggestion = swaps.suggestEntrySwaps(for: workout, from: exerciseCatalogue).last,
   let replacement = suggestion.alternatives.first {
    swaps.applySwap(
        workout: &workout, workoutExerciseId: suggestion.workoutExerciseId, newExercise: replacement)
}
```

Suggestions are snapshots. Regenerate them after editing a workout or changing
available equipment; applying a swap does not revalidate a suggestion.

Use `applySwap(workout:workoutExerciseId:newExercise:)` with a `WorkoutExercise.id`
to replace one occurrence of a repeated exercise. It changes only that entry's
exercise, preserving its ID, sets and notes and all other workout data. It returns
false without mutation if the entry is missing. The existing `originalExerciseId`
overload continues to replace the first entry matching an `Exercise.id`.

```swift
if let entry = workout.exercises.last,
   let replacement = swaps.findAlternatives(for: entry.exercise, from: exerciseCatalogue).first {
    swaps.applySwap(workout: &workout, workoutExerciseId: entry.id, newExercise: replacement)
}
```

Both application methods use the caller's selected exercise without validating
equipment availability or muscle matching. Choose an eligible replacement before
applying it; sets and loads are preserved without adjustment.

Muscle matching does not establish movement equivalence. Supply a catalogue
appropriate for the workout. This opt-in lookup does not change the generated
alternatives returned by `findAlternatives(for:)` or `suggestSwaps(for:)`.

### `BodyMapManager`

Manages body map recovery.

```swift
public class BodyMapManager
```

#### Methods
- `getRecoveryMap() -> BodyMapRecovery`
- `recordWorkout(_:)`
- `getRecoveryStatus(for:) -> RecoveryStatus`
- `isReadyForTraining(region:) -> Bool`
- `getRecommendedExercises(available:avoidSoreRegions:) -> [Exercise]`
- `getOverallRecoveryPercentage() -> Double`
- `reset()`

Read methods derive a current snapshot from the stored recovery baseline. Reading
the map, a region status, training readiness, recommendations or overall recovery
does not restart the recovery clock. Hourly polling produces the same status as
one read at the end of the same elapsed period, using the existing fatigue
thresholds. Returned maps are independent value snapshots.

`recordWorkout(_:)` refreshes elapsed recovery before applying fatigue and starts
a new baseline at the recording time. `reset()` discards the baseline. The
initializer accepts `now: () -> Date` for deterministic reads, recording and reset;
it defaults to the system clock.

Recovery still uses one shared timestamp for all regions. This API does not add
per-region workout timestamps or restore recovery through the facade's startup
loading. Direct `BodyMapRecovery.updateRecovery(asOf:)` calls mutate that value;
use manager reads when polling without consuming the baseline.

### `SocialManager`

Manages social features.

```swift
public class SocialManager
```

#### Methods
- `recordWorkout(date:)`
- `getCurrentStreak() -> Int`
- `getLongestStreak() -> Int`
- `getAllChallenges() -> [Challenge]`
- `getActiveChallenges() -> [Challenge]`
- `joinChallenge(_:) -> Bool`
- `leaveChallenge(_:) -> Bool`
- `createChallenge(_:)`
- `updateChallengeProgress(challengeId:userId:progress:) -> Bool`
- `getChallengeLeaderboard(challengeId:) -> [(userId: UUID, progress: Double)]`
- `checkChallengeCompletion(challengeId:userId:) -> Bool`
- `getUserProfile() -> UserProfile`
- `updateUserProfile(_:)`

### `SmartNotificationManager`

Manages smart notifications.

```swift
public class SmartNotificationManager
```

#### Methods
- `scheduleNotifications(userProfile:workoutHistory:activePlan:)`
- `getScheduledNotifications() -> [SmartNotification]`
- `cancelNotification(id:)`
- `cancelAllNotifications()`

## Services

### Health export sleep summaries

`HealthExportParser.parseExport(xml:)` reads Apple Health export XML without
requiring HealthKit. Call `dailySummaries(calendar:)` on the result to aggregate
records by their start date in the supplied calendar.

`DailyHealthSummary.sleepDuration` reports seconds asleep for legacy asleep,
unspecified, core, deep and REM categories, including their numeric HealthKit
values. Overlapping asleep intervals count once, including duplicates from
different sources. Awake, in-bed, unknown categories and incomplete or
non-positive intervals are excluded. A day without valid asleep intervals has
`nil` sleep duration, which remains an empty field in CSV and is omitted in JSON.
Apple documents the sleep categories and overlapping samples in
[HKCategoryValueSleepAnalysis](https://developer.apple.com/documentation/healthkit/hkcategoryvaluesleepanalysis).

Intervals crossing midnight remain entirely on their start day. The summary does
not prioritise sources or subtract awake samples that conflict with asleep
samples. CSV and JSON exports use the same corrected duration.

### `AutoTrackingService`

Auto-tracking service for Watch sensors.

```swift
public class AutoTrackingService
```

#### Methods
- `startTracking(workout:)`
- `stopTracking()`
- `processMotionData(_:) -> TrackingEvent?`
- `completeCurrentSet() -> ExerciseSet?`
- `nextExercise()`
- `getTrackingStatus() -> TrackingStatus`

### `MotionData`

Motion data from Watch sensors.

```swift
public struct MotionData
```

#### Properties
- `acceleration: [Double]`
- `rotation: [Double]`
- `heartRate: Double?`
- `timestamp: Date`

#### Initializer

```swift
public init(
	acceleration: [Double],
	rotation: [Double],
	heartRate: Double? = nil,
	timestamp: Date = Date()
)
```

#### Methods
- `isRepetitionDetected() -> Bool`
- `isRestPeriod() -> Bool`

### `TrackingEvent`

Tracking events from auto-tracking.

```swift
public enum TrackingEvent
```

#### Cases
- `repDetected(count: Int)`
- `setCompleted(reps: Int)`
- `exerciseCompleted`

### `TrackingStatus`

Current auto-tracking status.

```swift
public struct TrackingStatus
```

#### Properties
- `isTracking: Bool`
- `currentExercise: Int`
- `detectedReps: Int`

### `AIAdaptationService`

AI service for adaptive training.

```swift
public class AIAdaptationService
```

#### Methods
- `analyzePerformance(workouts:currentPlan:) -> [Adaptation]`
- `applyAdaptations(_:to:)`

### `Adaptation`

Training plan adaptation suggestions.

```swift
public enum Adaptation: Equatable
```

#### Cases
- `reduceVolume(percentage: Int)`
- `increaseVolume(percentage: Int)`
- `adjustIntensity(change: Int)`
- `deloadWeek`

### `EquipmentImageService`

Service for equipment images.

```swift
public class EquipmentImageService
```

#### Methods
- `getImage(for: Equipment) -> EquipmentImage?`
- `getImage(for: Exercise) -> EquipmentImage?`
- `cacheImage(_:for:)`
- `getAllImages() -> [EquipmentImage]`
- `loadCustomImage(url:for:) async throws -> EquipmentImage`
- `generateAIImage(for:style:) async throws -> EquipmentImage`

### `EquipmentImage`

Equipment image model.

```swift
public struct EquipmentImage: Identifiable, Equatable
```

#### Properties
- `id: UUID`
- `equipmentType: Equipment`
- `url: String`
- `is3D: Bool`
- `isAIGenerated: Bool`

### `ImageStyle`

Image generation styles.

```swift
public enum ImageStyle: String, CaseIterable
```

#### Cases
- `realistic3D`, `cartoon`, `schematic`, `photographic`

### `HealthExportParser`

Parses an Apple Health export (`export.xml`). Foundation only, so it runs off device and in tests.

```swift
public enum HealthExportParser
```

#### Methods
- `parseWorkouts(data:)` / `parseWorkouts(xml:)` - workouts with child statistics
- `parseRecords(data:)` / `parseRecords(xml:)` - top-level records (steps, heart rate, energy, distance, body mass, sleep)
- `parseExport(data:)` / `parseExport(xml:)` - both of the above as one `HealthExport`

Throws `HealthExportParser.ParseError.malformedXML` on malformed XML.

### `ParsedWorkout` and `WorkoutStatistics`

A workout from the export, with one `WorkoutStatistics` per quantity type nested under it. `ParsedWorkout` exposes per-workout summaries: `activeEnergyKilocalories`, `basalEnergyKilocalories`, `distanceMetres`, `averageHeartRate`, `minimumHeartRate`, `maximumHeartRate`, and `stepCount`. Statistics win over the totals written on the workout element, and unknown statistic types are kept as `.other(type)`.

The XML parser treats negative, non-finite (NaN or infinity), empty and malformed
numeric workout measurements as missing. This applies to workout duration,
energy and distance totals, and each statistic's sum, average, minimum and
maximum independently. The workout and statistic metadata remain available.
Valid zero values are retained. The derived energy, distance, heart-rate and
step summaries also skip negative and non-finite values in Swift-created or
mutated workouts. Each metric selects the first usable child measurement and,
where supported, falls back to a valid workout total. CSV and JSON summary
exports use the selected values. The stored properties still expose the
supplied data.

### `HealthRecord` and `HealthExport`

A top-level record from the export. Quantity records carry a numeric `value`. Category records, such as sleep analysis, carry `categoryValue` as a string instead. Normalised helpers: `valueKilocalories`, `valueMetres`, `valueKilograms`, and `duration` from the start and end dates. Unknown record types are kept as `.other(type)`.

`HealthExport` holds `workouts` and `records` together, with `records(of:)` to filter records by kind.

The XML parser treats negative and non-finite numeric record values as missing,
while preserving the record and its metadata. Missing, empty and malformed
numbers do not contribute to daily metrics. Non-numeric strings remain in
`categoryValue`, including named sleep stages, and numeric sleep categories
remain available. Measured zero stays zero. Invalid samples do not alter totals
or averages, or replace the latest valid resting heart rate or body mass sample.
Days with no valid measurements retain missing metrics in CSV and JSON exports.
This validation applies when parsing XML; records constructed or mutated directly
do not validate their numeric properties, and conversion or aggregation overflow
is not checked.

Record conversion helpers accept energy in kcal, cal, kJ or J, distance in m,
km or mi, and body mass in kg, g or lb, without regard to case. Omitted units
retain the defaults of kcal, metres and kilograms. Empty or unsupported units
return nil from the conversion helpers while preserving the raw value and unit.
Daily summaries skip those unsupported measurements, including a later body
mass sample with an unsupported unit. Days containing only unsupported
measurements retain missing metrics, exported as empty CSV fields and omitted
JSON properties. Measured zero remains zero.

### Weekly training summary export

`HealthExport.weeklyTrainingSummaries(calendar:)` groups workouts by their start
date into calendar weeks and returns summaries in date order. Workouts without
a start date are skipped. Pass an explicit calendar to control the time zone
and first day of the week.

`[WeeklyTrainingSummary]` supports `csvString()`, `jsonData()`, `writeCSV(to:)`
and `writeJSON(to:)`. All four methods throw on encoding or file errors. Exports
preserve array order and use ISO8601 dates. File writes atomically create or
replace the destination, whose parent directory must already exist.

CSV columns are `week_start`, `workout_count`, `duration_seconds`,
`active_energy_kcal`, `distance_metres`, `average_heart_rate`,
`maximum_heart_rate` and `activity_counts`. Heart rates are in beats per minute;
the average is the unweighted mean of per-workout averages. Missing metrics
are empty CSV fields and omitted JSON properties; measured zero stays zero.
Weekly duration, energy and distance totals that overflow are exported as
missing. The heart-rate mean is calculated without summing the readings first.
Activity counts use a JSON object with sorted keys inside a quoted CSV field,
so activity names containing commas or quotes are preserved. Empty CSV exports
contain only the header and a newline; empty JSON exports contain an empty array.

```swift
let export = try HealthExportParser.parseExport(data: xmlData)
let weeks = export.weeklyTrainingSummaries(calendar: calendar)
try weeks.writeCSV(to: csvURL)
try weeks.writeJSON(to: jsonURL)

let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
let restored = try decoder.decode([WeeklyTrainingSummary].self, from: weeks.jsonData())
```

### Training report

`HealthExport.trainingReport(weeks:calendar:)` builds a `HealthTrainingReport`
for the most recent weeks of an export. `weeks` of zero or less reports nothing.
The report keeps the weeks it covers, oldest first, and renders a readable table
through `text`.

Each row shows the week starting date, workout count, duration, active energy,
distance, average and maximum heart rate, and the activity counts for that week.
The newest week comes first. A metric that no workout carried stays blank rather
than reading as a measured zero, and the report closes with totals across the
reported weeks. The text report shows `-` when a weekly or combined duration
cannot be represented as whole seconds by the formatter or when a combined
energy or distance total overflows. Activity names drop the
`HKWorkoutActivityType` prefix that Apple Health writes.

```swift
let export = try HealthExportParser.parseExport(data: xmlData)
print(export.trainingReport(weeks: 8, calendar: calendar).text)
```

The `health-summary` command reads an export file and prints the same report,
which is the quickest way to check an export end to end.

```bash
swift run health-summary scripts/samples/health-export-sample.xml
swift run health-summary export.xml --weeks 4 --format csv
```

The command prints the text report by default, or the weekly summaries as CSV
or JSON. It exits with 1 for an unreadable file, an unparsable export or an
invalid option, and with 2 when no file is given.

What the library, the command and the apps each own is recorded in
[ADR 0004](adrs/0004-package-boundaries-and-command-targets.md).
