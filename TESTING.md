# Stax: Testing Guide

Start here before running, writing or reviewing tests. It records how the tests work, what has already been checked, and what to do next, so that nobody has to repeat the analysis. `ARCHITECTURE.md` (on `dev`) describes the app itself.

**Status on 2026-12-30:** 37 tests, all passing, on the `test` branch.

## Read this first

- **Tests exist only on the `test` branch.** `dev` has no `StaxTests` target. Run `git branch --show-current` before you start.
- **`test` is behind `dev`.** Some app code differs a lot, notably `SyncManager`, `SplashVM` and `FirebaseSyncService`. Compare with `git diff test dev -- <file>` before analysing or testing a file, or you may be working on outdated code.
- **Do not repeat the full analysis.** Read [Coverage](#coverage) and [Next steps](#next-steps), pick an item, and update this file when you finish.

## Running the tests

`Stax/GoogleService-Info.plist` and `Stax/Support/Key.xcconfig` are git-ignored and must exist locally. A fresh clone does not build without them.

Everything, in one command:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -scheme Stax -destination 'platform=iOS Simulator,name=iPhone 17'
```

Faster when repeating: build once, then run two independent parts at the same time on two simulators. Any two installed simulators work (`xcrun simctl list devices available`).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
DD="${DD:-${TMPDIR:-/tmp}/stax-tests}"

xcodebuild build-for-testing -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' || exit 1

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO \
  -only-testing:StaxTests/WorkoutSessionRepositoryTests & first=$!

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone Air' -parallel-testing-enabled NO \
  -skip-testing:StaxTests/WorkoutSessionRepositoryTests & second=$!

wait $first; a=$?; wait $second; b=$?
echo "exit codes: $a $b"   # both must be 0
```

Useful options:

| Goal | Option |
| --- | --- |
| One test | `-only-testing:StaxTests/HomeVMTests/test_name` |
| Look for flaky tests | `-test-iterations 20` |
| Coverage | `-enableCodeCoverage YES -resultBundlePath <path>.xcresult`, then `xcrun xccov view --report <path>.xcresult` |

**Expected noise:** the log is full of `Failed to find a unique match for an NSEntityDescription`. These are not failures. The app and `TestCoreData` each load the Core Data model, so two copies exist. See [Next steps](#next-steps).

## How the tests are built

The tests use XCTest and run inside the real app (`TEST_HOST` is `Stax.app`). `AppDelegate`, `SceneDelegate` and the first screen therefore run too, and the app's own code shows some coverage that no test asserts.

`StaxTests/` is a file-system-synchronized group: new files join the target without editing the project file.

| Suite | Tests | Kind | Checks |
| --- | --- | --- | --- |
| `WorkoutSessionRepositoryTests` | 24 | Integration, in-memory Core Data | Session start, cancel and finish; adding, deleting, replacing and ordering exercises and sets; totals; previous values |
| `WorkoutSessionMapperTests` | 7 | In-memory Core Data | Totals, ordering, previous-value text, stable IDs |
| `HomeVMTests` | 3 | Unit, mocks | Delete and share |
| `TimeIntervalExtensionTests` | 3 | Unit | `formatDuration()`, including whole hours |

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
8. **Seed history correctly.** A workout supplies previous values only if it is older than the current one, has `duration > 0`, and has at least one completed set. `seedWorkout` covers this.

## Coverage

Measured on 2026-12-29 at commit `907a255`, before the 12 newest tests: 6.2% of app lines, UI included. Use it to find gaps, not as a target.

| Area | State |
| --- | --- |
| `WorkoutSessionRepository`, `WorkoutSessionMapper` | Good, about 94%. Save failures are not tested. |
| `HomeVM` | Partial. List mapping, `viewDidLoad` and cloud deletion are not asserted. |
| `formatDuration()` | Covered |
| Everything else | No tests |

## Already done

Do not investigate these again.

- **Stability:** the original 25 tests ran 20 times each with no failure.
- **Fixed, with regression tests:**
  - Whole hours were shown as `00s`.
  - Previous values stayed outdated in the next session, because the cache was never cleared.
  - Incomplete past sets were shown as `0kg x 0`. Only completed sets are used now, so if a middle set was skipped, later ones move up one position.
- **Restored:** the 7 mapper tests, which commit `907a255` had deleted without mentioning it.
- **Open question:** editing a workout shows `-` for previous values. No test covers this, because it is not decided whether it is intended. Ask the owner before changing it.

## Next steps

In this order:

1. **Bring `test` up to date with `dev`.** Expect conflicts in about a dozen files, including `project.pbxproj`, `HomeVM`, `SplashVM` and `FirebaseSyncService`.
   - For app code, start from the `dev` version and check whether `test` has anything worth keeping.
   - In `project.pbxproj`, keep both the `StaxTests` target and the changes from `dev`.
   - In `MockFirebaseSyncService`, `fetchInitialWorkoutsFromCloud()` must return `CloudFetchResult`.
   - Afterwards, update the test note in `ARCHITECTURE.md`, which says `dev` has no test target.
2. **Improve the existing tests.**
   - Load the model in `TestCoreData` from `PersistenceController.sharedModel`. This should remove the log noise; not tried yet.
   - Apply rule 5 to `test_addExercise_unknownID_doesNothing`.
   - Make `MockFirebaseSyncService` record calls, and assert the cloud deletion in `HomeVMTests`.
3. **Pure logic, quick to write:** `WorkoutSetCompletionResolver`, `MuscleSplitCalculation`, `MonthlyChartCalculator`, `WorkoutCalorieCalculator`, `formatWeight()`.
4. **`WorkoutSessionVM`:** finishing, filling in previous values, validation errors, and rest timer start and stop. Needs mocks for the session service and both timers.
5. **`SyncManager` and `SplashVM`, only after step 1:** restore, invalid IDs, missing exercise definitions, rollback, timeout, and when `isSeededFromFirebase` is set. Inject a separate `UserDefaults` suite and a short `cloudFetchTimeout`.
6. **`WorkoutRepository.finalizeWorkout`** and the summary save sequence.
7. **Login and sign-up view models.**

`ARCHITECTURE.md` lists known app defects. Each one that gets fixed should get a regression test.

## Keeping this file useful

Update it in the same change when you add a suite, finish a step, or learn something the next person would otherwise have to rediscover. Remove finished steps. Leave out test logs and anything the code already makes obvious.
