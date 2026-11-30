# Architecture Decision Records (ADRs)

This folder holds Architecture Decision Records (ADRs) for BetterFit.

## When to write an ADR

Create an ADR when a decision:

- changes the public API or module boundaries
- affects data models, persistence, or compatibility/migrations
- changes app/service architecture, dependencies, or infrastructure
- is hard to reverse or has meaningful trade-offs
- introduces new patterns that others should follow

If it’s a small, local refactor with no long-term impact, a normal PR description is usually enough.

## Naming

Use a monotonic numeric prefix:

- `0001-short-decision-title.md`
- `0002-another-decision.md`

Pick the next available number in this directory.

## Status

Common statuses:

- Proposed
- Accepted
- Deprecated
- Superseded by [000X-...](000X-...)

Record `date` and `status` in YAML frontmatter at the top of each ADR (see `0000-template.md`).

Don’t delete old ADRs; supersede them.

## Index

Keep a simple list below. Add new ADRs at the bottom.

- [0001: Supabase for Authentication and Data Persistence](0001-supabase-auth-and-persistence.md) – Multi-platform auth (Apple Sign In) + PostgreSQL persistence, enabling guest mode and future Android/Web expansion.
- [0002: Consolidate Exercise Templates in Swift Library](0002-exercise-templates-in-library.md) – Single source of truth for exercise templates shared across iOS and watchOS apps.
- [0003: API Mocking Strategy for Testing](0003-api-mocking-strategy.md) - Layered Swift-native mocking, with local Supabase for development, protocol abstraction for unit tests and launch arguments for UI tests.
- [0004: Package Boundaries and Command Targets](0004-package-boundaries-and-command-targets.md) - The library owns the rules, a command target owns the process, and the apps depend on the library product alone.
- [0005. Imported Workout Duration in Recommendations](0005-imported-workout-duration-in-recommendations.md) - Compare recorded training time with a user-supplied weekly target.
