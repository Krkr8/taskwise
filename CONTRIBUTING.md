# Contributing to Taskwise

Thank you for wanting to help. Taskwise is a personal project, so small, focused changes are easiest to review. For a big change, open an issue first so we can talk about it.

## Set up

Follow [docs/dev-setup-fedora.md](docs/dev-setup-fedora.md). It installs Flutter 3.47.7, Node.js 24 and the Linux build tools. Other Linux distributions work too if you install the same things. Then:

```bash
git clone https://github.com/Krkr8/taskwise.git
cd taskwise
flutter pub get          # fetches the app and shared packages in one go
cd app && flutter run -d linux
```

Run `flutter` commands that build or run the app from `app/`, not from the repository root.

## How the code is organised

Read [docs/architecture.md](docs/architecture.md). In short:

- `app/` is the Flutter app, `shared/` is pure Dart logic (repeats, reminders, grouping), `server/` is the sync server.
- Putting something in `shared/` is better than putting it in `app/` when it has no Flutter code in it, because the tests are faster.
- The sync API is written down once in [docs/sync-api.md](docs/sync-api.md). The JSON fixtures in `shared/test/fixtures/` are tested by both the Dart and the TypeScript side. If you change the API, change the document and the fixtures too.

## Two rules for screens

1. **The app has four designs** (Classic, Lapis, Slate & Indigo, Brutal), each with its own screens in `app/lib/ui/designs/<name>/`. A change to a screen usually has to be made in **each design's copy**. Find all copies first: `find app/lib/ui -name task_detail.dart`.
2. **A new screen goes in `app/lib/ui/shared/`**, so it is built once for every design. It takes its colours, fonts and shapes from the current theme. Give a design its own copy only when it really needs one.

Every new text goes in **both** `app/lib/l10n/app_en.arb` and `app/lib/l10n/app_ar.arb`, then run `flutter gen-l10n` in `app/`. Check that new screens look right right-to-left (switch to Arabic in Settings). If you can't write Arabic, add your best attempt and say so in the pull request, and someone will check it.

## Generated code

Generated files are committed, and CI fails if they are out of date. After a change, run these in `app/`:

| You changed | Run |
|---|---|
| Database tables (`app/lib/data/db/`) | `dart run build_runner build --delete-conflicting-outputs` |
| UI text (`app/lib/l10n/*.arb`) | `flutter gen-l10n` |
| The database schema version | `dart run drift_dev make-migrations` (see the comment in `app_database.dart`) |

## Run the checks

Before you send a change, run these from the repository root. CI runs the same ones.

```bash
dart format .                  # format (CI fails on unformatted code)
flutter analyze                # static analysis, all Dart packages
```

### Tests

| What | Command |
|---|---|
| The app (widget tests, every design) | `cd app && flutter test` |
| Shared logic | `cd shared && dart test` |
| The server | `cd server && npm ci && npm test` (and `npm run typecheck`) |

Notes:

- **Fedora and ccache.** If `flutter test` fails with "Building native assets failed", take ccache off your `PATH` for the command. See [the troubleshooting note](docs/dev-setup-fedora.md#troubleshooting-flutter-test-fails-with-building-native-assets-failed).
- **"Unable to connect to flutter_tester process"** is a test runner hiccup, not your code. Run the command again, or add `--concurrency=1`.
- Shared tests should pass in any timezone: `TZ=America/New_York dart test` (CI tries three).

### Tests that need more

- **Two devices syncing through the real server.** In one terminal, start a server with an empty in-memory database:
  ```bash
  cd server && npm ci
  DATABASE_URL=:memory: SETUP_SECRET=live-test-secret PORT=8787 npm run dev
  ```
  In a second terminal, run the live test, then stop the server with `Ctrl+C`:
  ```bash
  cd app
  TASKWISE_TEST_SERVER=http://localhost:8787 \
    TASKWISE_TEST_SETUP_SECRET=live-test-secret flutter test --tags live
  ```
- **The real app in a window** (places, location reminders, the map; needs internet for map tiles):
  ```bash
  cd app && flutter test integration_test/location_test.dart -d linux
  ```
  Add `--dart-define=SHOTS=<folder>` to save screenshots.
- **iPhone location logic**, without an iPhone (needs [podman](https://podman.io)):
  ```bash
  tools/geofence_sim/run.sh test     # the Swift unit tests, on Linux
  tools/geofence_sim/run.sh          # the walk simulator
  ```

### Design screenshots

If you changed how a screen looks, make new screenshots and look at them for every design:

```bash
cd app && flutter test integration_test/design_tour_test.dart -d linux --dart-define=SHOTS=$PWD/../design
```

Add `--dart-define=DESIGNS=brutal` to shoot one design only. See [design/README.md](design/README.md). Commit the pictures that changed.

## Code style

- Dart: `dart format` and `flutter analyze` must be clean. Single quotes, declared return types, no `print` (see `analysis_options.yaml`).
- TypeScript: `npm run typecheck` must pass.
- Add a test for logic (data, repeats, sync, reminders). Keep comments short and explain *why*.
- Never put secrets, passwords, tokens or personal addresses in the repository. The server reads its secrets from environment variables only.
- Adding a package? Check it is maintained and works on Windows, Linux and iOS, and pin its version.

## Commits

Look at `git log --oneline`. A message is a short title in the imperative, then (when useful) a list of what changed:

```
M8: designs and design picker

- Four designs selectable per device in Settings > Appearance > Design
- UI split into lib/ui/shared/ and lib/ui/designs/<name>/
```

- Milestone work: `M<number>: <title>`. A release with fixes only: `v<version>: <what changed>`. Other work: a plain title such as `Server: rename app.ts to api.ts`.
- One change per commit, and tests and docs in the same commit as the code.
- Write what changed in the "Unreleased" part of [CHANGELOG.md](CHANGELOG.md) when a user would notice it.

## Releases

Only a maintainer does this. The example is version 2.2.0; use your own number everywhere.

**Pick the number.** A small fix: 2.1.0 → 2.1.1. New features: 2.1.0 → 2.2.0. Every release needs a new number. Never move or reuse the tag of a published release.

1. **Start from the newest code**, on a new branch:
   ```bash
   git switch main && git pull
   git switch -c release-2.2.0
   ```
2. **Change three files:**
   - `app/pubspec.yaml`: `version: 2.2.0+34`. The number after `+` is the build number. It goes up by one with every release, or Android refuses the update.
   - `app/lib/version.dart`: `const appVersion = '2.2.0';` (a test fails if the two differ).
   - [CHANGELOG.md](CHANGELOG.md): add a line `## [2.2.0] - <YYYY-MM-DD>` under `## [Unreleased]`, so what was unreleased belongs to the new version. This becomes the text of the release. Write links in full (`https://github.com/…`), because short ones don't work there.
3. **Commit, push, and open a pull request:**
   ```bash
   git commit -am "Release 2.2.0"
   git push -u origin release-2.2.0
   gh pr create --fill
   ```
   Wait until its checks are green, then merge it.
4. **Push the tag.** This starts the build:
   ```bash
   git switch main && git pull
   git tag v2.2.0
   git push origin v2.2.0
   ```
5. **Wait for the build** (Actions → **Release builds**). It makes the files for Windows, Linux and Android, signs them for the in-app updates, and puts them in a **draft** release that only maintainers see. It stops with an error if the tag and `app/pubspec.yaml` don't match.
6. **Try the files** on your own devices:
   ```bash
   gh release download v2.2.0 --dir ~/Downloads/taskwise-2.2.0
   ```
7. **Publish.** On GitHub open **Releases**, open the draft (pencil icon), check the text, and press **Publish release**. From then on installed apps offer the update, and the web site and the web app move to the new version by themselves.

**Something is wrong with the draft?** Nobody has it yet. Delete the draft and its tag, fix the problem on `main`, and tag again:
```bash
gh release delete v2.2.0 --cleanup-tag
git tag -d v2.2.0
```
Something is wrong **after** publishing? Leave it and release a new number with the fix.

**The server isn't part of a release.** It goes live when a pull request is merged into `main`. A database change needs a backup first: see [Backups](docs/self-hosting.md#backups).

You can also run **Release builds** by hand from the Actions tab. That makes files you can download for a week, but no release.

## Questions

Open an issue on GitHub.
