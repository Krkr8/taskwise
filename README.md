# Taskwise

Taskwise is a personal to-do and reminders app for Windows, Linux and Android, and it also runs in a web browser (that's how iPhones use it). It works offline, and it can keep your devices in step through a small sync server that you run yourself, for free. It speaks English and Arabic, and it can remind you by time or, on phones, by place.

<p align="center">
  <img src="design/brutal/desktop-light/01-tasks.png" alt="Taskwise on a desktop: the task list in the Brutal design" width="720">
</p>

<p align="center">
  <img src="design/brutal/phone-light/01-tasks.png" alt="Tasks on a phone" width="170">
  <img src="design/brutal/phone-light/06-calendar-week.png" alt="Week calendar on a phone" width="170">
  <img src="design/brutal/phone-arabic/01-tasks.png" alt="Tasks in Arabic, right to left" width="170">
</p>

## Four designs

Pick a design for each device in **Settings → Appearance → Design**. All of them have a light and a dark look.

| Classic | Lapis |
|---|---|
| ![Classic](design/classic/desktop-light/01-tasks.png) | ![Lapis](design/lapis/desktop-light/01-tasks.png) |
| **Slate & Indigo** | **Brutal** (the default) |
| ![Slate & Indigo](design/slate/desktop-light/01-tasks.png) | ![Brutal](design/brutal/desktop-light/01-tasks.png) |

More screenshots (every screen, light, dark, phone and Arabic) are in [design/](design/README.md).

## Features

- **Tasks** with notes, due date and time, priority, a category (name and colour) and tags.
- **Subtasks:** a checklist inside each task.
- **Repeats:** daily, weekly on chosen days, monthly (a day or "2nd Tuesday"), yearly, every N days/weeks/months, ending never, on a date or after N times.
- **Time reminders:** at a set time or before the due time, as many as you like, with **Done** and **Snooze** buttons on the notification.
- **Location reminders:** pick a place on a map and get a reminder when you arrive or leave: every time or only once, at any hour or only at certain ones. You can make them on any device; the phone reminds you. On Android it's built in (the default radius is 30 m). On an iPhone, Apple's Shortcuts app does it, with [a guide](docs/iphone-location-reminders.md).
- **Calendar:** a week view and a month view.
- **Android:** a "New task" shortcut on the app icon, and "Share to Taskwise" from any app. [Details](docs/assistants.md).
- **Search, filters and sorting** by category, priority and tag, plus quick add.
- **English and Arabic**, with full right-to-left layout.
- **Light and dark** themes, and **four designs** to choose from.
- **Sync across devices** through your own free server. Each device keeps its own full copy, so the app works offline.
- **JSON backup:** export all your data to a file and import it again (Settings → Backup).
- **Updates inside the app** (Windows, Linux, Android): Taskwise tells you about a new version and installs it with one tap, after checking it's a genuine, signed release. [How it works](docs/updates.md).
- **Keyboard shortcuts** on desktop: `Ctrl+N` new task, `Ctrl+F` search, `Esc` closes the open task. Classic, Lapis and Slate also have `Ctrl+1` to `Ctrl+4` for the main tabs.

## Install

Download the newest build from **[Releases](https://github.com/Krkr8/taskwise/releases/latest)**. What changed in each version is in the [changelog](CHANGELOG.md).

| Platform | File | Guide |
|---|---|---|
| Linux (x64): any distribution (Debian, Ubuntu, Arch, Fedora…) | `taskwise-<version>-linux-x86_64.AppImage` | [Install on Linux](docs/install-linux.md#appimage-any-distribution) |
| Linux (x64), installed for your user | `taskwise-<version>-linux-x64.tar.gz` | [Install on Linux](docs/install-linux.md#install-or-update-targz) |
| Windows 11 (x64) | `taskwise-<version>-windows-x64-setup.exe` | [Install on Windows](docs/install-windows.md) |
| iPhone and iPad (iOS 16.4+) | nothing to install: open **[taskwise-web.vercel.app](https://taskwise-web.vercel.app)** in Safari and add it to the Home Screen | [On an iPhone](docs/web-app.md#on-an-iphone-add-it-to-the-home-screen) |
| Android (8.0+) | `taskwise-<version>-android.apk` | [Install on Android](docs/install-android.md) |
| Web browser (any) | nothing to install: open **[taskwise-web.vercel.app](https://taskwise-web.vercel.app)** <!-- WEB_APP_URL --> | [Taskwise in the browser](docs/web-app.md) |

- **Linux:** the AppImage is one file that runs on Debian 12+, Ubuntu 22.04+, Arch, Fedora and most other distributions: make it executable and open it. Or extract the tar.gz and run `./install.sh`, which installs for your user only, with no `sudo`.
- **Windows:** a setup program, for your user only, with no admin rights. Windows warns about it once because the app isn't code-signed. There's also a portable zip.
- **Web:** the same app in a browser, with Brutal and Lapis. On an iPhone, add it to the Home Screen first. [Details](docs/web-app.md).
- **Android:** Taskwise isn't on Google Play. Download the APK on the phone and install it (Android asks you to allow installing from your browser once). Updates install over the old version.
- **iPhone:** use the web app. Up to 1.5.0 there was also an app to sideload; it had to be installed again every 7 days, so it's no longer released. Its code is still here.

There is no account to make and no server needed: Taskwise works on its own. Add a sync server later if you want your devices to share their tasks.

## Run your own sync server

The sync server is a small TypeScript program ([Hono](https://hono.dev)). You can host it free on Vercel with a Turso database, or run it with Docker or Node.js on your own machine. Nobody else can see your data, and there is nothing to pay for. You can also invite friends: each gets their own account, with their own tasks ([for them](docs/friends.md)), and can [encrypt them](docs/encryption.md) so that not even you can read them.

See the **[self-hosting guide](docs/self-hosting.md)**.

## Development

Want to change something? Read [CONTRIBUTING.md](CONTRIBUTING.md). The short version:

```bash
git clone https://github.com/Krkr8/taskwise.git
cd taskwise
flutter pub get                                # fetch dependencies for all packages
(cd app && flutter run -d linux)               # run the app
(cd app && flutter test)                       # app tests
(cd shared && dart test)                       # shared tests
(cd server && npm ci && npm test)              # server tests (Node.js 24)
```

Set up a Linux machine with [docs/dev-setup-fedora.md](docs/dev-setup-fedora.md) first (written for Fedora; other distributions need the same packages). `flutter pub get` fetches both Dart packages at once, because `app` and `shared` form a [pub workspace](https://dart.dev/tools/pub/workspaces).

### Where the app keeps its data

The app keeps its SQLite database in the per-user app-support folder, e.g. `~/.local/share/io.github.krkr8.taskwise/taskwise.sqlite` on Linux. Delete that folder to start fresh.

## Repository layout

| Path | What it is |
|---|---|
| `app/` | The Flutter app (Linux, Windows, iOS, Android) |
| `shared/` | Dart models and logic used by the app (repeats, reminder schedule, grouping), plus the sync API fixtures both sides test against |
| `server/` | The sync server: TypeScript + Hono, for Vercel or Docker. See the [sync API](docs/sync-api.md) |
| `design/` | Screenshots of every design |
| `docs/` | Install guides, [self-hosting](docs/self-hosting.md), the [sync API](docs/sync-api.md) and [how the code is organised](docs/architecture.md) |
| `tools/`, `tool/` | The iPhone location simulator, and release packaging scripts |
| `.github/` | CI and release workflows |

## Licence

[MIT](LICENSE)
