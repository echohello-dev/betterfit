---
date: 2026-11-30
status: Accepted
---

# 0004: Package Boundaries and Command Targets

## Context

The package now ships two kinds of product: the `BetterFit` library that the iOS and watchOS apps consume, and the `health-summary` command added in #105. Both live in the same package, so the boundary between them is easy to blur.

Rules that drift into the command cannot be covered by `mise run test`, because the command has no test target. Rules that drift into the app leave the library incomplete for the other app and for anyone building on the package. Without a written boundary, each new feature picks its home by habit rather than by intent.

## Decision

The library owns the rules, the command owns the process, and the apps depend on the library alone.

**1. The library product owns every rule and value type.** `Sources/BetterFit` holds the models, the feature managers and the services, including the Apple Health export parser and the training report. The report builds its own text, CSV and JSON output, so every consumer renders the same values the same way. The library imports Foundation, Supabase, PostgREST and FoundationXML only, which keeps it independent of UI frameworks and usable from the iOS app, the watchOS app and a command.

**2. A command target owns argument handling, file access and process exit codes.** `Sources/HealthSummaryCLI` parses `--weeks`, `--format` and `--help`, reads the export file from disk, and exits 0 on success, 1 on a failure and 2 when no file is given. Every value it prints comes from the library. The command decides nothing that a test would need to cover.

**3. The iOS and watchOS apps depend on the library product and nothing else from the package.** `BetterFitApp` and `BetterFitWatch` each declare one package dependency, the `BetterFit` product. No app links a command target, and no app source imports `HealthSummaryCLI`.

**4. A new command target does not change what the apps link.** Adding a command adds an executable product to the package. The apps' dependency list is unchanged, so a new command cannot alter app behaviour, app build settings or app size beyond the shared library.

Guardrails for future work:

- Put the rule in the library and the shell in the command.
- Cover new behaviour with tests in `Tests/BetterFitTests`. The command target needs no test target of its own while it holds no rules.
- Keep UI frameworks out of the library. A rule that needs SwiftUI belongs in the app.
- Do not import a command target from an app, and do not put app code in the library.

`mise run check:boundaries` checks the resolved XcodeGen app dependencies, app
imports of executable targets from the SwiftPM manifest, and UI framework imports
in the library. It requires XcodeGen and Swift, runs in the iOS CI job on every PR,
and does not generate an Xcode project or resolve package dependencies. Fixture
tests for the check run with `mise run test`.

## Alternatives considered

**Keep the report rules in the command.** Rejected. The rules would leave the library, the iOS app could not reuse the report, and the behaviour would sit outside the test suite.

**Give the command its own test target.** Rejected for now. The command holds no rules, so the library tests already cover the behaviour. Worth revisiting if a command grows logic worth testing.

**Split the package into separate packages for the library, the command and the apps.** Rejected. Publishing and versioning several packages costs more than it saves at this size, and the local package reference already keeps the apps building from the same source.

## Consequences

Positive outcomes:

- One place holds the rules, so the iOS app, the watchOS app and the command cannot drift apart.
- The library stays testable and free of UI frameworks.
- A new command is cheap, because it adds a product without touching either app.

Negative trade-offs:

- The library's public surface grows to serve the command as well as the apps.
- A fault in the command shell itself is only caught by running the binary, not by `mise run test`.

Known gaps:

- The iOS app imports the Supabase `Auth` module directly to read the signed-in user, because `AuthService.user` is typed as `Any?`. That leaks an external module past the library and is tracked as a follow-up slice.

## References

- PR: https://github.com/echohello-dev/betterfit/pull/112
- Issue: https://github.com/echohello-dev/betterfit/issues/107
- Related ADR: [0002: Consolidate Exercise Templates in Swift Library](0002-exercise-templates-in-library.md)
- Related docs: [API Reference](../api.md), [Package boundaries issue](https://github.com/echohello-dev/betterfit/issues/3)
