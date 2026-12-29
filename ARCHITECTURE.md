# Stax: Application Guide

The source of truth for what Stax is and how it works. It is written for coding agents and developers who are new to the project. Read it before changing code. `README.md` is the public introduction; this file is the internal one.

## Documentation rules

- **Every Markdown file in this repository is written in English**, whatever language the conversation or request is in.
- When a change alters behaviour described here (a flow, the data model, a service, setup), update this file in the same change.
- Describe what the code does today. Put defects in [Known issues](#known-issues) and remove them once fixed.
- If this file and the code disagree, trust the code and fix this file.
- Never write keys, tokens or other secret values here.

## Changes that need the owner's permission

**Do not change Xcode project settings without the owner's explicit permission.** Explain what you want to change and why, then wait for approval. This applies even when the change looks small or is needed to make a build or merge work.

It covers everything in `Stax.xcodeproj` and similar configuration, including:

- iOS deployment targets, supported devices, and other build settings
- Signing, development team, bundle identifiers, capabilities and entitlements
- Targets, schemes and Swift package dependencies
- `Info.plist` and `.xcconfig` files

**Do not push.** The owner reviews the code and pushes it.

## Branches

| Branch | Contains |
| --- | --- |
| `test` | The app plus everything for testing |
| `dev` | The app only |
| `main` | Released from `dev` through pull requests |

**Never bring test files to `dev`.** These stay on `test`:

- `StaxTests/`
- `TESTING.md`
- The `StaxTests` target in `Stax.xcodeproj/project.pbxproj`

**From `test` to `dev`: do not use `git merge` or a plain `git cherry-pick`.** Both carry the test files along. Deleting them from `dev` after a merge is not a fix either, because the next merge of `dev` into `test` would delete them there too. Copy only the app part of each commit and keep its message:

```bash
git switch dev
# for each commit <c> on test that is not on dev yet, oldest first
git diff --binary <c>^ <c> -- Stax ARCHITECTURE.md | git apply --index
git commit -C <c>
```

Skip commits that change nothing in those paths. Then check that each of these prints nothing:

```bash
git diff --stat dev test -- Stax ARCHITECTURE.md
git ls-tree -r --name-only dev | grep -E '^(StaxTests/|TESTING.md)'
git grep -c StaxTests dev -- Stax.xcodeproj
```

If a commit on `test` also changes the project file for the app itself, ask the owner how to bring that part over.

**From `dev` to `test`:** a normal `git merge dev` is correct.

## Engineering principles

**Keep the existing structure.** New code follows the architecture, folder layout, naming and style already used here (MVVM-C, module factories, `Input`/`Output` view models, protocol-based injection). Read a similar feature first and copy its shape. Do not introduce a new pattern or reorganize code without the owner's agreement.

**Design**

- **Separation of concerns:** views lay out, view controllers bind, view models decide, coordinators navigate, services and repositories do the work. Put code in the layer that owns the responsibility.
- **SOLID**, in practice:
  - *Single responsibility:* one reason to change per type.
  - *Open/closed:* extend through a new conforming type rather than growing `switch` and flag parameters.
  - *Liskov:* every implementation of a protocol, mocks included, honours the same contract.
  - *Interface segregation:* small protocols that contain only what their callers use.
  - *Dependency inversion:* depend on protocols received through the initializer, not on concrete services or singletons.
- **DRY, KISS, YAGNI:** reuse what exists, choose the simplest solution that works, and add nothing for needs that do not exist yet.

**Fixing a bug**

1. Write a test that reproduces it and see it fail. `TESTING.md` on the `test` branch explains how.
2. Find the root cause, meaning why the wrong value or state appears, not only where it shows.
3. Fix it there, in the existing code, with the smallest change that is correct.
4. Do not work around it with a new file, a new layer or extra code on top. Create a file only when a genuinely new responsibility needs one.
5. Run the whole test suite, and keep the new test.

## Commit messages

Follow the style of the existing history. Look at it before you commit: `git log --no-merges --oneline -30`.

```
type(scope): short description
```

- **Type:** `feat`, `fix`, `refactor`, `test`, `docs` or `chore`.
- **Scope:** the feature or area in kebab-case, such as `workout-session`, `home`, `profile`, `rest-timer` or `core-data`. Reuse a scope from the history when one fits.
- **Description:** English, starts with a lowercase imperative verb (`add`, `show`, `prevent`), no full stop. Say what changes, not which files.
- One logical change per commit. Add a body only when the reason is not clear from the subject.

Examples from this repository:

```
fix(workout-session): calculate set order before insertion
feat(rest-timer): add state-driven rest timer service
refactor(core-data): enforce entity identity
test(workout-session): add repository integration tests
```

## What Stax is

Stax is a native iPhone app for logging strength workouts. A user signs in, starts an empty workout, adds exercises from a built-in catalogue, records weight and reps per set, and saves the session. They can then browse, edit, share and delete past workouts, and see totals and charts.

- Workouts live on the device in Core Data. Firestore holds a per-user copy that is used to restore them after signing in.
- An account is required. There is no guest mode.
- The UI is always dark and iPhone-only.

| Area | Technology |
| --- | --- |
| Language and UI | Swift 5 language mode, programmatic UIKit with SnapKit; SwiftUI with Swift Charts for the charts |
| Reactive layer | Combine, with async/await for newer service code |
| Local storage | Core Data |
| Backend | Firebase Auth and Cloud Firestore |
| Images | ImageKit for uploads, Kingfisher for loading and caching |
| Other | HealthKit, Lottie (splash animation) |

## Setup and build

- Project: `Stax.xcodeproj`, scheme `Stax`. Dependencies come from Swift Package Manager.
- The `Stax` target's deployment target is iOS 26.6. The project-level value is 26.0, and the target overrides it.
- `Stax/` is a file-system-synchronized group, so new files in it join the target without editing the project file.
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`: types are main-actor isolated unless marked `nonisolated`. Domain models and diffable-data-source items are `nonisolated` and `Sendable` for this reason.

Two git-ignored files must exist locally:

| File | Purpose |
| --- | --- |
| `Stax/GoogleService-Info.plist` | Firebase configuration |
| `Stax/Support/Key.xcconfig` | Defines `IMAGEKIT_PUBLIC_KEY` and `IMAGEKIT_PUBLIC_URL`, read through `Info.plist` by `Secrets.swift` |

Command-line build:

```bash
xcodebuild build -project Stax.xcodeproj -scheme Stax \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

If `xcodebuild` reports that it needs Xcode, prefix the command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

**Tests:** they exist only on the `test` branch, together with `TESTING.md`, which explains how to run and write them. See [Branches](#branches).

## Repository layout

```
Stax/
├── Application/   App entry, root coordinator, DI container, Core Data stack
├── Common/        Coordinator protocol, errors, UserDefaults keys, exercise seeding
├── Core/
│   ├── Data/      Core Data model, repositories, presentation structs
│   ├── Domain/    Plain Codable structs used outside the data layer
│   ├── Services/  Firebase, sync, HealthKit, ImageKit, preferences, data wipe
│   ├── Extensions/
│   └── UI/        Shared views, AlertManager, LoadingManager
├── Features/      One folder per screen or flow
└── Support/       Assets, launch screen, splash animation
```

## Architecture: MVVM-C

A typical feature has these parts:

| Part | Responsibility |
| --- | --- |
| `*Coordinator` | Navigation. Receives events from the view controller and starts child coordinators. |
| `*ModuleFactory` | Builds the view model, view controller and child coordinators from `AppDependencies`. |
| `*VC` | Binds the view to the view model. Reports navigation through an event closure such as `didSendEventClosure`. |
| `*VM` | Logic. Exposes an `Input` struct and an `Output` struct of Combine subjects, wired in `transform()`. |
| `*View` | Layout only. |

Conventions:

- View controllers do not navigate between features. They send an enum event (`HomeEvent`, `WorkoutSessionEvent`, ...) to their coordinator. They do present their own small sheets.
- A parent keeps its children in `childCoordinators` and removes them in `coordinatorDidFinish`. A coordinator that is not retained there is deallocated and its screen stops responding.
- View models receive services as protocols, usually with a default argument, so tests can inject mocks.
- View models work with domain structs, not `NSManagedObject`. `SplashVM` is the exception.
- Lists use diffable data sources keyed by domain IDs. Do not generate new UUIDs for items on each update.
- In the active session, `WorkoutSessionRowItems` compares exercises by ID only. Content changes reach cells through `reconfigureItems`, which keeps the keyboard and text fields alive.

### Dependency container

`AppDIContainer` implements `AppDependencies` and lazily creates one shared instance of the repositories, session service, sync services, seeder and `UserManager`. All repositories share the main-queue `viewContext`.

`UserService`, `AuthService`, `HealthKitService`, `ImageKitService`, `AppPreferencesService` and `UserDataWipeService` are not in the container. They are created through default arguments or by coordinators.

`UserManager` holds the signed-in user's profile in memory and publishes changes to Profile and Settings.

### Navigation

```
MainCoordinator
├── AuthCoordinator            Welcome → Login / Sign Up
├── SplashVC                   seed, clean up, restore
└── TabCoordinator
    ├── HomeCoordinator        history → WorkoutDetail, WorkoutSession
    ├── WorkoutCoordinator     start button → WorkoutSession
    └── ProfileCoordinator     → WorkoutDetail, WorkoutSession, EditProfile, Settings
                                 Settings → EditProfile, EditAccount

WorkoutSessionCoordinator (full-screen modal) → ExerciseList, WorkoutSummary
```

## Data model

Core Data entities, in `Core/Data/CoreData/Stax.xcdatamodeld`:

```
Workout 1 ──< WorkoutExercise 1 ──< WorkoutSet
                    >── 1 Exercise
```

| Entity | Meaning |
| --- | --- |
| `Exercise` | Catalogue definition: name, target muscle, image, type |
| `Workout` | One session: name, date, duration, volume, sets, calories, description |
| `WorkoutExercise` | An exercise within a workout, with a note and `orderIndex` |
| `WorkoutSet` | Weight, reps, completion state and `orderIndex` |

- Deleting a workout cascades to its exercises and sets. Catalogue entries are kept.
- To-many relationships are unordered. Always sort by `orderIndex`.
- `toDomain()` converts an entity to its domain struct (`WorkoutDomainModel` and so on). `WorkoutSessionMapper` does this for the active session and also adds previous values and totals.
- Weight is in kilograms and duration in seconds. `Workout.date` is the **start** of the session.
- `ExerciseType` is `weighted`, `bodyweight` or `timeBased`. Unknown types fall back to `weighted` and unknown muscles to `other`.

The catalogue is 20 exercises in `Common/Resources/exercises_seed.json`. **Their UUIDs must stay stable**, because cloud workouts refer to exercises by them. `DataSeeder` runs only when the `Exercise` table is empty, so editing the JSON does not update existing installs.

### Repositories

- `DataRepository<T>`: generic Core Data access. `create()` and `deleteNow()` do not save. `delete(by:)` does. `saveNow()` is synchronous and throws.
- `WorkoutRepository`: workout history. A fetched results controller with `duration > 0` feeds `workoutPublisher`, so Home and Profile refresh automatically.
- `WorkoutSessionRepository` (`SessionServiceProtocol`): the active session. It is one shared instance reused for every session.
- `ExerciseRepository`: catalogue listing and name search.

### Firestore

```
users/{uid}                        id, name, email, profileImage, bio
users/{uid}/workouts/{workoutId}   encoded WorkoutDomainModel, exercises and sets nested
```

Workout documents are produced directly by `Codable`. Renaming or removing a field in a domain model, or adding a non-optional one, can break decoding of existing cloud data.

### UserDefaults

| Key constant | Purpose |
| --- | --- |
| `isFirstLaunchCompleted` | On first launch any leftover Firebase session is signed out |
| `isSeededFromFirebase` | Cloud restore finished; skip it on later launches |
| `healthKitEnabled` | Apple Health sync preference |
| `isAccountDeletionPending` | Set while an account is being deleted |

## Main flows

### Launch

1. `AppDelegate` configures Firebase, Kingfisher and ImageKit. `SceneDelegate` creates the Core Data stack, container and `MainCoordinator`.
2. A signed-in user goes to the splash screen; anyone else goes to authentication, then to the splash screen.
3. `SplashVM` runs in this order:
   1. Seed the exercise catalogue. This must come first, because restored workouts link to it.
   2. Delete abandoned workouts (no name and zero duration), left behind if the app was closed mid-session.
   3. If `isSeededFromFirebase` is false, fetch cloud workouts with an 8-second timeout and restore them.
4. The main tabs appear when both the animation and this work are finished.

A failed or timed-out restore does not block launch; it is retried next time. `SyncManager.restoreWorkouts` saves once and rolls back on error. The flag is set only if every document decoded and every exercise definition was found.

### Logging a workout

1. Starting a session creates a `Workout` with zero duration. Every later change is written to Core Data immediately.
2. For an added or replaced exercise, the latest earlier workout containing it supplies the "previous" values.
3. Completing a set goes through `WorkoutSetCompletionResolver`. Empty weight or reps are filled from the previous values. If a required value is still missing, the row shakes and the set stays incomplete. Only weighted exercises require weight.
4. Volume is weight × reps over completed sets only.
5. If the exercise has a rest duration, completing a set starts the rest timer, except for the exercise's last set. Undoing that set stops it. Rest durations are held in memory for the session only.
6. **Finish** needs at least one completed set, when editing too. Otherwise an alert is shown and the session continues. It then stores the duration and opens the summary. Calories are estimated at a flat 6 kcal per minute.
7. **Save** runs in sequence: Core Data, Firestore, then Apple Health if enabled. Cloud and Health failures show a warning but keep the local workout.

Both timers calculate from dates rather than counting ticks, so they stay correct after the app is suspended.

### Editing a workout

Editing reopens the session screen with an existing workout ID, and the timer continues from the saved duration. Changes apply directly to the stored workout as they are made.

`WorkoutSessionRepository` keeps the original in memory while editing. **Cancel** on the session screen and **Discard** on the summary screen both call `cancelWorkoutSession()`: a new workout is deleted, an edited one is written back to its original state.

### History, detail and profile

- **Home** lists all finished workouts, with edit, share (plain text) and delete. Delete removes the local and the cloud copy.
- **Detail** shows the summary, the muscle split (share of completed sets per muscle) and the sets.
- **Profile** shows user info, all-time totals, the five latest workouts, and a chart of volume, duration or sets over a week, a month or three months.
- **Workout** tab has a working start button. The list below it is placeholder content, and `WorkoutViewModel` is empty.

### Account

- **Profile photo:** the app sends a Firebase ID token to an external backend (URL in `ImageKitService`), which returns an ImageKit upload token. The resulting URL is saved in Firestore. That backend is not in this repository.
- **Logout:** wipe local data, sign out, then `MainCoordinator` builds a new container and shows authentication.
- **Delete account:** needs the password and a 10-second wait. Reauthenticate, delete Firestore data, delete the Auth user, wipe local data, then follow the logout path.

## Known issues

Found by reading the code on 2026-12-29 unless marked otherwise. Confirm each one before fixing it.

**Data loss or wrong data**

- If the app is terminated during an edit, the changes made so far stay, because the original is held only in memory.
- A failed upload is never retried. A workout that exists only locally is lost on logout, because logout wipes local data.
- Leaving the app on the summary screen keeps the workout locally as "Unknown Workout" without uploading it.
- Apple Health receives `Workout.date` (the start) as the end time, so sessions are recorded one duration too early. Saving an edited workout adds a second Health entry.

**Behaviour**

- Turning Apple Health on in Settings never stores the preference, so the switch goes back to off. The switch on the summary screen works.
- Saving offline may leave the summary screen waiting, because `syncWorkoutToCloud` awaits the server's acknowledgement. Expected from how Firestore works; not tested.
- Changing the email updates Firestore immediately, before the user confirms through the verification link.
- Editing an existing workout shows "-" for previous values, except for exercises added or replaced during the edit.

**Configuration and cleanup**

- `ChangeEmailVM` builds `NSPredicate(format: "SELF MATCHES %@")` without its argument and ignores the result. It is unused code that reads a missing argument; it did not crash in tests, but should be removed.
- `Info.plist` uses `($IMAGEKIT_PUBLIC_KEY)` instead of `$(IMAGEKIT_PUBLIC_KEY)`, and the same for the URL. Confirmed in a build: the values arrive wrapped in parentheses. The URL is also cut to 8 characters, consistent with `//` starting a comment in xcconfig files. The effect on uploads is untested.
- `DataSeeder` accepts a `seedURL` but ignores it and always loads the bundled file.
- `isAccountDeletionPending` is written but never read, and is not cleared if deletion fails.
- After logout, `SceneDelegate` still saves the old persistence controller when entering the background.
- The Health permission text says the app reads age, height and weight. It requests no read access.
- `README.md` is outdated: it lists Xcode 14 and iOS 15, an old folder tree, and `IMAGEKIT_URL_ENDPOINT` instead of `IMAGEKIT_PUBLIC_URL`.
- Some paths contain typos or trailing spaces (`UserSevice.swift`, `ChnageUserName/`, `DeleteAccount /`, `SetTableLayout .swift`). Quote paths in shell commands.
