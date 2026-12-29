# Stax: Testing Guide

Start here before running, writing or reviewing tests. It records how the tests work, what has already been checked, and what to do next, so that nobody has to repeat the analysis. [`ARCHITECTURE.md`](ARCHITECTURE.md) describes the app itself.

**Status on 2026-12-30:** 110 tests, all passing, on the `test` branch.

## Read this first

- **Tests live on the `test` branch.** `dev` has no `StaxTests` target until `test` is merged into it. Run `git branch --show-current` before you start.
- **Keep `test` in step with `dev`.** They were merged on 2026-12-30, and the app code was identical at that point. Before testing a file, check `git diff test dev -- Stax`. If it shows differences, merge `dev` into `test` first, or you may test outdated code.
- **Do not repeat the full analysis.** Read [Coverage](#coverage) and [Next steps](#next-steps), pick an item, and update this file when you finish.

## Running the tests

`Stax/GoogleService-Info.plist` and `Stax/Support/Key.xcconfig` are git-ignored and must exist locally. A fresh clone does not build without them.

Everything, in one command:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -scheme Stax -destination 'platform=iOS Simulator,name=iPhone 17'
```

Faster when repeating: build once, then run two independent parts at the same time on two simulators. One part runs the integration suites, the other runs everything else, so new unit suites are included automatically. Add new integration suites to the `INTEGRATION` list. Any two installed simulators work (`xcrun simctl list devices available`).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
DD="${DD:-${TMPDIR:-/tmp}/stax-tests}"
INTEGRATION=(WorkoutSessionRepositoryTests WorkoutSessionMapperTests SyncManagerTests SplashVMTests WorkoutRepositoryTests)

xcodebuild build-for-testing -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' || exit 1

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO \
  "${INTEGRATION[@]/#/-only-testing:StaxTests/}" & first=$!

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone Air' -parallel-testing-enabled NO \
  "${INTEGRATION[@]/#/-skip-testing:StaxTests/}" & second=$!

wait $first; a=$?; wait $second; b=$?
echo "exit codes: $a $b"   # both must be 0
```

Useful options:

| Goal | Option |
| --- | --- |
| One test | `-only-testing:StaxTests/HomeVMTests/test_name` |
| Look for flaky tests | `-test-iterations 20` |
| Coverage | `-enableCodeCoverage YES -resultBundlePath <path>.xcresult`, then `xcrun xccov view --report <path>.xcresult` |

## How the tests are built

The tests use XCTest and run inside the real app (`TEST_HOST` is `Stax.app`). `AppDelegate`, `SceneDelegate` and the first screen therefore run too, and the app's own code shows some coverage that no test asserts.

`StaxTests/` is a file-system-synchronized group: new files join the target without editing the project file.

Integration suites (`StaxTests/IntegrationTests`, real repositories with in-memory Core Data):

| Suite | Tests | Checks |
| --- | --- | --- |
| `WorkoutSessionRepositoryTests` | 24 | Session start, cancel and finish; exercises and sets; totals; previous values |
| `WorkoutSessionMapperTests` | 7 | Totals, ordering, previous-value text, stable IDs |
| `SyncManagerTests` | 5 | Restore, no duplicates, invalid IDs, missing definitions, rollback |
| `SplashVMTests` | 6 | Launch order, retry after failure, timeout, clean-up of abandoned workouts |
| `WorkoutRepositoryTests` | 5 | Finalizing, history filter and order, deletion |

Unit suites (`StaxTests/UnitTest`, mocks or pure logic):

| Suite | Tests | Checks |
| --- | --- | --- |
| `WorkoutSessionVMTests` | 14 | Finish, cancel, filling in values, validation, rest timer rules |
| `WorkoutSummaryVMTests` | 11 | Save sequence and its failures, title rules, Apple Health switch |
| `WorkoutCalculationTests` | 10 | Muscle split, calories, weight format, chart data |
| `HomeVMTests` | 8 | List mapping, delete, share |
| `AuthVMTests` | 7 | Login and sign-up |
| `WorkoutSetCompletionResolverTests` | 5 | Which values a completed set gets |
| `TimerServiceTests` | 5 | Rest timer and workout timer |
| `TimeIntervalExtensionTests` | 3 | `formatDuration()`, including whole hours |

Shared helpers:

- `Support/DomainFixtures.swift`: `Fixture.workout(...)`, `.exercise(...)`, `.set(...)`, `.definition(...)` and `TestError`.
- `Support/XCTestCase+WaitUntil.swift`: `waitUntil { ... }`.
- `TestCoreData.makeContext()`: an empty in-memory store. It must use `PersistenceController.sharedModel`; loading a second copy of the model fills the log with Core Data errors.
- `UnitTest/MockServices` and `UnitTest/MockRepository`: mocks that record calls and can be told to fail.

Which kind to choose:

- **Pure logic** (calculators, formatters, resolvers): call it directly, no mocks.
- **View models:** inject mocks through the initializer, send to `input`, assert on `output` or on what the mock captured.
- **Repositories and sync:** use real repositories with `TestCoreData.makeContext()`. Do not mock Core Data.
- **Never call real Firebase, HealthKit or ImageKit.** Use a mock of the service protocol.

## Rules for new tests

1. **Name** tests `test_subject_condition_expectedResult`.
2. **Mark the class `@MainActor`** when it touches repositories or view models. App types are main-actor isolated by default.
3. **Create a fresh context in `setUp`** and clear it in `tearDown`. Tests must not share data.
4. **Wait for saves.** Repository saves are asynchronous (`context.perform`). Use the `waitUntil { ... }` helper, not a fixed sleep.
5. **"Nothing happened" tests need care.** An immediate check passes even if a wrong change arrives a moment later. Wait for a later, valid operation to finish, then assert that only that one had an effect.
6. **Test consecutive sessions.** `WorkoutSessionRepository` is one shared instance, so state can leak from one workout into the next. A bug of this kind was found here.
7. **For a bug fix, write the test first** and see it fail before you fix the code.
8. **Leave no traces.** Use a separate `UserDefaults` suite. `LoginVM` and `SignUpVM` write to the real simulator keychain, so `AuthVMTests` puts the old value back.
9. **Check that a new test can fail.** Break the app code briefly in a copy and see the test turn red.
10. **Seed history correctly.** A workout supplies previous values only if it is older than the current one, has `duration > 0`, and has at least one completed set. `seedWorkout` covers this.

## Coverage

Measured on 2026-12-30: 15.9% of all app lines. Most of the rest is UI layout. The logic listed below is 85 to 100% covered.

| Area | State |
| --- | --- |
| Session, history and sync repositories; `SplashVM` | Covered. Save failures in `WorkoutSessionRepository` are not. |
| View models for session, summary, home, login and sign-up | Covered |
| Calculators, formatters, timers | Covered |
| Other view models (profile, settings, account, exercise list, detail) | No tests |
| Coordinators, views, Firebase, HealthKit and ImageKit services | No tests |

## Already done

Do not investigate these again.

- **Stability:** all 110 tests ran 10 times each with no failure.
- **Tests detect defects:** 12 deliberate bugs were planted in a copy of the app, and each made at least one test fail.
- **Fixed, with regression tests:**
  - Whole hours were shown as `00s`.
  - Previous values stayed outdated in the next session, because the cache was never cleared.
  - Incomplete past sets were shown as `0kg x 0`. Only completed sets are used now, so if a middle set was skipped, later ones move up one position.
- **Restored:** the 7 mapper tests, which commit `907a255` had deleted without mentioning it.
- **Merged `dev` into `test`:** app code was taken from `dev`, because every app change on `test` already existed there in the same or a newer form.
- **Open question:** editing a workout shows `-` for previous values. No test covers this, because it is not decided whether it is intended. Ask the owner before changing it.

## Next steps

In this order:

1. **Known defects.** `ARCHITECTURE.md` lists them. Agree with the owner which to fix, and write a failing test first. The summary and session screens are the most valuable, because those defects lose data.
2. **`DeleteAccountVM` and `UserDataWipeService`:** deletion order, failures halfway, and which data is wiped.
3. **`SettingsVM`, `ProfileVM`, `EditProfileVM`** and the change email, password and name view models.
4. **`ExerciseListVM` and `WorkoutDetailVM`.**
5. **`DataSeeder`:** seeds only an empty catalogue. Its `seedURL` is ignored today, so use the bundled file.

Do not write tests that lock in a known defect as if it were correct.

## Keeping this file useful

Update it in the same change when you add a suite, finish a step, or learn something the next person would otherwise have to rediscover. Remove finished steps. Leave out test logs and anything the code already makes obvious.
