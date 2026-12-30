# Stax: Testing Guide

Start here before running, writing or reviewing tests. It records how the tests work, what has already been checked, and what to do next, so that nobody has to repeat the analysis. [`ARCHITECTURE.md`](ARCHITECTURE.md) describes the app itself, and [`CLAUDE.md`](CLAUDE.md) holds the rules for working on it.

**Status on 2026-12-30:** 202 tests, all passing, on the `test` branch.

## Read this first

- **Tests live only on the `test` branch.** `dev` never contains `StaxTests/`, this file or the `StaxTests` target. To move app fixes to `dev`, follow [Branches](CLAUDE.md#branches); do not merge `test` into `dev`. Run `git branch --show-current` before you start.
- **Keep `test` in step with `dev`.** They were merged on 2026-12-30, and the app code was identical at that point. Before testing a file, check `git diff test dev -- Stax`. If it shows differences, merge `dev` into `test` first, or you may test outdated code.
- **Do not repeat the full analysis.** Read [Coverage](#coverage) and [Next steps](#next-steps), pick an item, and update this file when you finish.

## Running the tests

`Stax/GoogleService-Info.plist` and `Stax/Support/Key.xcconfig` are git-ignored and must exist locally. A fresh clone does not build without them.

Everything, in one command:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild test -scheme Stax -destination 'platform=iOS Simulator,name=iPhone 17'
```

Faster when repeating: build once, then run two independent parts at the same time on two simulators. The first part runs the suites named in `CORE_DATA`; the second runs everything else, so a new suite is always included. Any two installed simulators work (`xcrun simctl list devices available`).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
DD="${DD:-${TMPDIR:-/tmp}/stax-tests}"
CORE_DATA=(WorkoutSessionRepositoryTests WorkoutSessionMapperTests SyncManagerTests SplashVMTests WorkoutRepositoryTests)

xcodebuild build-for-testing -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' || exit 1

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone 17' -parallel-testing-enabled NO \
  "${CORE_DATA[@]/#/-only-testing:StaxTests/}" & first=$!

xcodebuild test-without-building -scheme Stax -derivedDataPath "$DD" \
  -destination 'platform=iOS Simulator,name=iPhone Air' -parallel-testing-enabled NO \
  "${CORE_DATA[@]/#/-skip-testing:StaxTests/}" & second=$!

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

The target is organized by layer. Put a new suite in the folder of the type it tests:

| Folder | Contents |
| --- | --- |
| `ViewModels/` | One suite per view model or closely related group. Mocks, except `SplashVMTests`, which also uses in-memory Core Data. |
| `Services/` | `SyncManagerTests` (in-memory Core Data) and `TimerServiceTests` |
| `Repositories/` | Session, history, template and mapper suites with in-memory Core Data. `ModelMigrationTests` opens an on-disk store written by an older model version; extend it when adding a version. |
| `Logic/` | Calculators, formatters and the set-completion rules. No mocks. |
| `Mocks/` | Mocks that record calls and can be told to fail |
| `Support/` | Shared helpers |

Shared helpers:

- `Support/DomainFixtures.swift`: `Fixture.workout(...)`, `.exercise(...)`, `.set(...)`, `.definition(...)` and `TestError`.
- `Support/XCTestCase+WaitUntil.swift`: `waitUntil { ... }`.
- `Support/CallLog.swift`: shared by several mocks when a test checks the order of calls across services.
- `Support/TestCoreData.swift`: `makeContext()` returns an empty in-memory store. It must use `PersistenceController.sharedModel`; loading a second copy of the model fills the log with Core Data errors.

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

Measured on 2026-12-30, before the account, profile, settings, exercise list and detail suites were added: 15.9% of all app lines. Most of the rest is UI layout. The logic listed below is 85 to 100% covered.

| Area | State |
| --- | --- |
| Session, history, template and sync repositories; `SplashVM` | Covered. Save failures in `WorkoutSessionRepository` are not. |
| View models | All covered, except `WorkoutViewModel`, which is empty |
| Calculators, formatters, timers | Covered |
| Other services (see [Next steps](#next-steps)) | No tests |
| Coordinators and views | No tests |

## Already done

Do not investigate these again.

- **Stability:** the whole suite was repeated several times with no failure.
- **Tests detect defects:** when there were 110 tests, 12 deliberate bugs were planted in a copy of the app, and each made at least one test fail.
- **Fixed, with regression tests:**
  - Whole hours were shown as `00s`.
  - Previous values stayed outdated in the next session, because the cache was never cleared.
  - Incomplete past sets were shown as `0kg x 0`. Only completed sets are used now, so if a middle set was skipped, later ones move up one position.
  - Saving an edited workout without touching the description erased it.
  - Discarding an edited workout on the summary screen deleted it, and cancelling an edit kept the changes.
  - A workout without a completed set could be finished and saved.
  - More than 32,767 reps crashed the app. The value is now limited to that maximum.
  - Change Password stayed disabled when the current password was typed last.
  - Edit Profile sent untrimmed text to Firestore.
  - A workout whose upload failed was never tried again and was lost on logout.
  - Apple Health recorded sessions one duration too early. Replacing the entry after an edit was checked once against real HealthKit in the simulator; no test covers it.
  - Turning Apple Health on in Settings was never stored.
  - Changing the email replaced the stored address before the user confirmed the new one.
  - Editing a workout showed "-" instead of previous values.
  - Closing the app in the middle of an edit kept the unfinished changes.
- **Restored:** the 7 mapper tests, which commit `907a255` had deleted without mentioning it.
- **Merged `dev` into `test`:** app code was taken from `dev`, because every app change on `test` already existed there in the same or a newer form.

## Next steps

The view models are done. Services come next. Many of them talk to Firebase, HealthKit or ImageKit, so test the logic around those SDKs, never the network.

1. **`UserDataWipeService`:** which keys are wiped, the pending flag, and a failing store reset. Pass its own `UserDefaults` suite and a mock `PersistenceControllerProtocol`.
2. **`DataSeeder` and `ExerciseRepository`:** seeds only an empty catalogue, stable IDs, name search. `seedURL` is ignored today, so use the bundled file.
3. **`WorkoutTextShareService`, `AppPreferencesService`, `UserManager`, `KeychainHelper`:** small and quick. Give `KeychainHelper` its own service name.
4. **`FirebaseSyncService`, `UserService`, `AuthService`, `HealthKitService`, `ImageKitService`:** they create their SDK objects themselves, so they need a small injection point first. Agree on that design with the owner.
5. **Known defects** listed in `ARCHITECTURE.md`. Agree with the owner which to fix, and start each one with a failing test.

Do not write tests that lock in a known defect as if it were correct.

## Keeping this file useful

Update it in the same change when you add a suite, finish a step, or learn something the next person would otherwise have to rediscover. Remove finished steps. Leave out test logs and anything the code already makes obvious.
