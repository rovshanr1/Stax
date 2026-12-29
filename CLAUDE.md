# Working on Stax

Rules for coding agents and developers. Read this first, then:

- [`ARCHITECTURE.md`](ARCHITECTURE.md): what the app is, how it works, how to build it, and its known issues.
- `TESTING.md` (only on the `test` branch): how to run and write tests, and what is already covered.

## Ask the owner first

**Do not change Xcode project settings without the owner's explicit permission.** Explain what you want to change and why, then wait for approval, even when the change looks small or is needed to make a build or merge work. This covers `Stax.xcodeproj` and similar configuration:

- iOS deployment targets, supported devices, and other build settings
- Signing, development team, bundle identifiers, capabilities and entitlements
- Targets, schemes and Swift package dependencies
- `Info.plist` and `.xcconfig` files

**Do not push.** The owner reviews the code and pushes it.

**Never commit secrets**, and never write keys or tokens into documentation.

## Branches

| Branch | Contains |
| --- | --- |
| `test` | The app plus everything for testing |
| `dev` | The app only |
| `main` | Released from `dev` through pull requests |

**Never bring test files to `dev`.** `StaxTests/`, `TESTING.md` and the `StaxTests` target in `Stax.xcodeproj` stay on `test`.

**Fix bugs on `test`**, where the tests are. When the owner wants the changes on `dev`, copy the app part with the script:

```bash
scripts/port-to-dev.sh --dry-run   # show what would be copied
scripts/port-to-dev.sh             # copy it
```

It copies each new commit without its test files, checks the result, and merges `dev` back into `test`. If a check fails, neither branch changes. It lists changes it does not copy, such as project settings; ask the owner about those.

**Do not merge or cherry-pick `test` into `dev`**, on GitHub either: both bring the test files along. Deleting them from `dev` afterwards makes the next merge of `dev` into `test` delete them there too.

**From `dev` to `test`**, use a normal `git merge dev`.

## Fixing a bug

1. Write a test that reproduces it and see it fail.
2. Find the root cause, meaning why the wrong value or state appears, not only where it shows.
3. Fix it there, in the existing code, with the smallest change that is correct.
4. Do not work around it with a new file, a new layer or extra code on top. Create a file only when a genuinely new responsibility needs one.
5. Run the whole test suite, and keep the new test.

## Engineering principles

**Keep the existing structure.** New code follows the architecture, folder layout, naming and style already used here. Read a similar feature first and copy its shape. Do not introduce a new pattern or reorganize code without the owner's agreement.

- **Separation of concerns:** views lay out, view controllers bind, view models decide, coordinators navigate, services and repositories do the work. Put code in the layer that owns the responsibility.
- **SOLID**, in practice:
  - *Single responsibility:* one reason to change per type.
  - *Open/closed:* extend through a new conforming type rather than growing `switch` and flag parameters.
  - *Liskov:* every implementation of a protocol, mocks included, honours the same contract.
  - *Interface segregation:* small protocols that contain only what their callers use.
  - *Dependency inversion:* depend on protocols received through the initializer, not on concrete services or singletons.
- **DRY, KISS, YAGNI:** reuse what exists, choose the simplest solution that works, and add nothing for needs that do not exist yet.

## Commit messages

Follow the existing history: `git log --no-merges --oneline -30`.

```
type(scope): short description
```

- **Type:** `feat`, `fix`, `refactor`, `test`, `docs` or `chore`.
- **Scope:** the feature or area in kebab-case, such as `workout-session`, `home`, `profile`, `rest-timer` or `core-data`. Reuse a scope from the history when one fits.
- **Description:** English, starts with a lowercase imperative verb (`add`, `show`, `prevent`), no full stop. Say what changes, not which files.
- One logical change per commit. Add a body only when the reason is not clear from the subject.

Example: `fix(workout-session): calculate set order before insertion`

## Documentation

- **Every Markdown file in this repository is written in English**, whatever language the conversation or request is in.
- Rules belong here, facts about the app in `ARCHITECTURE.md`, and facts about the tests in `TESTING.md`. Do not repeat the same information in two files.
- When a change alters something a document describes, update the document in the same change.
- If a document and the code disagree, trust the code and fix the document.
