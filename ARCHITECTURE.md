# Stax: Application Guide

The source of truth for what Stax is and how it works, for coding agents and developers who are new to the project. The rules for working on it are in [`CLAUDE.md`](CLAUDE.md). `README.md` is the public introduction.

This file describes what the code does today. Defects go in [Known issues](#known-issues) and are removed once fixed.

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
| `Stax/Support/Key.xcconfig` | Defines `IMAGEKIT_PUBLIC_KEY` and `IMAGEKIT_PUBLIC_URL`, read through `Info.plist` by `Secrets.swift`. In xcconfig files `//` starts a comment, so write the URL as `https:/$()/host/path` |

Command-line build:

```bash
xcodebuild build -project Stax.xcodeproj -scheme Stax \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

If `xcodebuild` reports that it needs Xcode, prefix the command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

**Tests:** they exist only on the `test` branch, together with `TESTING.md`, which explains how to run and write them. See [`CLAUDE.md`](CLAUDE.md#branches).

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

Routine 1 ──< RoutineExercise >── 1 Exercise
```

| Entity | Meaning |
| --- | --- |
| `Exercise` | Catalogue definition: name, target muscle, image, type |
| `Workout` | One session: name, date, duration, volume, sets, calories, description |
| `WorkoutExercise` | An exercise within a workout, with a note and `orderIndex` |
| `WorkoutSet` | Weight, reps, completion state and `orderIndex` |
| `Routine` | A plan to start workouts from: name and creation date. |
| `RoutineExercise` | An exercise within a routine: set count, rest time and `orderIndex` |

- The current model version is `Stax 3`. Version 2, never released, called routines templates; renaming identifiers carry its data over. Never change a released version: add a new one, so existing installs migrate automatically. A build with an older model cannot open a migrated store and crashes at launch.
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
- `RoutineRepository`: routines, newest first through `routinePublisher`. `saveRoutine` creates or replaces by ID.
- `ExerciseRepository`: catalogue listing and name search.

### Firestore

```
users/{uid}                        id, name, email, profileImage, bio
users/{uid}/workouts/{workoutId}   encoded WorkoutDomainModel, exercises and sets nested
users/{uid}/routines/{routineId}   encoded RoutineDomainModel, exercises nested
```

Workout documents are produced directly by `Codable`. Renaming or removing a field in a domain model, or adding a non-optional one, can break decoding of existing cloud data.

### UserDefaults

| Key constant | Purpose |
| --- | --- |
| `isFirstLaunchCompleted` | On first launch any leftover Firebase session is signed out |
| `isSeededFromFirebase` | Cloud restore finished; skip it on later launches |
| `healthKitEnabled` | Apple Health sync preference |
| `workoutsPendingUpload` | IDs of finished workouts whose current version is not in the cloud yet |
| `routinesPendingUpload` | The same for routines |
| `workoutBeforeEditing` | Original of the workout being edited, as JSON |
| `isAccountDeletionPending` | Set while an account is being deleted |

## Main flows

### Launch

1. `AppDelegate` configures Firebase, Kingfisher and ImageKit. `SceneDelegate` creates the Core Data stack, container and `MainCoordinator`.
2. A signed-in user goes to the splash screen; anyone else goes to authentication, then to the splash screen.
3. `SplashVM` runs in this order:
   1. Seed the exercise catalogue. This must come first, because restored workouts link to it.
   2. Undo an edit that was interrupted by closing the app.
   3. Delete abandoned workouts (no name and zero duration), left behind if the app was closed mid-session.
   4. Upload waiting workouts and routines (see [Uploads](#uploads)). If `isSeededFromFirebase` is true, this runs in the background and launch continues.
   5. If it is false, fetch cloud workouts and routines with an 8-second timeout and restore them. This is skipped while uploads are still waiting, because restoring would overwrite newer local changes.
4. The main tabs appear when both the animation and this work are finished.

A failed or timed-out restore does not block launch; it is retried next time. `SyncManager.restoreWorkouts` saves once and rolls back on error. The flag is set only if every document decoded and every exercise definition was found.

### Logging a workout

1. Starting a session creates a `Workout` with zero duration. From a routine it also gets the exercises, empty sets and rest times; exercises missing from the catalogue are skipped. Changes made during the workout never reach the routine. Every later change is written to Core Data immediately.
2. For an added or replaced exercise, the latest earlier workout containing it supplies the "previous" values.
3. Completing a set goes through `WorkoutSetCompletionResolver`. Empty weight or reps are filled from the previous values. If a required value is still missing, the row shakes and the set stays incomplete. Only weighted exercises require weight.
4. Volume is weight × reps over completed sets only.
5. If the exercise has a rest duration, completing a set starts the rest timer, except for the exercise's last set. Undoing that set stops it. Rest durations are stored in `WorkoutSet.restTime`, with the same value on every set of the exercise.
6. **Finish** needs at least one completed set, when editing too. Otherwise an alert is shown and the session continues. It then stores the duration and opens the summary. Calories are estimated at a flat 6 kcal per minute.
7. **Save** writes to Core Data, starts the upload in the background, then writes to Apple Health if enabled, and closes the screen. A Health failure shows a warning but keeps the workout. Health entries carry the workout ID, so saving an edited workout replaces its entry.

Both timers calculate from dates rather than counting ticks, so they stay correct after the app is suspended.

### Uploads

`SyncManager` uploads workouts and routines, told apart by `UploadItem`. Whoever changes an item marks it as waiting (for a workout, **Finish** does), and the mark is removed only when Firestore confirms the version that is on the device.

- Uploads run in the background after **Save**, on launch, when the app returns to the foreground, from **Retry** on Home, and before logout. Calls during a running upload join it.
- Each upload times out after 8 seconds, because Firestore gives no answer while offline. It still sends the write once the connection is back, and that late answer removes the mark too.
- `holdUpload(of:)` keeps the workout of the open session out of uploads until it is saved or cancelled. Without it, a discarded workout could stay in the cloud.
- Home shows `uploadStatusPublisher` below the navigation bar: a moving line while uploading, a message with **Retry** if something is still waiting. Logout asks before deleting it.

### Editing a workout

Editing reopens the session screen with an existing workout ID, and the timer continues from the saved duration. Previous values come from the last workout before the edited one. Changes apply directly to the stored workout as they are made.

`WorkoutSessionRepository` keeps the original in memory while editing, and on disk until **Finish**, so an edit interrupted by closing the app is undone on the next launch. **Cancel** on the session screen and **Discard** on the summary screen both call `cancelWorkoutSession()`: a new workout is deleted, an edited one is written back to its original state.

### History, detail and profile

- **Home** lists all finished workouts, with edit, share (plain text) and delete. Delete removes the local and the cloud copy.
- **Detail** shows the summary, the muscle split (share of completed sets per muscle) and the sets.
- **Profile** shows user info, all-time totals, the five latest workouts, and a chart of volume, duration or sets over a week, a month or three months.
- **Workout** tab starts an empty workout and lists the routines. Tapping one opens a preview (`RoutineDetail`) with **Start Workout**, edit and delete, which removes the local and the cloud copy. **+** creates a routine.
- **Routine editor** (`RoutineEditor`) creates and edits: name, exercises, their order, set counts and rest times. It works on a draft, so nothing is stored before **Save**, which also marks the routine for upload. **Save as Routine** in the workout menu on Home and Profile opens it prefilled with the completed sets of that workout.

### Account

- **Profile photo:** the app sends a Firebase ID token to an external backend (URL in `ImageKitService`), which returns an ImageKit upload token. The resulting URL is saved in Firestore. That backend is not in this repository.
- **Forgot password:** the login screen sends a Firebase reset link to the typed address.
- **Change email:** Firebase sends a link to the new address and changes it only after the user opens it. `UserService.getUser` treats the Auth address as the correct one and updates the Firestore copy when they differ.
- **Logout:** upload waiting workouts and routines. If some still cannot be uploaded, ask the user before continuing. Then wipe local data, sign out, then `MainCoordinator` builds a new container and shows authentication.
- **Delete account:** needs the password and a 10-second wait. Reauthenticate, delete Firestore data, delete the Auth user, wipe local data, then follow the logout path.

## Known issues

Found by reading the code on 2026-12-29 unless marked otherwise. Confirm each one before fixing it.

**Data loss or wrong data**

- Uploads that failed before retrying was added are not marked as waiting, so logout does not warn about them. Saving such a workout again uploads it.
- Leaving the app on the summary screen keeps the workout as "Unknown Workout". It is uploaded on a later launch.
- Apple Health entries written before the workout ID was added to them have the wrong time and are not replaced when that workout is edited.

**Configuration and cleanup**

- `ChangeEmailVM` builds `NSPredicate(format: "SELF MATCHES %@")` without its argument and ignores the result. It is unused code that reads a missing argument; it did not crash in tests, but should be removed.
- `DataSeeder` accepts a `seedURL` but ignores it and always loads the bundled file.
- `isAccountDeletionPending` is written but never read, and is not cleared if deletion fails.
- After logout, `SceneDelegate` still saves the old persistence controller when entering the background.
- `README.md` is outdated: it lists Xcode 14 and iOS 15, an old folder tree, and `IMAGEKIT_URL_ENDPOINT` instead of `IMAGEKIT_PUBLIC_URL`.
- Some paths contain typos or trailing spaces (`UserSevice.swift`, `ChnageUserName/`, `DeleteAccount /`, `SetTableLayout .swift`). Quote paths in shell commands.
