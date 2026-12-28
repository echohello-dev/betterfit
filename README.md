<p align="center">
  <img src="docs/assets/readme/hero-yellow.png" width="900" alt="BetterFit. Train with direction. Strength coach for iPhone and Apple Watch." />
</p>

<p align="center"><strong>A personal strength-training coach that turns performance and recovery into a clear next action.</strong></p>

<p align="center">
  <a href="#a-look-inside">Inside the app</a> ·
  <a href="#design-language">Design language</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="#run-the-apps">Run the apps</a>
</p>

---

## A look inside

BetterFit opens on today's plan. The header carries the weekday, the session name, and the exercise count, planned minutes, and muscle groups. Each row shows a rigged form demo, the sets, and the target weight.

<p align="center">
  <img src="docs/assets/readme/plan.png" width="240" alt="Push Day plan with exercise demos, My gym, and a yellow Start workout button." />
  <img src="docs/assets/readme/workout.png" width="240" alt="Suggested Legs A workout with Close, Use plan, and Start workout." />
</p>

<p align="center">
  <img src="docs/assets/readme/session.png" width="240" alt="Live Back squat session with the form demo, 220.5 lb for 5 reps, and Log." />
  <img src="docs/assets/readme/body.png" width="240" alt="Body tab with 96% overall recovery and a yellow bar for each muscle group." />
</p>

<p align="center">Today's plan, a suggested workout, the live session, and recovery.</p>

## How a workout starts

1. On the plan, tap the gym name to set the location and the equipment you have.
2. Open a suggested workout. It comes up over the plan with the exercise list. **Use plan** keeps that session. **Start workout** begins it.
3. **Start workout** opens the live session: the current exercise demo, the set you are on, and **Log**.
4. Swipe an exercise row to edit its sets, swap it, or remove it.

## Design language

BetterFit yellow (`#FFD60A`) with black ink is the primary action: start a workout, log a set, save a change. Recovery uses that same yellow plus the written state and a percentage, so the bar is never the only signal.

---

## What you can do with it

- **Decide what to train.** Recommended sessions pull from your plan, history, equipment, and recovery.
- **Run it on your wrist.** The watchOS companion ships big buttons, sets/reps on the wrist, haptics on set completion, and a rest timer that survives the screen-off state.
- **Adapt as you go.** The AI adaptation engine adjusts volume, intensity, and exercise selection based on what you actually completed.
- **See recovery, not just history.** Overall recovery and a labelled percentage for each muscle group.
- **Swap equipment on the fly.** Barbell taken? The equipment swap manager suggests equivalents from what you have available.
- **Reminders that respect you.** Personalised workout reminders with snooze, never shaming, never missable.

---

## Architecture

```
Apps/iOS/
  BetterFitApp/        # SwiftUI host app (iPhone + iPad)
  BetterFitWatchApp/   # SwiftUI watchOS companion
Sources/BetterFit/      # Public SwiftPM library
```

BetterFit ships as a Swift Package. The same `BetterFit` library powers the iOS host app, the watchOS companion, and any future embed of the coach experience.

```swift
import BetterFit

let betterFit = BetterFit(persistenceService: LocalPersistenceService())
let plan = betterFit.planManager.generatePlan(for: .hypertrophy)
betterFit.startWorkout(plan.workouts[0])
betterFit.completeWorkout(plan.workouts[0])
```

The full API surface is documented in [`docs/api.md`](docs/api.md) with usage examples in [`docs/examples.md`](docs/examples.md).

---

## Install (SwiftPM)

```swift
dependencies: [
    .package(url: "https://github.com/echohello-dev/betterfit.git", from: "1.0.0")
]
```

## Run the apps

### iOS

```bash
mise run ios:open       # XcodeGen + open in Xcode
mise run ios:build:dev   # CLI build for the iPhone simulator
```

### Apple Watch

```bash
mise run watch:open     # open the watch target
mise run watch:build
```

See [`docs/README.md`](docs/README.md) for the full setup, troubleshooting, and pipeline scripts.

## Development workflow

```bash
mise install            # install pinned tools (swift, xcodegen, swiftlint, etc.)
mise run lint           # fast style feedback
mise run test           # 95 SwiftPM tests
mise run ios:test:ui    # XCUITest on the iPhone simulator
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the contributor guide.

---

## License

BetterFit is licensed under a BSD 3-Clause License with branding protection.
You're free to use, modify, and distribute this code commercially, but must
maintain the "BetterFit" branding for deployments over 50 users.

For enterprise white-label licensing, contact: business@echohello.dev

See [LICENSE](LICENSE) for full terms.
