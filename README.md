<div align="center">

<img src="docs/assets/readme/hero-yellow.png" width="900" alt="BetterFit. Train with direction. Strength coach for iPhone and Apple Watch.">

**Today's plan, the set you are on, and how recovered you are.**

[![Build](https://github.com/echohello-dev/betterfit/actions/workflows/build.yml/badge.svg)](https://github.com/echohello-dev/betterfit/actions/workflows/build.yml)
[![License](https://img.shields.io/github/license/echohello-dev/betterfit)](LICENSE)
[![Swift 5.9](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)](Package.swift)
[![iOS 17+](https://img.shields.io/badge/iOS-17%2B-FFD60A?labelColor=111111)](Package.swift)
[![watchOS 10+](https://img.shields.io/badge/watchOS-10%2B-FFD60A?labelColor=111111)](Package.swift)

[The app](#the-app) · [Quick start](#quick-start) · [Library](#library) · [Docs](#docs)

</div>

## The app

BetterFit opens on today's plan. The header carries the weekday, the session name, and the exercise count, planned minutes, and muscle groups. Each row shows a rigged form demo, the sets, and the target weight.

<p align="center">
  <img src="docs/assets/readme/plan.png" width="240" alt="Push Day plan with exercise demos, My gym, and a yellow Start workout button." />
  <img src="docs/assets/readme/workout.png" width="240" alt="Suggested Legs A workout with Close, Use plan, and Start workout." />
</p>

<p align="center">
  <img src="docs/assets/readme/session.png" width="240" alt="Live Back squat session with the form demo, 220.5 lb for 5 reps, and Log." />
  <img src="docs/assets/readme/body.png" width="240" alt="Body tab with 96% overall recovery and a yellow bar for each muscle group." />
</p>

<p align="center"><sub>Plan · Suggested workout · Live session · Recovery</sub></p>

<p align="center">
  <img src="docs/assets/readme/open-workout.gif" width="240" alt="From today's Push Day plan, scroll to Legs A and open the suggested workout." />
  <img src="docs/assets/readme/log-set.gif" width="240" alt="Live back squat. Logging the set starts the rest timer." />
</p>

<p align="center"><sub>Open a suggested workout · Log the set</sub></p>

1. On the plan, tap the gym name to set the location and the equipment you have.
2. Open a suggested workout. It comes up over the plan with the exercise list. **Use plan** keeps that session. **Start workout** begins it.
3. **Start workout** opens the live session: the current exercise demo, the set you are on, and **Log**.
4. Swipe an exercise row to edit its sets, swap it, or remove it.

| | |
| --- | --- |
| Plan | Weekday, session, exercise count, minutes, and muscles. Demos, sets, and target weight on every row. |
| Start | Gym and equipment, then a suggested workout. **Use plan** keeps it. **Start workout** begins it. |
| Session | The current demo, the set you are on, and **Log**. Swipe a row to edit, swap, or remove it. |
| Body | Overall recovery, and the same percentage on every muscle group. The bar sits next to the written state. |
| Watch | Sets and reps on the wrist, a rest timer, and workout reminders. |
| Library | Plans, templates, equipment swaps, recovery, and adaptation in one Swift package. |

BetterFit yellow (`#FFD60A`) with black ink is the primary action: start a workout, log a set, save a change.

## Quick start

```bash
mise install
mise run ios:open
```

In Xcode, pick the **BetterFit** scheme and an iPhone simulator.

```bash
mise run watch:open
```

```bash
mise run lint
mise run test
mise run ios:test:ui
```

Setup, auth, and TestFlight live in [the docs](docs/README.md). Contributor notes are in [CONTRIBUTING.md](CONTRIBUTING.md).

## Library

```
Apps/iOS/
  BetterFitApp/         SwiftUI host (iPhone and iPad)
  BetterFitWatchApp/    SwiftUI watchOS companion
Sources/BetterFit/      Public Swift package
```

```swift
import BetterFit

let betterFit = BetterFit()
if let workout = betterFit.getRecommendedWorkout() {
    betterFit.startWorkout(workout)
    betterFit.completeWorkout(workout)
}
```

```swift
dependencies: [
    .package(url: "https://github.com/echohello-dev/betterfit.git", from: "1.12.0")
]
```

The API surface is in [`docs/api.md`](docs/api.md). Longer samples are in [`docs/examples.md`](docs/examples.md).

## Docs

| | |
| --- | --- |
| [Local development](docs/local-development.md) | Supabase, `.env`, and the simulator |
| [Authentication](docs/auth.md) | Apple, Google, and email |
| [API](docs/api.md) | Public library surface |
| [Examples](docs/examples.md) | Templates, plans, and workouts |
| [TestFlight](docs/testflight.md) | Archive and internal beta |
| [Watch app](Apps/iOS/BetterFitWatchApp/README.md) | Wrist tracking and reminders |
| [Contributing](CONTRIBUTING.md) | How to send a change |

## License

Code committed before December 29, 2025 is MIT. Later commits are BSD 3-Clause with branding protection. Read [LICENSE](LICENSE) and [LICENSE_HISTORY](LICENSE_HISTORY) before you ship a fork.

White-label licensing: business@echohello.dev
