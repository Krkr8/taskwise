# Taskwise — Project Specification

> Working name: **Taskwise** (rename freely). This file is the single source of truth for Claude Code.
> Work **one milestone at a time**. Do not start the next milestone until the current one is done, tested, committed, and the **Progress Log** at the bottom is updated.

---

## 0. Rules for Claude Code (read first, every session)

1. Read this whole file before doing anything. Then read the **Progress Log** to see which milestone is next.
2. Work only on the **current milestone**. If you notice something that belongs to a later milestone, write it under "Notes for later" in the Progress Log instead of doing it.
3. Start each milestone in plan mode: propose a short plan (files, packages, steps), wait for the maintainer's approval, then build.
4. Before adding any package, check it is maintained and supports the platforms it's needed on (Windows, Linux, iOS). Pin versions. Prefer fewer dependencies.
5. Verify current facts (package APIs, GitHub Actions runner names, iOS APIs, SideStore/AltStore status) from official docs instead of relying on memory.
6. Write tests for logic (data model, recurrence, sync, reminder scheduling). Run them before finishing a milestone.
7. At the end of each milestone:
   - Run `flutter analyze`, the tests, and a Linux build (`flutter run -d linux`) when relevant.
   - Commit with message `M<n>: <title>` and push.
   - Update the Progress Log: what was done, how to test it, known issues.
   - Tell the maintainer exactly what to do to test it on their devices (step by step, beginner-friendly commands).
8. Never hardcode secrets, IPs, or personal data. Config goes in settings or a config file listed in `.gitignore`.
9. The repo may become public open source later: keep code clean, documented, and licensed (MIT unless the maintainer says otherwise).
10. The maintainer develops on **Fedora (GNOME)** using Claude Code in the terminal. Commands you give must work there. Windows and iOS builds happen through GitHub Actions (and optionally on the Windows machine).

---

## 1. What we're building

A personal, self-hosted **to-do + reminders app** that runs on:

| Device | OS | Role |
|---|---|---|
| Desktop | Windows 11 | App. |
| Desktop | Linux (Fedora, GNOME on Wayland) | App. Development machine. Also an AppImage for other distributions (M9). |
| Phone | iPhone | The web app on the Home Screen. The native app left the releases in 1.6.0 (M16); its code stays in `app/ios`. |
| Phone | Android 8.0+ (M10) | App (signed APK on GitHub Releases). Location reminders too. Tested on the emulator only. |
| Web (M14) | Any modern browser (Chrome, Edge, Firefox, Safari, iPhone Safari) | The same app in the browser, at `/app/` of the public site (Vercel). Brutal and Lapis only. Sync works; location reminders don't fire; time reminders arrive as Web Push notifications once turned on (M15). On an iPhone, add it to the Home Screen first. |
| Cloud | Vercel (free Hobby plan) + hosted database | Sync server. Public HTTPS, reachable from anywhere. Nothing to look after. |

Made for the maintainer, and since M16 for the people they invite: one server, an account per person, private tasks (3.4). Each person mostly uses one device at a time, so conflicts are rare.

### No Mac
> Since 1.6.0 the native iPhone app isn't released any more (refreshing it every 7 days was too much work). This describes how it was built, in case it returns: `ios.yml` still builds it by hand.

- iOS app is built in the cloud (GitHub Actions macOS runner) as an **unsigned .ipa**, then installed with **SideStore** (or AltStore) using a free Apple ID. Free-account signing expires every 7 days and must be refreshed (SideStore can refresh on-device). A paid Apple Developer account ($99/yr) removes that limit — optional, later.
- Because of free signing: **do not use Apple Push Notifications (APNs)**. All iPhone notifications are **local notifications** scheduled by the app itself. Sync happens when the app runs (open, background refresh, geofence wake).
- Only use iOS capabilities that work with free provisioning: background location, local notifications, background fetch. Verify this in M2.
- iOS-specific Swift code cannot be compiled locally. Keep native Swift code small, isolated, and well-commented; CI is the compiler.

---

## 2. Tech stack (decided)

- **App:** Flutter (Dart), one codebase for Windows, Linux, iOS, Android (M10).
  - Local database: SQLite via `drift` (local-first; app works fully offline).
  - State management: Riverpod.
  - Localization: Flutter `intl` / ARB files, **English + Arabic**, full RTL support.
  - Notifications: `flutter_local_notifications` (supports Windows, Linux, iOS) — verify.
  - Maps / location picker: `flutter_map` + OpenStreetMap tiles (no API key, open-source friendly). Address search via Nominatim (respect its usage policy: user-agent, rate limit) — make the geocoding provider swappable.
  - Geofencing on iOS: a small native Swift plugin using Core Location region monitoring (or a well-maintained Flutter plugin if one fits — evaluate in M7).
- **Server (sync server):** TypeScript with **Hono**, deployed as **Vercel Functions** on the free Hobby plan. The maintainer can't maintain or secure a Linux server, so the server must be fully managed.
  - Storage: a hosted database, because Vercel has no persistent disk. Prefer **Turso** (SQLite-compatible), with **Neon** (Postgres) as the alternative. Avoid Supabase's free tier (it pauses inactive projects).
  - Public **HTTPS** on the free `*.vercel.app` address (custom domain optional). No VPN app needed on any device.
  - Scheduled jobs (tombstone purge, daily backup export) run as a **Vercel Cron** job, because serverless functions have no background process.
  - Hono is portable: the same code must also run as a plain Node server with a Dockerfile, for future open-source self-hosters.
  - The server does not reuse the Dart `shared` package. It only stores and serves records; recurrence and reminder logic stay in the app. (One exception since M24: the Claude connector has its own copy of the repeat rules, tested against the same fixture as the Dart ones.) To keep the Dart app and the TypeScript server in agreement, the sync API is defined once in `docs/sync-api.md`, with JSON fixture files in `shared/test/fixtures/` that both the Dart and the TypeScript tests load.
  - At the start of M5, verify the current free limits of Vercel Hobby (function invocations, cron frequency) and the chosen database.
- **CI/CD:** GitHub Actions: tests (Dart and TypeScript), Linux build, Windows build, unsigned iOS .ipa. Artifacts attached to GitHub Releases. Vercel deploys the server.
  - Note: macOS runners consume more minutes on private repos; public repos are free. Check current GitHub pricing and tell the maintainer.

### Repo layout
```
/app        Flutter app (windows, linux, ios)
/server     TypeScript sync server (Vercel)
/shared     Dart models and logic for the app (recurrence, grouping) + sync API fixtures
/docs       Setup guides (install, SideStore, server on Vercel, sync API)
/.github    CI workflows
SPEC.md     This file
```

---

## 3. Features

### 3.1 Tasks
Each task has:
- Title (required), notes (multi-line, plain text or simple markdown)
- Due date (optional) and due time (optional; date-only = all-day)
- Priority: none / low / medium / high (shown as color/icon)
- Category: user-defined, each with name + color. A task has 0 or 1 category. Tags optional (multiple).
- Subtasks: checklist items with their own done state, reorderable
  - M13 (maintainer's sketch, 2026-11-18): tapping a task that has subtasks unfolds them under it on a tree line (a vertical line down the start side with a branch to each subtask), in the list and in the calendar's day lists; they can be ticked in place. What a tap does is a device setting (3.5). Unfolded state is kept in memory only.
- **Skip** (M13): any task can be skipped from its details. Stored as `done = true` plus `skipped = true` (so everything that treats done tasks as finished keeps working, and 1.1.0 devices see it as done). It shows in Completed with a "Skipped" look; Undo as for completing; un-ticking reopens it. Skipping a repeating task makes its next copy, like completing.
- **Missed repeats** (M13): when a repeating task wasn't done and the occurrence after its due date arrives, the old task stays in Overdue as a plain task (without the rule) and a copy appears on the first occurrence that is today or later (`missedRepeatDate` in `shared`), with the rule, content, tags, reminders and subtasks (unticked). Only the first missed one stays: when the task rolling over is itself a missed copy of an open earlier one (found by following the derived ids back), it's removed (tombstoned) as if the days in between were never created. Runs at start, at midnight, on resume and after tasks change (`missedRepeatsProvider`); when signed in it waits for a sync that finished after the start/resume/date change (and never runs during a sync), and goes ahead when the server can't be reached. Its writes are stamped at the source task's `updatedAt` + 1 ms, so real changes from other devices win last-write-wins. An existing live copy is never overwritten (only a tombstoned one is revived). Copies also take the "notify on" devices. The next copy's ids (task, subtasks, reminders, tag links) are derived from the old task id and the date (UUID v5), so two devices doing this, or ticking it, before they sync make the same records.
- Done / not done; completed date
- **Repeat** (recurrence): none, daily, weekly (choose weekdays), monthly (day of month or "2nd Tuesday"), yearly, every N days/weeks/months, end: never / on date / after N times. Completing a repeating task creates/advances the next occurrence. Store as RRULE-style rule in `shared`.
  - Implemented in M3 (`shared/lib/src/logic/recurrence.dart`), stored in `Task.recurrenceRule` as e.g. `DTSTART=20261020;FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,WE;COUNT=10`. `DTSTART` anchors the series (intervals and COUNT count from it); dates are floating `LocalDate`s, so DST never moves them.
  - A day that doesn't exist falls back to the month's last day: "monthly on the 31st" gives Feb 28/29, and a Feb 29 yearly task gives Feb 28 in non-leap years.
  - Completing a repeating task (maintainer's choice, 2026-10-30): the ticked task stays in Completed as history (without the rule), and a new copy appears on the next occurrence that is today or later, with the same content, tags and rule, and its subtasks unticked. Undo removes the copy. Changing the due date re-anchors the rule.
- **Reminders** (0 or more per task, see 3.3)
- **Notify on devices:** a set of registered devices. **Default = all devices.**
- Created/updated timestamps, soft-delete (tombstone) for sync

### 3.2 Views
- **List view:** groups: Overdue, Today, Tomorrow, This week, Later, No date, Completed (collapsible). Filter by category, priority, tag; search by text (title, notes, subtasks and tags, in any Arabic spelling; M29); sort options, "My order" among them (M32, section 3.22).
- **Weekly calendar view:** 7 columns, week starts on the day chosen in settings (**default Sunday**). Timed tasks placed at their time, all-day tasks in a top row. Swipe/arrow to previous/next week, "Today" button. Tap a day to add a task on that day. Drag a task to another day, with the mouse or by holding a finger on it (M32).
  - Same layout on every platform, phone included (maintainer's choice, 2026-10-30): header "Month Year · This week" and today's column outlined in the accent colour. **No hour timeline** (changed at the maintainer's request, 2026-10-30): each day column is a list of its tasks, all-day tasks first, then timed ones in time order, each chip showing its time above the title. Tap a day header or the empty part of a column to add a task that day. Upcoming repeats show faded.
- **Monthly calendar view** (added in M3 at the maintainer's request, all platforms): 6-week grid from the week-start day; task chips per day (coloured dots on narrow screens) with "+N"; tapping a day opens its agenda (side panel on wide screens, bottom sheet on phones). The Calendar tab switches between week and month.
- Quick add: a single input field on all views (title + Enter); details editable after. It reads dates typed in it (M29, section 3.20).
- Task detail / edit screen or side panel (side panel on wide screens, full screen on phone).

### 3.3 Reminders
Two types, a task can mix both:

**Time reminder**
- Absolute (specific date & time) or relative to due time (e.g., 1 day before, 1 hour before, at due time). Multiple allowed.
- Repeating tasks: reminders follow each occurrence.
- Fires as a system notification on each device in the task's "Notify on devices" set (each device schedules its own local notifications after sync).
- Notification actions where the platform supports them: **Done**, **Snooze** (5 / 15 / 60 min, configurable).
- How M4 implements it (2026-10-31):
  - Plan computed by `planNotifications` in `shared` (14-day horizon; relative reminders in wall-clock time so DST doesn't move them; all-day tasks remind at a set time, default 09:00; repeats get reminders for each occurrence, including ones not created yet).
  - **iPhone:** iOS schedules them (`zonedSchedule`), the soonest 64. Done/Snooze open the app to run (foreground actions; no background isolate). Permission is asked when the first reminder is added.
  - **Windows / Linux:** the app shows them itself while running (Linux can't schedule; Windows can't cancel scheduled toasts without MSIX). Closing the window keeps it in the tray; one instance only; optional start on login (hidden). Reminders missed in the last 24 h show at startup.
  - Done on a future (projected) repeat isn't offered; Done on the real occurrence completes it (and spawns the next copy, reminders included).

**Location reminder (iPhone only)**
- Pick a place on a map (search address or drop a pin) or choose a saved place ("Home", "Work"...). Saved places are managed in settings.
- Trigger: **On arrive**, **On leave** — chosen per reminder.
- Radius: default **30 m**, adjustable per reminder (slider, e.g., 30–500 m).
- Optional: ring only once, or only at certain hours (M32, section 3.22).
- Location reminders are created/edited on any device (map picker works on desktop too) but **only fire on the iPhone**. Desktop shows them in the task with a location icon.

**How location reminders work on iOS (important — implement this way):**
- iOS doesn't allow polling location every few minutes in the background. Use **Core Location region monitoring** (geofencing): iOS wakes the app when you cross a region boundary, even if the app is closed.
- iOS region monitoring is unreliable below ~100–150 m. To get ~30 m precision:
  1. Register an **outer geofence** of ~150 m around the place.
  2. When iOS wakes the app on entry into the outer region, start **high-accuracy location updates** for a short period (e.g., up to a few minutes, or until resolved).
  3. If the device comes within the configured radius (30 m) → fire the "arrive" notification and stop updates.
  4. For "leave": track whether the user was inside the 30 m radius; fire when they are clearly outside it (radius + accuracy margin), using the outer-region exit as a backup trigger.
  5. Respect battery: stop precise updates as soon as decided or after a timeout.
- iOS limit: max **20 monitored regions** per app. If there are more active location reminders, monitor the 20 nearest and re-evaluate when the user moves significantly (use significant-location-change monitoring).
- Required permissions: "Always" location, notifications. Write clear permission explanation texts in both languages. Handle the user denying "Always" gracefully (show a banner explaining location reminders won't work).
- Info.plist: location usage descriptions, `UIBackgroundModes` → `location`, `fetch`.
- Don't fire the same reminder repeatedly: debounce (e.g., don't re-fire "arrive" for the same reminder within X minutes; configurable; one-shot vs every time option).
- How M7 implements it (2026-11-05):
  - **Every time** (maintainer's choice): a location reminder fires each time its trigger happens while the task is open, at most once per 30 minutes; "arrive" needs a leave in between. No one-shot option and no time windows yet.
  - A reminder points to a saved place (`placeId`, so moving "Home" moves its reminders) or to a spot (`latitude`/`longitude` plus a `label`, schema v4). Deleting a place turns its reminders into spots. Radius 30-500 m; default radius is a synced setting.
  - Map picker: `flutter_map` + OpenStreetMap tiles; address search with Nominatim behind a swappable `Geocoder` (search on submit only, max 1 request/s, `User-Agent: Taskwise (+repo URL)`).
  - **iPhone, native Swift** (`app/ios/Runner/LocationReminder*.swift`, `GeofenceDecider.swift`): Dart hands the planned entries (`planLocationReminders` in `shared`, notification texts already localised) over the `taskwise/location` channel; Swift does region monitoring, the precise check and the notification itself, so nothing depends on Dart running after a background relaunch. The decisions live in `GeofenceEngine` (platform-free Swift in `GeofenceDecider.swift`); `LocationReminderManager` only connects it to Core Location. Outer region: arrive `max(150, r+100)` m, leave `max(100, r+70)` m. Entering it runs precise updates for up to 5 minutes. Arrive fires within the radius with a fix accurate to `max(r, 25)` m. "Outside" needs a fix accurate to 50 m or better and farther than `r + max(2 × accuracy, 20)` m, so one bad indoor fix doesn't count. Arrive is armed by being seen outside (a confirmed exit, a clearly-outside fix, or "outside" when monitoring starts), not by entering the outer region. An outer-region exit is confirmed with precise fixes first (iOS sometimes reports wrong exits); with no fix in 5 minutes iOS is believed. If a precise check runs out while the phone is near but not within the radius (e.g. chatting outside the house), a small "near" region (`max(50, r+20)` m) is watched so that walking in starts a new check. More than 20 reminders: the nearest are monitored and significant location changes re-pick them.
  - **Testing without the iPhone** (2026-11-05): `tools/geofence_sim/run.sh` runs the real `GeofenceEngine` with Swift in a podman container over 8 simulated walks (iOS-like region delays, noisy GPS, worse indoors, 300 random runs each); `run.sh test` runs the Swift unit tests (RunnerTests) on Linux. `app/integration_test/location_test.dart` drives the real app in a window on Fedora with real map tiles and address search. The simulator found and fixed three bugs before the first device test: a false "arrived" while sitting at home (one noisy indoor fix), a missed "arrive" after lingering near home for more than 5 minutes, and false "left"/"arrived" after a wrong exit from iOS.
  - Location notifications use the same category and payload as time reminders (Done, Snooze, tap open the task). Done completes the task as it is; Snooze comes back as a time notification.
  - Settings → Location reminders: saved places, default radius, and on the iPhone the permission status and a debug screen (watched areas, last position, the last 50 events).
- How M10 implements it on **Android** (2026-11-07): the same design in Kotlin, in a local plugin (`app/packages/taskwise_android`, so it is also registered in workmanager's background engine). `GeofenceEngine.kt` is a line-by-line port of the Swift `GeofenceEngine` (same numbers; `GeofenceEngineTest.kt` mirrors RunnerTests, `GeofenceWalkTest.kt` the walk simulator, all 8 walks 300/300). `LocationReminderManager.kt` uses Google Play services `GeofencingClient` (outer and near areas, up to 90; with more reminders a 2 km "re-pick" area around the phone re-picks the nearest) and a short foreground service (`PreciseLocationService`, type `location`, quiet "Checking your location…" notification) for the precise check. "Where am I now" for new areas comes from one fix (no initial trigger). State is saved in SharedPreferences after every event; `BootReceiver` re-adds geofences after a reboot or an app update. Notifications are posted natively in flutter_local_notifications' intent format (`SELECT_NOTIFICATION` + `notificationId`/`payload`/`actionId`), so Done/Snooze/tap reach Dart like time reminders; their buttons come from Dart (`actions` in each entry, ignored by iOS). Permission: "While using the app" (precise), then "Allow all the time" on Android's settings page. Needs Google Play services and **Location Accuracy** on (geofence error 1000 otherwise).

### 3.4 Account & devices
- **Several accounts since M16**, see 3.11. The first one (the **owner**) is created once with `POST /auth/setup` (setup page in the app). The server is public, so setup requires a long random **setup secret** set as a Vercel environment variable; without it, anyone could claim the account first. Setup is refused once an account exists.
- Each app install = a **device**. On first launch: enter server address, log in, give the device a name (pre-filled: "Windows PC", "Fedora Laptop", "iPhone"), device type is detected.
  - Changed in M6 (maintainer's choice, 2026-11-02): **signing in is optional**. The app opens straight to the tasks; a one-time banner and **Settings → Sync → Connect to your server** open the sign-in screen (server address, username, password, device name; a "First time? Create the account" link adds the setup secret and calls `/auth/setup`). Data already on a device is uploaded and merged when it first connects. Signing out revokes the device and keeps local data.
  - **Main device** (maintainer's request, 2026-11-02): the first device to sign in is the main device and manages the account's devices. Only it can remove or rename other devices and pass the role on (Settings → Sync → Devices → ⋯ → Make main device). Any device can rename itself and sign out. If the main device signs out or is removed, the most recently seen device takes over; if it is lost, any device can take the role with the account password ("Make this the main device"). Server rules in `docs/sync-api.md`.
- Server issues a per-device token (revocable). Store tokens securely (Windows Credential Manager / libsecret / iOS Keychain via `flutter_secure_storage`).
- **Settings → Devices:** list devices (name, type, last seen), rename, remove/revoke.
- New devices are added to "Notify on devices" for tasks that use the default "All devices" (store "all" as a flag, not as a list, so new devices are included automatically).
- Passwords hashed with a strong algorithm (argon2id or bcrypt). Rate-limit login, with the counters stored in the database (serverless functions keep no memory between requests).

### 3.5 Settings
- Theme: System / Light / Dark
- Language: English / Arabic (switches layout to RTL)
- Week starts on: Sunday (default) / Saturday / Monday
- Tapping a task with subtasks (M13, device-only): Open details and show subtasks (default) / Show subtasks only (an arrow on the row opens the details) / Open details only.
- Open details of a new task (1.5.0, device-only, on by default): a task added from the quick-add field or the calendar opens its details right away (the panel on wide screens, a page on phones). Off: quick add keeps the focus for the next task, and the calendar doesn't open the new task.
- Time format: 12h / 24h
- Default reminder (e.g., none / at due time / 15 min before) — M4: added when a task first gets a due time and has no reminders; synced.
- Default snooze durations — M4: pick up to 3 of 5/10/15/30/60/120 min (default 5/15/60); device-only. Plus the all-day reminder time and, on desktop, keep running in background / start on login.
- Default location radius (30 m)
- Saved places
- Categories (add, rename, color, delete)
- Server: address, connection status, last sync, "Sync now", log out
- Devices (see 3.4)
- Export / import data as JSON (backup)
- About (version, license, GitHub link)

### 3.7 Assistants (M11)
- **Siri (iPhone)**, English and Arabic, without opening the app: "Add a task in Taskwise" (Siri asks for the title), "Add a task with a date in Taskwise" (then "When is it due?"; a day alone is all-day), "What's on my list in Taskwise" (today's and overdue tasks). Apple allows no free text inside the phrase and requires the app's name in it.
- How it works (maintainer's choice, 2026-11-12: add quietly, without opening the app): App Intents in `app/ios/Runner/AssistantIntents.swift`. Native code never writes the database. Siri appends to an **inbox** file (`AssistantStore.swift`, ids are UUID v7 and become the task ids); Dart moves the entries in through `TaskRepository.createTask` at start, on resume, when Siri adds while the app runs, and in the background sync (`app/lib/assistant/assistant_sync.dart`), adding the default reminder to timed ones. Dart writes a **snapshot** of open tasks due within 7 days plus overdue ones (`buildAssistantSnapshot` in shared); Siri filters it by its own "today".
- **Android:** a static "New task" shortcut (long-press the icon → quick add focused) and a share target (`ACTION_SEND text/plain`: first line or subject = title, the rest = notes, "Added …" with Open). `AssistantIntents.kt` in the local plugin; channel `taskwise/assistant`, same methods on both phones.
- **Gemini:** not possible yet (AppFunctions for Gemini is in a closed preview, Android 16+). See "Notes for later". User guide: `docs/assistants.md`.

### 3.8 Updates inside the app (M12)
- Maintainer's choices (2026-11-12): **ask, then install** (daily check, banner, one tap), **signed updates**, one commit for M11 + M12 released as 1.1.0 (the last manual install).
- Check: `GET api.github.com/repos/Krkr8/taskwise/releases/latest` (published releases only) at start + 15 s and when 20 h have passed, if "Check for updates automatically" is on (device setting); Settings → About → Check for updates. Versions compared as semver (`AppVersion` in shared).
- Safety: the release workflow writes `SHA256SUMS` and an Ed25519 `SHA256SUMS.sig` (`tool/sign_release.sh`, secret `UPDATE_SIGNING_KEY`, checked against the app's key); the app verifies the signature with the built-in public key (`app/lib/update/update_key.dart`, package `cryptography`), then the file's SHA-256, before installing. A verified download is kept for a retry (Android permission, Cancel).
- Install (`app/lib/update/update_installer.dart`): Windows: a PowerShell helper (robocopy, no deletes) after Taskwise quits; Linux AppImage: rename over `$APPIMAGE`; Linux tar.gz: swap `~/.local/share/taskwise`; both restart through a detached `sh` that waits for the old process (single instance). Android: `PackageInstaller` session (`AppUpdater.kt`, `REQUEST_INSTALL_PACKAGES`). iPhone and source builds: notice + release page (`url_launcher`). Each release also has `sidestore-source.json` for SideStore. Guide: `docs/updates.md`.
- **Windows setup program (M34):** `taskwise-<v>-windows-x64-setup.exe`, Inno Setup, `app/windows/installer/taskwise.iss`; built with the zip by `tool/package_windows.ps1`. For the user only, always in `%LOCALAPPDATA%\Programs\Taskwise` (where the zip's guide puts it), English and Arabic. The app keeps updating itself **from the zip**, for both kinds of install; the helper then writes the new version into Windows' list of installed apps. Setup and uninstall end a running Taskwise themselves, because its window only hides to the tray. Uninstalling removes files by name and what Taskwise and its packages put in the registry, and keeps the tasks unless the person says otherwise (default No; a silent uninstall never asks). Not code-signed: that costs money or an identity check, and could show the maintainer's name.

### 3.9 Web app (M14)
- Design: `docs/superpowers/specs/2026-11-27-web-app-design.md`, plan `docs/superpowers/plans/2026-11-27-m14-web-app.md`. User guide: `docs/web-app.md`.
- The same Flutter app as a web build under `/app/` of a public Vercel site (`web/site/` home page in English and Arabic, built by `web/build_site.sh`, checked by `web/test_site.sh`, deployed by `.github/workflows/web.yml` when a release is published). Address: **https://taskwise-web.vercel.app** (Vercel project `taskwise-app`; `taskwise-app.vercel.app` was taken), also the repository's website field and the repository variable `WEB_APP_URL`. Treat it as permanent (browser data belongs to one address).
- It is a `web` device (`DeviceType.web`). Sign-in asks for the server's address (`#server=<url>` pre-fills it; `?server=` too). The sync server allows browsers (CORS, any origin, no cookies) from 1.3.0.
- Brutal and Lapis only. Storage is the browser's (drift on wasm, OPFS where the browser has it). Own service worker (`app/web/sw.js`): starts offline after one visit; a "New version, Reload" bar. iPhone Safari shows the Add to Home Screen guide first; a bar warns when the browser keeps nothing; a start error screen if the database files don't load. Signing out on the web asks "Also remove my tasks from this browser" (ticked): it empties the browser's database and stored log, then reloads. Settings → Notifications says reminders don't ring in the browser yet, and "Notify on" marks browsers "(no reminders yet)".
- Not on the web: reminders and notifications (M15: Web Push), location reminders, Siri and shortcuts, background sync, in-app updates.
- Code: `AppTarget` (`app/lib/platform/app_target.dart`) replaces `Platform` checks; browser-only code behind `if (dart.library.js_interop)` conditional imports.

### 3.10 Web reminders (M15)
- Design: `docs/superpowers/specs/2026-11-27-web-app-design.md` §7.4, plan `docs/superpowers/plans/2026-11-27-m15-web-reminders.md`. Guides: `docs/web-app.md` (user), `docs/self-hosting.md` (VAPID keys).
- How it works: a browser turns notifications on in Settings → Notifications (permission, then a Web Push subscription with the server's public VAPID key, `GET /api/v1/push/key`). The apps (phones and desktop, and the web app itself) compute a **push plan** for each web device (the reminders in the next 60 days, at most 500, with the title and a text, only for tasks that notify on that device) and upload it (`app/lib/notifications/push_plan_uploader.dart`) when it changes. The server keeps the plans in tables and queues one Vercel Queues message per item (topic `taskwise-push`, `delaySeconds`, up to about 7 days ahead; the daily job queues the rest). The queue consumer (`server/api/push-delivery.ts`) re-checks the item (queues can't cancel), sends it with `web-push` and the service worker (`app/web/sw.js`) shows the notification; a tap opens the task. On Docker or Node there is no queue: a timer checks for due items every 30 seconds.
- **Done and Snooze (M30):** each push carries a signed token for its one reminder, which the service worker sends to `POST /push/act`; it works while the app is closed. Snooze waits the shortest of the chosen lengths. Done on an encrypted account, or for a later date of a repeating task, opens the task instead.
- **The server plans reminders itself (M30)** for tasks it changed: Claude's, and Done. `server/src/push/plan.ts` repeats the rules in `shared/`; both are tested against `shared/test/fixtures/push_plan.json`. Not for encrypted accounts.
- Limits: iPhones and Safari show no buttons on a web notification; location reminders don't fire on the web; the server needs three VAPID env vars (without them the server works as before and the web app says reminders aren't set up); on an iPhone only the Home Screen app can get notifications (iOS 16.4+).

### 3.11 Friends' accounts (M16)
- Plan: `docs/superpowers/plans/2026-12-09-m16-m17-friends-and-iphone-location.md`. Guides: `docs/friends.md` (people you invite), `docs/self-hosting.md` (the owner), API in `docs/sync-api.md`.
- Maintainer's choices (2026-12-09): invite links, no open sign-up; password reset by a link; everyone's tasks are private; managed from the owner's app (Settings → Sync → **People**), not from a dashboard; optional end-to-end encryption later, as its own milestone (M18).
- **Server:** every row has an `account_id`; account 1 is the owner; the device token alone decides the account. Usernames ignore case. `MAX_ACCOUNTS` (default 20). Links are 32 random bytes, stored as SHA-256, one use: an invite lasts 7 days, a reset 24 hours. Paused accounts get `403 account_paused` (the app keeps its token); removed ones are signed out and deleted after 30 days.
- **Links** look like `<web app>#server=<url>&invite=<token>` (or `reset=`): the part after `#` never reaches the web host. The web app opens them; the other apps paste them (Connect → I have a link). On iPhone Safari the Home Screen guide copies the invite first, because the Home Screen app has its own storage.
- **Signing in as someone else** on a device with another account's tasks asks first: remove them from the device, add them, or cancel (`LocalDataChoice`, device-only setting `sync_data_owner`).
- **Fewer requests:** a sync with nothing to send is one request (`GET /sync?include=account`), every minute while visible and every 5 minutes while hidden.
- **Backup on the owner's computer:** `cd server && npm run backup` (see `docs/self-hosting.md`).

### 3.12 Location reminders on the iPhone (M17)
- A web page can't watch the location, so an Apple Shortcut on the iPhone opens `GET /api/v1/place/<token>` when the person arrives at a saved place or leaves it, and the server pushes that place's reminders. Guide: `docs/iphone-location-reminders.md`, and in the app `ui/shared/location/iphone_shortcut_guide_page.dart` (EN + AR; offered once when a location reminder is added on an iPhone, then in Settings → Location reminders).
- The texts come from the apps like the push plan (`PUT /push/places/:deviceId`, from any device and any time zone, only when changed): open tasks at **saved** places that notify on that web device. A spot without a saved place has no shortcut.
- Server: `place_links` (token hash, last call, last send) and `place_items` (migration 7). At most 10 notifications per call and one round per 30 minutes per link; a call with nothing to send doesn't use up the round; `HEAD` does nothing; paused accounts get nothing; revoking a device deletes its links. Link addresses are never logged (Vercel's own request log, which only the server's owner sees, does contain them).
- The Shortcut's button names are from Apple's iOS 27 guide plus other websites (Confirm Before Run), untested on a device.

### 3.13 Optional encryption (M18)
- Plan: `docs/superpowers/plans/2026-12-09-m18-encryption.md`. For people, and how it works: `docs/encryption.md`. API: `docs/sync-api.md`.
- Maintainer's choices (2026-12-09): a setting per person, off by default, with an encryption key they pick. No "approve on your old device": typing the key once does the same.
- Reading a record, the server sees only its id, time, deleted mark and (for a subtask, reminder or tag link) which task it belongs to. A device that has seen its account encrypted never sends readable tasks on the server's word; it stops and asks.

### 3.14 Lists (M19)
- Design for M19-M21: `docs/superpowers/specs/2026-12-09-lists-design.md`; plan: `docs/superpowers/plans/2026-12-09-m19-lists.md`. Maintainer's choices (2026-12-09): a Lists tab, on by default and hideable per device (Settings → Tasks); each person has their own lists; reminders and showing in the task list only when turned on. Lessons come in M20, photos (Cloudflare R2) in M21.
- Five list types: series, anime, films, watch later and custom (check boxes). Series and anime have seasons and episodes, "S2 · E5" progress with +1, a status, half-star ratings (stored 1-10) for the show, each season and each episode; episodes are stored only when rated or noted. Films have a date watched, rewatches and a collection with a part. Watch later has a priority, "Pick something for me" and "Start watching" (moves the item to a series, anime or films list). Stats: episodes this month, hours watched, average rating. Search across all lists.
- Sync: four record types `list`, `listItem`, `listPart`, `watchLog` in the server's generic records table (no migration). `GET /sync` answers the `types` it accepts; an app holds back types an older server doesn't list. Older apps skip the new types. Sealed by encryption like tasks; in the backup file.
- A continuing series (day, time, daily/weekly/monthly) with its reminder on becomes an in-memory task + reminder with id `list:<itemId>` for the existing planners (this device and web push); it has no Done button, opens the item, and never shows in the task list. An item counts only while its list is live.
- Screens are built once in `app/lib/ui/shared/lists/`; each design gives a `ListsSkin` (Brutal: ticket stubs, by Opus 5.5; Lapis: planner sheets with an index edge, by Codex; Slate: stacked folios, by Antigravity; Classic: by Antigravity).

- **Since 2.0.0** (maintainer's rework, 2026-12-10): series, anime and films are cards straight on the Lists tab (filter chips All/Anime/Series/Films/Watch later; added with **Add**), stored on one hidden list per type. A show's page lists each season's episodes: tick (marks that one and all earlier ones), rate per episode, switch season, mark season watched; season and whole-show episode averages. Watch later lists keep names with a kind, a priority and notes; Pick for me lives there and Start watching makes a card. No checklist type (old ones show as Watch later), no stats, no +1 button. Adding a series or anime asks for its seasons and episodes per season, a film for its parts (a film's parts are listed like episodes when there's more than one); the counts are chips on the page that edit them, and Completed ticks every episode (asked for on 2026-12-11).

### 3.15 Lessons (M20)
- Plan: `docs/superpowers/plans/2026-12-09-m20-lessons.md` (design in the Lists spec). Maintainer's choice on approval (2026-12-09): the defaults are editable ("Make the default changeable"): a synced Lesson defaults page sets the grading system new semesters start with, each system's pass mark and grades, and the absence limit and class reminder new subjects start with; what already exists keeps its own copy.
- Lessons are a card on the Lists tab, not a list type (1.9.0 would show an unknown type as a plain list). Semesters (dates, colour, total credits, grading), subjects (credits, weekly class times with a room, absence limit, class reminder), class marks (attended, absent, cancelled), lectures (status Attended → Studied → Revised, links, notes) and grade items (kind, score, full mark; an exam when it has a date, with its own reminder).
- Grading: Custom (marks only), Bologna (A 90 … E 50 pass, FX and F fail) or Semester (credit-weighted average; Excellent 90, Very good 80, Good 70, Fair 60, Pass 50, Fail). Pass mark and grades editable per semester. "What do I need?" over the ungraded items. Absences count every class of the semester minus the cancelled ones; the bar warns at 80% of the limit and at the limit.
- Sync: five record types `semester`, `subject`, `classMark`, `lecture`, `gradeItem` (no server migration); sealed by encryption, in the backup file. Classes are computed; only marks are stored (derived ids).
- Classes and exams use `list:class:…` and `list:exam:…` ids for reminders (this device and web push; a cancelled class doesn't ring), the calendar (with a filter: everything, tasks only, one semester) and the opt-in Today strip (Settings → Tasks → "Show lessons in Tasks", off by default). They never become tasks.
- Also: delete a season of a series or an anime (rating, notes and rated episodes; progress stays).

- **Since 2.0.0:** named Semesters. Subjects have no lectures and the add screen has no reminder (it stays on the subject's page, which opens after adding). A **Classes this week** section in the Tasks tab (after Today) lists this week's classes with labelled Attended/Absent/Cancelled buttons; marked ones stay until the week ends. Tapping a class in the calendar shows the same buttons. The Today strip keeps only episodes and exams.

### 3.16 Photos (M21)
- Plan: `docs/superpowers/plans/2026-12-09-m21-photos.md` (design in the Lists spec). Setup: `docs/photos.md`. A list item can have its own photo (a poster, a cover), added on its page; it shows on the item page and as a thumbnail in the lists and search. No online movie database.
- Each photo is shrunk on the device to a 600 px wide JPEG (at most 1800 px tall; quality 82 down to 50, then smaller, until it's at most 80 KB) with a 120 px thumbnail (about 4 KB; list rows download only that), and stored in S3 storage (Cloudflare R2 for the maintainer's server; any S3 service for self-hosters). The server keeps the storage keys and hands out 15-minute links; a `photos` table (migration 10) counts each account's bytes against a quota (`PHOTO_QUOTA_MB`, default 250). Without storage set up, the apps don't offer photos.
- Safety (asked for on 2026-12-10): upload links sign the length and `application/octet-stream`; a device confirms an upload (`POST /photos/{id}/done`, the server counts what's stored) and unconfirmed photos go after a day (migration 11); download links need the encryption key header; 1,200 photo links per account per 10 minutes; pictures over 52 million pixels are refused from their header; a changed photo keeps the old one until the new one is up (`replaces`, schema 9) and puts it back if the new one doesn't fit; `server/test/s3-live.test.ts` checks a real storage.
- `ListItem.photoId` names the photo; the bytes never go through the sync. Each device keeps a cache and an outbox of uploads and deletes (local tables, schema 8). With encryption, the photo is sealed on the device before upload; turning encryption on or off re-uploads every photo under a new id. A deleted item's photo is deleted 10 minutes later (Undo cancels it). A removed account's photos are deleted by the daily job. Not in the backup file.

- **Since 2.0.0** there is no way to add a photo (the maintainer felt it didn't suit the app); photos already there show and can be removed, and everything behind them stays.

### 3.17 Claude connector (M24)
- Guide for people and for the rollout: `docs/claude-connector.md`. How it's built: `docs/architecture.md`. A remote MCP server at `<server>/mcp` inside the sync server, so that Claude can read and, if allowed, change the signed-in person's tasks. No app release is needed.
- Maintainer's choices (2026-12-18): only the owner's account at first (`MCP_ACCOUNTS=1`); Claude may delete tasks, as a soft delete with restore; a web page for disconnecting is enough (since M30 the app has a page too, see below); tasks, subtasks, time reminders, repeats, categories and tags, no Lists or Semesters in the first version.
- **Off by default:** without `MCP_PUBLIC_URL` the new addresses don't exist. Friends on the same server notice nothing either way.
- **Sign-in:** OAuth 2.1 with PKCE on the server's own page (English and Arabic), with the Taskwise username and password and the choice Read only or Read and change. Only Claude, Claude Code and (since M25) a local AI bot are known as clients. Tokens are stored as hashes; a password change, pausing, removing and the disconnect page end access at once.
- **Encrypted accounts are refused**, because the server can't read them.
- **Lists (M33a, 2026-12-27):** series, anime, films and Watch later, with 9 more tools (3 read, 6 that change). Maintainer's choice: the sign-in page asks with a box, "Lists and semesters too" (for the lists the scopes `lists:read` and `lists:write`), so connections from before keep only the tasks until they are connected again. The program has to ask for the scopes, also the local AI's. **Semesters (M33b, 2026-12-27):** 12 more tools (3 read, 9 that change) for semesters, subjects, class times, attendance, exams and grades, with scopes of their own (`semesters:read`, `semesters:write`) behind the same box, which always names exactly what the program asks for. New ones start from the person's Lesson defaults. Photos, colours, the order by hand and old checklists' ticks stay in the app.
- 14 tools for tasks: 4 read (`get_overview`, `list_tasks`, `get_task`, `list_categories_and_tags`) and 10 that change. Completing a repeating task makes the same next copy, with the same ids, as the apps.
- **Connected assistants (M30):** Settings → Sync lists the account's connections (Claude or Local AI, read only or read and change, last used) and ends one. The row shows only where the connector is on and open to the account; on an encrypted account the page says why nothing can connect.
- Packages: `@modelcontextprotocol/server` 2.4.0 (2.5 and 2.6 were under two weeks old) and `zod` 4.6.7.

### 3.18 Asking for an invite (M27)
- "Ask for an invite" on the sign-in page: the server's address, a name and an email address. The server emails the owner (`INVITE_REQUESTS_TO`), whose reply goes straight to the person; the owner makes the link in People as always.
- Maintainer's choices (2026-12-26): email only, no list of requests in the app and nothing stored on the server; Resend sends the emails; the form is in the app, not on a web page of its own.
- Off without `RESEND_API_KEY` and `INVITE_REQUESTS_TO`; the app then says to ask the person directly. The owner's address is never shown to anyone. 3 requests an hour per IP address, 20 a day in total.

### 3.19 Adding a device (M28)
- On a signed-in device: Settings → Sync → Devices → Add a device shows a QR code and a one-use link for 10 minutes. The new device opens it and asks; the first one shows its name and says yes or no. The API: `docs/sync-api.md`, "Adding a device".
- Maintainer's choice (2026-12-26): the old device approves, and nothing is signed in before that. Both devices have to be online. Any signed-in device can add one, not only the main device.
- **Safety:** the link alone lets nobody in. It takes one asking device, and both devices show the same 4-digit number, so that someone else who got hold of the link is noticed. The new device's token starts working at the yes; the server keeps only hashes. Leaving either page ends the link. The link carries the username, so a server can't tell the new device whose tasks are on it.
- An encrypted account still needs its key typed on the new device: the key isn't in the link.
- The camera is the phone's own (it opens the web app, which can copy the link for the installed app); the app has no scanner, which would need the camera permission and a large package.

### 3.20 Dates in quick add, and search (M29)
- "Math homework tomorrow 5pm" and "واجب الرياضيات غدا الساعة ٥ مساء" add "Math homework" and "واجب الرياضيات", due tomorrow at 17:00, in every design. The date shows under the field before Enter, with a × that keeps the words in the title.
- **What is read:** today, tonight, tomorrow, the day after tomorrow; weekdays (the coming one, never today; "next Friday" is the next week's); next week and next month (their first day); in 3 days/weeks/months/hours/minutes; 26 December, Dec 26th 2027, 2026-12-26; 5pm, 17:30, at 5, noon. Arabic has the same, with both sets of month names, Arabic digits, and بكرة and باجر. Numbers like 5/6 are left alone: the day and the month can't be told apart.
- **Careful on purpose:** the words count only at the end of the line, or the plain ones at its start; the other half (the time or the date) may then stand in the middle. "Every Monday", "food for tomorrow", "Black Friday" and "صلاة الجمعة" stay titles. "At 5" is 17:00, "at 9" is 9:00, or 21:00 if it's for today and 9:00 has passed. A time without a date is today's, or tomorrow's once it has passed. No repeats and no reminders are read.
- A task that gets its time this way, or by adding it at an hour in the calendar, gets the default reminder (3.5), as one that gets its time in the details always did.
- **Search** ignores how Arabic is spelled (أ/ا, ة/ه, ى/ي, vowel marks, digits), for tasks and in the Lists tab, and looks in the names of subtasks and tags too.

### 3.21 Import from other apps (M31)
- Settings → Backup → **Import from another app** reads files of **Todoist** (a project's CSV), **Google Tasks** (Takeout's Tasks.json) and **calendars** (.ics), several at once. The app tells by the content which it is. Everything happens on the device; nothing is sent anywhere. Unzipping is left to the person.
- A preview shows the tasks before anything is added. Finished tasks come only if a switch is on. After adding there is Undo. Importing the same file again adds nothing twice, also from another device: each task's id comes from the file.
- **Todoist:** the project (the file's name) becomes the category; labels and sections become tags; indented tasks become subtasks; the description, comments and deadline go into the notes. Dates are words ("every other Monday at 9:00"); one that can't be read stays in the notes, and the page says how many.
- **Google Tasks:** lists become categories. The export has only the day, not the time, and no repeats.
- **Calendars:** to-dos and coming events become tasks with their time in this device's time zone, their repeats as far as ours can say them (3.4), and their reminders. Past and cancelled events, and single moved dates of a repeating event, are left out, and the page says how many.
- A task with a time and no reminder in the file gets the default reminder (3.5).

### 3.22 Order, links and shortcuts (M32)
- **My order** is a sort option. Each open task has a handle to drag it by; screen readers get "Move up" and "Move down" instead. A task moves only within its section (Today, Tomorrow …): the sections still come from the dates. New tasks come last, and a repeating task's next copy keeps the place. Finished tasks stay in the order they were finished.
- The order syncs (the task's `position`). Which sort option is on stays per device, as before. An app before 2.1.0 drops the place of a task it changes.
- **Links:** web addresses in the notes of a task, a list item or a subject show as buttons under the text and open in the browser. Only http, https and `www.` addresses.
- **Keyboard shortcuts** of Lapis work in Classic and Slate too: Ctrl+N, Ctrl+F, Ctrl+1 to 4, Esc.
- **Calendar:** holding a finger on a task for half a second picks it up, to drop it on another day. A swipe still scrolls.
- **Location reminders** ring at every visit, as before, or with two switches in the map picker:
  - **Only once:** after it rang it stays in the task as "Has rung" and is no longer watched; saving it again uses it once more. A repeating task's next copy rings again.
  - **Certain hours:** from one time to another in the device's own time, also past midnight. Arriving or leaving at other times is used up without a reminder: someone who came home at noon isn't reminded at five.
  - Both are kept on Android, in the iPhone's (unreleased) native code, and by the server for the iPhone's Shortcut. On an encrypted account the server can't read them, so the Shortcut reminds at every visit; the guide says so.
  - An app before 2.1.0 ignores both, and drops them when it changes the reminder.

### 3.6 Design
- Simple and clean. Light and dark mode with a single accent color (user can pick from ~6 accents — nice to have).
- Material 3 base, rounded corners, generous spacing, good typography. Use a font that supports Arabic well (e.g., Noto Sans + Noto Sans Arabic, or IBM Plex Sans Arabic).
- **Designs (M8):** four complete designs, picked per device in Settings → Appearance → Design. Each has its own screens (`app/lib/ui/designs/<name>/`, see `docs/architecture.md`); screenshots in `design/<name>/`.
  - **Classic:** the original (teal, Noto Sans + Noto Sans Arabic).
  - **Lapis** (Opus 5.5): ink blue on cool grey, saffron for "today", a wide desktop side bar with keyboard shortcuts; IBM Plex Sans Arabic.
  - **Slate & Indigo** (Gemini 3.8 Flash): indigo, cards, a daily progress bar; Noto fonts.
  - **Brutal** (Opus 5.5, neo-brutalism, **the default**): cream paper, 2 px ink outlines, hard shadows, flat yellow/tomato/lilac/mint/cobalt blocks; dark mode is "warm charcoal"; Space Grotesk + Alexandria. The app icon is Brutal's.
- **Simple hover animations** on desktop: subtle background/elevation change on task rows and buttons (~150 ms), smooth check animation when completing a task, gentle slide/fade for panels. Respect "reduce motion" settings.
- Responsive: phone layout (bottom nav: Tasks / Calendar / Lists / Settings), desktop layout (side nav + optional detail panel).
- Accessible: proper contrast in both themes, readable sizes, screen-reader labels.

---

## 4. Sync design

- **Local-first:** every device has its full local SQLite DB and works offline. Sync is background and automatic.
- Every record (task, subtask, reminder, category, place, setting) has: `id` (UUID v4/v7), `updatedAt` (hybrid logical clock or server-assigned sequence), `deleted` flag, `updatedByDevice`.
- Server keeps a monotonically increasing **change sequence number**. Clients:
  - **Push:** send all local changes since last successful push.
  - **Pull:** `GET /sync?since=<seq>` returns all changes after that sequence.
- Conflict rule: **last write wins per record** (good enough: one person, one device at a time). Keep it simple, but structure code so field-level merge could be added later.
- Tombstones: deleted records sync as `deleted=true`; a daily cron job purges tombstones older than 90 days.
- Sync triggers: app start/resume, after any local change (debounced ~2 s), every 1–2 min while app open, iOS background refresh, iOS geofence wake (if quick), manual "Sync now".
- After each pull, each device **rebuilds its scheduled local notifications** for tasks targeted at that device (cancel stale ones, schedule new ones; iOS has a 64 pending-notification limit — schedule the soonest 64 and refresh on sync/app open).
- Device-only settings (theme, language, etc.) can be local; shared data (categories, places, week start) syncs. Decide per setting and document it.
  - Decided in M6: **synced** settings are week start and the default reminder. **Device-only**: theme, language, time format, snooze options, all-day reminder time, the desktop background options, and the sync bookkeeping (server address, last pulled sequence number).
- How M6 implements it (2026-11-02):
  - An **outbox** table (`sync_outbox`, schema v2) is filled by SQLite triggers on every synced table, so no write can forget to queue itself; the v1→v2 migration queues all existing rows.
  - `SyncEngine` (`app/lib/sync/`) pushes the outbox in batches of 500, pulls pages until up to date (same last-write-wins rule as the server; an unpushed newer local edit is kept), handles `410` with a full resync, and copies the device list from `GET /devices`. `SyncController` runs it at start, on resume, 2 s after a local change, every minute and on "Sync now"; a revoked token shows "Signed out".
  - The token is kept with `flutter_secure_storage` (Credential Manager / GNOME keyring / iOS Keychain).
  - **Android (M10):** the same `workmanager` task runs about every 30 minutes with a network (`ExistingPeriodicWorkPolicy.update`).
  - **iOS background refresh (M7):** `workmanager` runs a background-refresh task (`io.github.krkr8.taskwise.sync`) in a second Flutter engine when iOS allows it: one sync, then the time notifications and the watched places are re-planned (`app/lib/background/background_sync.dart`). The token is stored "after first unlock" so it can be read while the phone is locked (older tokens are moved over on the next read). Location events themselves need no sync: they are handled natively.
- API: JSON over HTTPS, versioned (`/api/v1/...`), token auth in header. Endpoints at minimum: `POST /auth/login`, `POST /auth/setup`, `GET/POST /sync`, `GET/PATCH/DELETE /devices`, `GET /health`. Documented in `docs/sync-api.md`, with JSON fixtures in `shared/test/fixtures/` tested on both sides.
- The server is public on the internet (Vercel always serves HTTPS). Every endpoint except `/health`, `/auth/login` and `/auth/setup` requires a valid device token.
- Server backups: the database provider's own backups, plus a daily cron export of all records, keeping the last N. Each device also holds a full copy of the data (local-first), and JSON export is available.

---

## 5. Milestones

Each milestone ends with: tests passing, commit + push, Progress Log updated, and test instructions given to the maintainer.

### M0 — Project setup
- Check/install tools on Fedora: Flutter SDK (Linux desktop deps: clang, cmake, ninja, gtk3-devel, etc.), Git, GitHub CLI. Give the maintainer exact `dnf` commands; don't run `sudo` commands without asking.
- Create repo structure (`app`, `server`, `shared`, `docs`), license, README, `.gitignore`, analysis options, formatting.
- Basic GitHub Actions: analyze + tests on every push.
- **Done when:** `flutter run -d linux` shows a placeholder home screen; CI is green.

### M1 — Core app (local only)
- Data model + drift DB in `shared`/`app` (tasks, subtasks, categories, tags, reminders, places, devices, settings) with migrations.
- List view, quick add, task detail/edit, complete/uncomplete, delete (with undo snackbar), subtasks, priority, categories, search & filters.
- Settings: theme (light/dark/system), language EN/AR with RTL, week start, time format.
- Design system: colors, typography, spacing, hover animations, responsive layout.
- **Done when:** maintainer can fully manage tasks on Fedora, in both languages and themes; unit tests for model logic.

### M2 — Build pipeline for all platforms (de-risk iOS early)
- GitHub Actions: build Windows (.zip or MSIX/installer), Linux (tar.gz; AppImage or RPM nice to have), and **unsigned iOS .ipa** on a macOS runner. Upload as artifacts / release on tag.
- Configure iOS project: bundle ID, display name, icon placeholder, Info.plist permissions, background modes.
- Write `docs/install-ios-sidestore.md` (step-by-step for a beginner, Windows or Linux based), `docs/install-windows.md`, `docs/install-linux.md`.
- Confirm (and write down) which capabilities work with a free Apple ID.
- **Done when:** the maintainer has the M1 app running on Windows machine, Linux machine, and iPhone.

### M3 — Weekly calendar view + recurrence
- Weekly view per 3.2 (respects week-start setting and RTL).
- Monthly view per 3.2 (added 2026-10-30 at the maintainer's request).
- Recurrence rules per 3.1, with editor UI and solid tests (DST, month ends, leap years, "2nd Tuesday", timezone Asia/Baghdad and others).
- **Done when:** repeating tasks show correctly in list and week view on all devices.

### M4 — Time reminders & notifications
- Time reminders (absolute + relative, multiple per task), scheduling engine in `shared` (pure, tested), platform notification layer.
- Notification actions Done / Snooze where supported; tapping a notification opens the task.
- iOS 64-pending limit handling; reschedule on app start and data change.
- Windows: notifications even when the window is closed → minimize to system tray + start on login option. Linux (GNOME): same, with a background/autostart option (document GNOME tray limitations; use a background mode if no tray).
- **Done when:** reminders fire reliably on all three devices (maintainer tests with a list you provide).

### M5 — Sync server
- First, verify the current free limits of Vercel Hobby and the database (Turso preferred, Neon as fallback), and tell the maintainer.
- Replace the Dart placeholder in `server/` with a TypeScript + Hono server per sections 2 and 4: setup (with setup secret), login with rate limiting, devices, sync endpoints, hosted database with migrations, logging, Vercel Cron job (tombstone purge, daily backup export). Configuration only through environment variables (database URL and token, setup secret); never commit secrets.
- Write `docs/sync-api.md` and the shared JSON fixtures in `shared/test/fixtures/`; contract tests on both sides (Dart and TypeScript) load the same fixtures.
- Integration tests for the sync protocol against a local SQLite/libSQL database.
- The same server code also runs as a plain Node server with a Dockerfile (for self-hosters).
- CI: add a Node job that type-checks and tests the server.
- `docs/server-setup-vercel.md`: beginner steps from Fedora (create Vercel and database accounts, install the `vercel` CLI, set environment variables, deploy, find the server address).
- **Done when:** the server is deployed on Vercel and `GET /api/v1/health` works over HTTPS from the Linux machine and from the iPhone on mobile data.

### M6 — Client sync + accounts + device targeting
- First-launch flow: server address → login → name device. Secure token storage.
- Sync engine per section 4, sync status indicator, "Sync now", offline queue.
- Settings → Devices (list, rename, revoke).
- "Notify on devices" selector on tasks (default All), and each device only schedules notifications for tasks targeted at it.
- **Done when:** a task created on any device appears on the others within ~1–2 minutes, and device targeting works.

### M7 — Location reminders (iPhone)
- Map place picker (search + pin + radius circle preview), saved places management (works on all devices).
- iOS geofencing per section 3.3 (outer 150 m region + precise check for 30 m, arrive/leave, 20-region limit handling, debounce).
- Permission flow and explanations (EN/AR).
- Desktop: show location reminders read-only-trigger (editable, but never fire).
- Give the maintainer a real-world test plan (walk away from/to home, etc.) and a debug screen showing monitored regions and last events.
- **Done when:** arrive and leave reminders fire on the iPhone at ~30 m, with the app closed.

### M8 — Design, polish & open-source readiness
- **Start by asking the maintainer for their design idea** (they asked for a design milestone on 2026-10-30 and have an idea ready). Plan the redesign with them before anything else in this milestone.
- Animation polish, empty states, onboarding hints, app icon, accent colors.
- JSON export/import, error handling, logs viewer.
- Performance check (1,000+ tasks).
- README with screenshots, CONTRIBUTING, self-hosting guide, versioned GitHub Releases.
- **Done when:** maintainer signs off.

### M9 — Linux AppImage
- Asked for by the maintainer on 2026-11-07 (after M8): an AppImage that runs on Debian/Ubuntu and Arch too. The tar.gz with `install.sh` stays.
- Built on Ubuntu 22.04 (glibc 2.35) in the release workflow by `tool/package_appimage.sh` (pinned appimagetool 1.9.1 and type2 runtime 20251108, SHA-256 checked). Bundles libsecret; GTK 3, Mesa and glibc come from the system. `patchelf` gives bundled libraries `$ORIGIN` as RUNPATH.
- "Start when I log in" points at `$APPIMAGE`, not the temporary mount.
- `tool/appimage_smoke_test.sh` starts the AppImage in podman on Debian 12, Ubuntu 22.04/24.04 and Arch.
- **Done when:** the AppImage starts on those four and on Fedora.

### M10 — Android
- Asked for by the maintainer on 2026-11-07: an Android app with everything the iPhone has, location reminders included (native Kotlin, same rules as iOS). Tested on the emulator only (no Android phone).
- **Done when:** the release APK runs on the emulator: time reminders with the app closed, sync, backup, and arrive/leave reminders on a simulated walk.

### M11 — Siri and Android shortcuts
- Asked for by the maintainer on 2026-11-12: talk to Taskwise through a phone assistant. Research: Siri works through App Intents (no entitlement, so it should work with free signing; to be confirmed on the iPhone); Gemini can't call third-party apps yet. Scope chosen: Siri (add, add with a date, what's due; EN + AR) and on Android the "New task" shortcut and "Share to Taskwise". Details in 3.7.
- **Done when:** the tests pass (shared, app, Swift on Linux, Kotlin), the Android shortcut and share work on the emulator, and Siri adds and reads tasks on the maintainer's iPhone.

### M12 — In-app updates
- Asked for by the maintainer on 2026-11-12: install updates from inside the app on every platform. Possible on Windows, Linux and Android; the iPhone gets a notice (iOS apps can't install apps) and a SideStore source. Details in 3.8.
- **Done when:** tests pass (signature, tampering, Linux installers on real files), a real update works on the Android emulator, the 1.1.0 release is signed by the workflow, and later the maintainer updates Windows and Linux from 1.1.0 to the next version with one tap.

### M13 — Unfolding subtasks, Skip, missed repeats
- Asked for by the maintainer on 2026-11-18 (with a sketch of the subtask tree). Four design agents made a mockup per design (`design/m13/<design>.html`), approved as they are. Design: `docs/superpowers/specs/2026-11-18-m13-subtasks-skip-repeats-design.md`; plan: `docs/superpowers/plans/2026-11-18-m13-subtasks-skip-repeats.md`. Details in 3.1 and 3.5.
- **Done when:** tests pass (shared, server, app in every design), the design tour shows the tree and the skipped look in every design, and 1.2.0 is published as an in-app update.

### M16 — Friends' accounts
- Asked for by the maintainer on 2026-12-09: friends without a technical background should be able to make accounts. The native iPhone app leaves the releases in the same version. Details in 3.11.
- **Done when:** tests pass (including the isolation tests and the live test with two people), the live database is migrated with its rows intact, and the maintainer has invited someone.

### M17 — Location reminders on the iPhone web app
- A website can't watch the location, so an Apple Shortcut calls a private link when the person arrives or leaves, and the server sends the notification. A guide in the app (EN + AR) shows how to set it up.
- **Done when:** tests pass and the maintainer has followed the guide on their iPhone.

### M18 — Optional encryption
- Asked for on 2026-12-09 with M16: each person can choose to encrypt their tasks with a key only they know. Plus what was left: remembered sorting, dragging in the calendar, the banner's gap on phones. Details in 3.13.
- **Done when:** tests pass (including an account that turns it on and off in a real browser), nothing readable is left in an encrypted account's database, and 1.8.0 is published.

### M19 — Lists
- Asked for on 2026-12-09: lists for what friends watch (series, anime, films), what to watch later, and their own check lists, with ratings, progress and reminders for continuing series. Details in 3.14.
- **Done when:** tests pass (shared, server, app in every design, the live test with lists), the design tour shows the Lists screens in every design, a continuing-series reminder fires on Linux, Android and the web, and 1.9.0 is built as a draft release.

### M20 — Lessons
- Asked for on 2026-12-09 with M19: semesters, subjects, attendance, lectures, grades and exams for the maintainer's friends who study. Details in 3.15.
- **Done when:** tests pass (shared, server, app in every design, the live test with a semester), the design tour shows the Lessons screens in every design, class and exam reminders fire on Linux, Android and the web (and a cancelled class doesn't), and 1.10.0 is built as a draft release.

### M21 — Photos
- Asked for on 2026-12-09 with M19: a photo of your own for a list item, stored on Cloudflare R2. Details in 3.16.
- **Done when:** tests pass (shared, server, app in every design, the live test with a photo), a photo added on one device shows on another (Linux, Android, the web app), sealed when encryption is on, the design tour shows photos in every design, and 1.11.0 is built as a draft release. Production photos need the maintainer's R2 keys.
- **2.0.0 rework (2026-12-10):** asked for after the maintainer used the web app on their phone: title cards and an episode list instead of nested lists, Watch later with kinds, Semesters with a Classes this week section in Tasks, no lectures, no stats, no checklist type, no adding photos; plus Linux starting hidden, subtasks-only on phones and the web app's Back. Plan: `docs/superpowers/plans/2026-12-10-2-0-0-rework.md`.

### M24 — Claude connector
- Asked for on 2026-12-18: claude.ai should read and manage the signed-in person's tasks through a custom connector, without changing anything for the friends on the same server. Details in 3.17.
- **Done when:** the existing server tests pass unedited with the connector off and on, the isolation tests run every tool, both sides pass the repeat fixtures, Claude Code and claude.ai have used every tool, the live database is migrated with its rows intact, and the maintainer's own Claude is connected.

### M25 — Local AI bot
- Asked for on 2026-12-19: an AI bot running on the person's own computer should be able to read and change tasks through the connector. A fixed client `taskwise-local-ai` with `http://127.0.0.1:<any port>/callback`, its own words on the sign-in page, and a disconnect page that ends Claude's or the bot's connections alone. No migration, no new setting, no app release. Guide: "Connect a local AI bot" in `docs/claude-connector.md`.
- **Done when:** the old server tests pass unedited, Claude's sign-in page is unchanged, and a local AI bot has read and changed a task while Claude stays connected.

### M26 to M35 — Improvements from the project review
- Asked for on 2026-12-26 after a review of the whole project: one milestone and one pull request per stage, which the maintainer merges. The stages, what was decided and what was turned down: `docs/superpowers/plans/2026-12-26-m26-m35-review-improvements.md`.
- **M26 Safety fixes, done when:** a test with one clock behind shows the lost edit and passes with the fix, for every kind of record; a nightly copy can be imported in the app, sealed or not; the setup secret has a rate limit; CI builds the Windows and Linux apps.
- **M27 Ask for an invite, done when:** a request from the sign-in page arrives in the owner's mailbox and a reply goes to the person; a server without the settings, or an older one, says so in the app; the server stores and logs nothing about the person; the limits have tests.
- **M28 Add a device, done when:** a second device gets in with the link and a yes, and not without one; the contract fixture, the isolation tests and the live test go through it; the migration leaves every row as it was on a copy of the live database.
- **M29 Faster adding and finding, done when:** the lines in `shared/test/logic/quick_add_test.dart` (English and Arabic, also those that must stay titles) give the expected tasks; every design shows the date before the task is added; search finds a subtask, a tag and another Arabic spelling.
- **M30 Reminders and assistants, done when** (two pull requests): **(a)** the app lists what is connected and ends one connection at once, nobody sees another account's, and Android asks for a background sync every 15 minutes; **(b)** a reminder in the browser has Done and Snooze, and a task that Claude adds or changes rings in the browser without a device syncing first.
- **M31 Import, done when:** files of all three kinds give the expected tasks in `shared/test/logic/task_import_test.dart`; the page shows them before adding, can undo it, and adds nothing twice; what can't be read is counted and kept in the notes.
- **M32 Order, links and shortcuts, done when** (two pull requests): **(a)** in every design a dragged task stays where it was dropped, also on another device; links in notes open; the shortcuts work in Classic and Slate; a finger moves a task to another day; **(b)** a location reminder can ring once, or only at certain hours, on Android and through the iPhone's Shortcut.
- **M33 Lists for Claude, done when** (two pull requests): **(a)** Claude reads and changes series, films and Watch later lists as the app itself would, only on connections where the person ticked the box, and new episodes ring in the browser without a device syncing first; **(b)** the same for semesters, classes and grades.
- **M34 Windows installer, done when:** on a real Windows, setup installs without admin rights, takes over a running 2.0.1 from the zip with its tasks, refuses to replace a newer version, and uninstalls everything but the tasks; the updates inside the app still work and show in Windows' list of apps; the zip is still released.


---

## 6. Maintainer's preferences (summary)
- The maintainer and people they invite; public, open source, self-hosted.
- Sync server hosted free on Vercel, reachable from anywhere over HTTPS; the maintainer doesn't maintain or secure servers. No server on the Windows machine.
- Location reminders on phones; default radius 30 m; arrive/leave selectable.
- Week starts Sunday by default, changeable in settings.
- English + Arabic, switchable in settings.
- Notifications on all devices by default, selectable per task.
- Simple design, light/dark mode, subtle hover animations. Several complete designs to choose from in Settings (Brutal by default); the maintainer accepted that screen changes may have to be made in each design.
- The maintainer is comfortable with the terminal but not a mobile developer — explain device-side steps clearly.

---

## 7. Progress Log

### Where we left off (2026-12-28, M34 Windows installer)
- **Status for a new chat:** M26 to M35 are approved, one or two pull requests each (see the M26 entry below). M26 to M34 are merged. They are in **2.1.0** (build 33): the release workflow builds it as a draft, and the maintainer tries it and publishes it. How to release: `CONTRIBUTING.md`, "Releases".
- **M34:** section 3.8, "Windows setup program". No server change, no migration, no new package in the app. `tool/package_windows.ps1` makes the zip and the setup program for both `release.yml` and `ci.yml`, so CI tests what is released.
- **Checked:** 1022 app tests pass, 9 are skipped. 482 shared tests pass, 11 are skipped. The analyzer is clean. On GitHub's Windows runner, `tool/test_windows_installer.ps1` passes: setup over the running 2.0.1 zip, an update by the helper, an older setup (refused), uninstalling, a fresh install. In the Windows 11 VM, clicked through by hand: SmartScreen's warning, setup in English and Arabic, Taskwise in the tray, Cancel, uninstalling with both answers about the tasks. The release workflow, run by hand, makes both files.
- **Not checked:** the warning a browser may show for the download, and a PC with Smart App Control on. Both come from Taskwise not being code-signed.
- **Next:** M35, upkeep (README and changelog, SPEC's old log in its own file, accessibility tests, a version in `/health`).

### Earlier (2026-12-27, M33b semesters for Claude)
- **M33, second half:** section 3.17, "Semesters". No migration and no new package. The rules are in `server/src/mcp/lessons.ts` and checked against the app's with `shared/test/fixtures/lessons.json`; the live test goes through the real app and the real server in both directions.
- **Checked on the Fedora laptop:** 1020 app tests pass, 9 are skipped. 482 shared tests pass, 11 are skipped. 637 server tests pass, 7 are skipped. The live test passes. None fail. The analyzer is clean. Pictures of the sign-in page and of Connected assistants (all four designs), in English and Arabic, were looked at.
- **Not checked:** Claude itself, or a local AI bot, with the new permission.
- **For the maintainer:** disconnect Claude under Settings → Sync → Connected assistants and connect it again with the box ticked. The local AI bot's program has to ask for the new scopes.

### Earlier (2026-12-27, M33a lists for Claude)
- **M33, first half:** section 3.17, "Lists". No migration and no new package. The rules are in `server/src/mcp/lists.ts` and checked against the app's with `shared/test/fixtures/lists.json`; the live test goes through the real app and the real server in both directions.
- **Checked on the Fedora laptop:** 1018 app tests pass, 8 are skipped. 463 shared tests pass, 11 are skipped. 602 server tests pass, 7 are skipped. The live test passes. None fail. The analyzer is clean. Pictures of the sign-in page and of Connected assistants (all four designs), in English and Arabic, were looked at.

### Earlier (2026-12-27, M28 add a device)
- **M28:** section 3.19. **Migration 13** adds the table `device_links` and changes nothing else (`migrations.test.ts` compares every other table before and after). New package in the app: `qr` 4.0.1 (pure Dart, by a Dart team member), which only makes the pattern; the app draws it.
- **Migration tried (2026-12-27):** on a copy of a fresh backup of the live database. Every row of every table was identical afterwards, and only the empty `device_links` was new.
- **Checked on the Fedora laptop:** 1016 app tests pass, 7 are skipped. 451 shared tests pass, 11 are skipped. 564 server tests pass, 7 are skipped. The live test passes, with a device added through the real server. None fail. The analyzer is clean.
- **Not checked:** two real devices with a real camera.

### Earlier (2026-12-27, M32b location reminders)
- **M32, second half:** section 3.22, location reminders. The app's own database goes to schema 11 (`once`, `rang_at`, `from_minutes`, `until_minutes` on reminders); no server migration and no new package. An app that is updated pulls everything once more.
- **Checked on the Fedora laptop:** 996 app tests pass, 6 are skipped. 442 shared tests pass, 11 are skipped. 539 server tests pass, 7 are skipped. The 26 Kotlin and 29 Swift tests and the walk simulator pass. None fail. The analyzer is clean. On the Android emulator, with a simulated position, an "Only once" reminder rang, showed "Has rung" after the app was opened, and stayed silent at the next visit; the database of an installed 1.10.0 was upgraded. Pictures of the picker and the task page in all four designs, in English and Arabic, were looked at. **Not tried** on a real phone, or with a real iPhone Shortcut.

### Earlier (2026-12-27, M32a order, links and shortcuts)
- **M32, first half:** section 3.22. The app's own database goes to schema 10 (`tasks.position`); no server migration and no new package. An app that is updated pulls everything once more.
- **Also fixed:** in Lapis the shortcuts stopped working after a click outside a text field.
- **Checked on the Fedora laptop:** 978 app tests pass, 6 are skipped. 437 shared tests pass, 11 are skipped. 531 server tests pass, 7 are skipped. None fail. The analyzer is clean. Pictures of the list and the links in all four designs, in English and Arabic, were looked at. Not tried on a real phone or with two real devices.

### Earlier (2026-12-27, M31 import)
- **M31:** section 3.21. No migration, no new package, and the server is unchanged. The readers are in `shared/lib/src/logic/task_import/`, adding and undoing in `app/lib/data/task_importer.dart`.
- **Checked on the Windows PC:** 941 app tests pass, 6 are skipped, and `openssl_signature_test` fails as before. 428 shared tests pass, 11 are skipped. The analyzer is clean. Pictures of the page in all four designs, in English and Arabic, were looked at. **Not tried with files really exported** from Todoist, Google or a calendar: the tests' files follow the formats' descriptions.

### Earlier (2026-12-27, M30b browser reminders)
- **M30, second half:** section 3.10 (Done and Snooze, the server's own plan). No migration and no new package.
- **Checked on the Windows PC:** 930 app tests pass, 6 are skipped, and the same 2 as below fail. 378 shared tests pass, 11 are skipped. 529 server tests pass, 7 are skipped, and the 2 that need Linux fail. The analyzer is clean. Not tried in a real browser, where the buttons come from the operating system.

### Earlier (2026-12-26, M30a connected assistants)
- **M30, first half:** `GET` and `DELETE /assistants`, the page Settings → Sync → Connected assistants (3.17), and Android's background sync every 15 minutes instead of 30. No migration and no new package.
- **Checked on the Windows PC:** 922 app tests pass, 6 are skipped, and 2 fail (`openssl_signature_test` and "Settings → About checks for updates"), which fail there without the change too; one more failed on the busy computer (a file still in use) and passes alone. 494 server tests pass, 7 are skipped, and the 2 that need Linux fail. The analyzer is clean. Pictures of the page in all four designs, in English and Arabic, were looked at. Not tried with a real connection.

### Earlier (2026-12-26, M29 faster adding and finding)
- **M29:** section 3.20. No migration and no new package. `readQuickAdd` and `foldText` in `shared/`; the four designs' quick-add fields share `QuickAddEntry` (`ui/shared/tasks/add_task.dart`), and their four copies of the calendar's "Add a task on" are one.
- **Also fixed:** a task added at an hour in the calendar didn't get the default reminder.
- **Checked on the Windows PC:** 916 app tests pass, 6 are skipped, and 2 fail (`openssl_signature_test` and "Settings → About checks for updates"), which fail there without the change too. 368 shared tests pass, 11 are skipped. The analyzer is clean. The server is unchanged. Pictures of the new field in all four designs, in English and Arabic, were looked at. Not tried on a real phone.

### Earlier (2026-12-26, M27 ask for an invite)
- M27's branch `m27-ask-for-an-invite` stands on M26's.
- **M27:** section 3.18. No database migration and no new package. The limits of photo links and Claude's calls now use the same helper (`countRequest`).
- **The maintainer still has to** set up Resend and put `RESEND_API_KEY` and `INVITE_REQUESTS_TO` in Vercel (`docs/self-hosting.md`, "Let people ask for an invite"). Until then the app says that the server doesn't take requests.
- **Also fixed:** two tests of the encrypted reminder plan failed on a busy computer, because they took the plan sent before encryption was on for the one after.
- **Checked on the same Windows PC as M26:** 906 app tests (897 before) and 488 server tests (476 before); the same four fail there because of Windows.
- **Not checked:** a real email through Resend.

### Earlier (2026-12-26, M26 safety fixes)
- **Status for a new chat:** the maintainer approved a plan of ten stages, M26 to M35 (`docs/superpowers/plans/2026-12-26-m26-m35-review-improvements.md`). **Ask before adding any feature that isn't in it.** One pull request per stage; the maintainer merges, and the next stage starts without waiting. M26 is built, on the branch `m26-safety-fixes`.
- **M26:** edits are stamped after the version they change (`RepositoryBase.edited`), so a device whose clock is behind doesn't lose them; `npm run nightly` saves a nightly copy as a file the app imports; a rate limit on `/auth/setup`; hono, @hono/node-server, vite, ws, cross-spawn and a nested zod updated; Dependabot; third-party GitHub Actions pinned to commits; CI builds Windows and Linux, and runs once per pull request.
- **Left as it is:** `minimatch` 10 (through `@vercel/queue`) has two moderate warnings and no fixed version it accepts. It only compares our own file patterns.
- **Checked on a Windows PC** (without a C++ compiler, so with the tray's native build left out): 897 app tests (883 before), 476 server tests (472 before), 244 shared; the analyzer and the type check. Four tests fail there with and without this change, because of Windows itself: `openssl_signature_test`, Settings → About in `app_test`, and two server tests that need `/tmp` or delete an open database file. CI on the pull request runs everything else.
- **Not checked:** two real devices with different clocks, `npm run nightly` against the live database, and a real import of a nightly copy.

### Earlier (2026-12-19, M25 local AI bot)
- **Status for a new chat:** M25 is built, and the connector is on in production. The apps are unchanged.
- **Checked:** 474 server tests (+7 live storage tests skipped), the old ones unedited, and the type check. With the built server on a throwaway local database: a real sign-in in Chrome back to `127.0.0.1`, `list_tasks`, and disconnecting the bot alone while a connection with Claude Code's client id went on working (made by a script, not by Claude Code itself). On the live server: both sign-in pages, and Claude still connected after the deployment. Reviewed by its author only.
- **Not checked:** a real bot signing in to the live server, and the app's tests (the app is unchanged).
- **Decided (2026-12-19):** only Claude and the local AI bot may connect. Opening the connector to any MCP app was considered and turned down, because a stranger's app could then ask for access on the real sign-in page.
- **Next, for the maintainer:** sign the bot in as Read only, disconnect only the bot, see that Claude still works, and connect it again with changes. To take it out: disconnect it first, then revert.

### Earlier (2026-12-18, M24 Claude connector)
- **Status for a new chat:** the Claude connector (3.17) is built on the branch `m24-claude-connector`: steps 1 to 5 of its plan (switch and sign-in, read tools, write tools, repeats, docs and reviews). The maintainer approved merging and deploying it **with the connector off** on 2026-12-18. Whether it is on: `POST <server>/mcp` answers 404 when off, 401 when on. The apps are unchanged.
- **Checked:** 457 server tests with the connector off (+7 live storage tests skipped). With it forced on, 456 pass, and the only one failing is the connector's own test that its addresses don't exist when it is off. The existing tests are unedited. 255 shared tests (some only run in certain time zones), both sides on the same repeat fixtures. Migration 12 rehearsed on a local copy of the production database (backup of 2026-12-18): every old table identical, three new empty ones. The old server also runs on an upgraded database. Claude Code signed in and used all 14 tools on a throwaway local server (before the review fixes below, which have tests).
- **Reviews (2026-12-18):** a code review (7 findings) and a security review (nothing exploitable) of the whole branch. Fixed, with tests: two changes at the same moment could undo each other; calls at the same moment could make a tag or category twice; paging skipped tasks that Claude changed in between; many calls in one request counted as one; an idle stream could stay open after disconnecting; the name of a reminder's place was sent although the guide said it wasn't; answers about a reopened repeating task, and repeats on a finished task.
- **Left as they are:** a replaced refresh token still works for 60 seconds, so that a retry doesn't end the connection; an empty `MCP_ACCOUNTS` means every account; reminders Claude adds ring only after a device has synced; completing a repeating task with roughly 500 or more subtasks, tags and reminders fails without saving anything.
- **Not checked:** claude.ai itself (it can't reach a local server), MCP Inspector (not downloaded), the app's live two-device sync test and the app's own tests (the app is unchanged).
- **Next, for the maintainer to decide:** turning the connector on for their own account (step 5 of the rollout in `docs/claude-connector.md`: `MCP_PUBLIC_URL` and `MCP_ACCOUNTS=1`, then redeploy), and connecting Claude. Their account must not be encrypted then.

### Earlier (2026-12-11, 2.0.1 security fix)
- **M23 Import security fix (2026-12-11, 2.0.1 build 32, asked for by the maintainer: "check the import feature if it lets a code injection"):** a backup or a pulled `setting` record could write any key, including `sync_server_url` (the next start would send the device token there) and `this_device_id`, and was marked synced so it spread to the other devices. Now `SettingKeys.synced` lists the four shared keys; `RecordCodec.accepts` gates the backup import and the sync pull, `write` refuses others, and `read` hides device-only settings from push and export. `_put` asserts its flag matches the list. The default place radius is clamped on read. Checked and fine: SQL (parameterised; table names from a fixed map), Windows toasts (XML-escaped by the plugin), the web page and service worker (no HTML sinks, ids URL-encoded), photos (server-signed URLs, no file paths from ids), the updater's commands (signed release only), `#server=` (pre-fills the sign-in form only). Tests: `backup_test.dart` and `sync_engine_test.dart` ("…can only change the settings that sync").
- **M22 Leaner and faster (2026-12-11, build 31, still 2.0.0, asked for by the maintainer):** the Lists tab and its search build only what's on screen (Lists tab 5× faster with 400 titles, no slow frames left); the fonts are cut down by `tool/subset_fonts.sh` (4.4 → 2.6 MB; the design tour's 416 screenshots identical) and moved from pubspec `fonts:` to assets loaded per design (`DesignFonts`, `shownDesignProvider`), so the web downloads only the chosen design's; the map picker and photo shrinking are deferred on the web; the location picker, reminder editor and places page are shared by all designs (Brutal passes `BrutalPickerLook`), Lapis uses Classic's toolbar; dead code from 1.9/1.10 removed (stats, lecture editor, +1 episode, next season, 43 texts); 14 one-item providers auto-dispose. Before/after numbers and the web start script (`tool/web_startup.mjs`) in `docs/performance.md`. Also fixed: a font file failing to load gave an uncaught error; a flaky encryption test (base64 could contain the title).
- **Status for a new chat:** after using the web app on their phone, the maintainer asked for a rework of Lists and Lessons, still as **2.0.0** (plan: `docs/superpowers/plans/2026-12-10-2-0-0-rework.md`). Anime, series and films are cards on the Lists tab (hidden per-type "shelf" lists), each with an episode list (tick, rate, switch season, mark season watched, season and show averages); Watch later lists hold names with a kind, Pick for me and Start watching; no checklist type, no stats, no way to add photos (existing ones show and can be removed). Lessons are Semesters; subjects have no lectures and no reminder on the add screen, and the subject page opens after adding. A **Classes this week** section in the Tasks tab with labelled Attended/Absent/Cancelled buttons; classes can be marked from the calendar. Also: Linux starts hidden on login, phones open a task's subtasks on tap by default, and the web app's Back (and the iPhone's edge swipe) goes back inside the app.
- **Follow-up (2026-12-11, build 29):** adding a series or anime asks for its seasons and episodes per season, a film for its number of parts (a film series' parts are listed and rated like episodes; the maintainer picked parts over no counts); the counts are editable chips on the show's page (fewer seasons deletes the last ones, with Undo); Completed ticks every episode. A film's old Collection/Part fields show only where filled in.
- **Design fixes (2026-12-11, build 30, from the maintainer's iPhone screenshots):** the grade rows of the semester editor overlapped their labels and the Semester grades showed their keys ("veryGood"); fixed, and the design tour now also shoots the new-title dialog, the semester editor, the defaults page and the subject, class time and grade item editors (which showed two more cut texts, also fixed).
- **Release state:** 2.0.1 (build 32, the import fix) was **published on 2026-12-11** at the maintainer's request and is the latest release; the web site runs it. (CI's Android job hit Maven Central's 429 rate limit twice; a re-run 20 minutes later passed.)
- **Checked:** 873 app tests (+6 skipped), 217 shared, 293 server; the web build in headless Chrome (Back closes a dialog, then the page, and the app stays; the in-app back arrow takes the history entry back too); a Linux release build started with `--hidden` in an isolated home creates no window (Wayland log), and without it one. Design screenshots of every design in `design/` (10-lists, 11-list, 12-list-item, 12b-episodes, 06b-calendar-class, 16-tasks-classes). Not checked on real hardware: the iPhone edge swipe (Safari's gesture can't be tested here; the history part was checked in headless Chrome).
- **Invite and reset links (asked by the maintainer):** an invite counts as used once someone finishes making an account with it (opening it doesn't count; it lasts 7 days); a password link once the new password is saved (it lasts 24 hours).
- **Next:** nothing pending; wait for the maintainer's next request. The old drafts (v0.6.1, v0.7.0, v1.6.0, v1.7.0) were deleted at their request (tags kept).

### Earlier (2026-12-10, M21)
- **Status for a new chat:** **M21 (Photos) was built as 2.0.0** (2026-12-10; the maintainer chose 2.0.0 instead of 1.11.0, whose draft and tag were deleted, as was the old 1.7.1 draft). One photo per list item (a poster or cover), shrunk on the device (600 px wide, JPEG), shown on the item page and as a thumbnail in the list, in all four designs, English and Arabic. Photos are stored in S3-compatible storage (Cloudflare R2 in production) through 15-minute signed links; 250 MB per account (`PHOTO_QUOTA_MB`). With encryption on, photos are sealed on the device and re-sealed when the key changes. A deleted item's photo goes from the server 10 minutes later (Undo cancels). Photos aren't in the backup file. The production server runs migration 10 (the `photos` table; backup taken and the migration run on a copy first, counts equal).
- **Photos are on in production (2026-12-10):** the maintainer made the R2 bucket and its CORS rule; the keys came through the private secret box, are kept in `~/.config/taskwise/server-secrets.env`, and the five `PHOTOS_S3_…` variables are on the Vercel server project (production only; `PHOTO_QUOTA_MB` left at its default, 250). The server redeployed; `test/s3-live.test.ts` passes 7/7 against R2. The R2 token can read and write objects only, so a CORS change is made by the maintainer in the Cloudflare dashboard.
- **Checked:** 285 server tests, 203 shared, 839 app tests (+6 skipped); the live two-device test with a local server and local S3 (SeaweedFS in podman), including a photo moved, removed, and re-sealed when encryption is turned on (a device without the key sees it locked); the real web app in two headless Chrome profiles with strict CORS (a photo added in one shows in the other); the Android emulator (a photo picked from Downloads uploaded, the web's photo shown). An independent whole-branch review by Codex (gpt-6-luna): three findings fixed (a re-asked smaller size could free quota; changing or re-sealing a photo near a full space could lose it; a server without photos was asked every 30 s). Deferred small things: a never-finished upload stays counted, download links don't need the key header, upload links don't sign a content type, failed storage deletes of a removed account aren't retried, a locked device shows a photo as missing instead of locked. Screenshots in `design/` (11-list, 12-list-item).
- **Known limit:** an item deleted on an older app (1.10.0 or older) keeps its photo on the server, counted in the 250 MB (in the CHANGELOG).
- **Second round (2026-12-10, asked for by the maintainer after the review):** compression (a size target of 80 KB, and 120 px thumbnails that list rows download alone), more security tests, and every deferred finding fixed: a device confirms an upload and the server counts what's stored (unconfirmed photos go after a day, migration 11); upload links sign the content type; download links need the encryption key; removed accounts wait until their photos are deleted from storage; a locked device shows a lock; a changed photo keeps the old one until the new one is up and puts it back if the new one doesn't fit (schema 9); 1,200 photo links per account per 10 minutes; pictures over 52 MP refused before they're read; damaged photos show the placeholder; photo logs carry no ids or addresses. Checked: 293 server tests (+7 live storage tests, all passing against SeaweedFS: changed links, links that ran out, wrong length or type, no or forged signature, other websites), 203 shared, 863 app tests (+6 skipped), the live two-device test, and the real web app in two Chrome profiles (the list loads only the thumbnail).
- **The maintainer tests only once the app is finished**: 2.0.0 is that point. Their checklist covers Lists, Lessons and Photos on each device, plus the iPhone Shortcut guide from 1.7.0, which nobody has tried yet.
- **Next:** the milestones agreed for the friends (M19 to M21) are done; next to be chosen with the maintainer.

### Earlier (2026-12-09, M20)
- **Status for a new chat:** **M20 (Lessons, 1.10.0) is published** (2026-12-09, together with 1.9.0; 1.10.0 is the latest release), and the web site redeployed with it. Lessons on the Lists tab: semesters, subjects with weekly classes and attendance (Attended, Absent, Cancelled), lectures, grades (Custom, Bologna, Semester) with "What do I need?", exams, class and exam reminders, editable synced Lesson defaults; classes and exams in the calendar with a filter, and an opt-in Today strip (Settings → Tasks). Also: delete a season. Brutal's Lessons bar by Opus 5.5; Classic, Lapis and Slate's by Opus 5.5 too (Antigravity's quota ran out mid-task; Slate's unfinished bar was taken over). The production server takes the five new record types (no migration; backup taken first).
- **Checked:** 267 server tests, 202 shared, 787 app tests (+4 skipped); the live test with a semester (two devices, delete and Undo); an independent whole-branch review by a fresh Opus 5.5 (one important finding fixed: a device updated from an older app now pulls everything again, so it gets the lessons and lists it skipped; a clock-skew Undo fix too). A class reminder fired as a real GNOME notification on time and opened the subject, and a cancelled class at the same time didn't ring. On the Android emulator, with the app closed, a background sync set an exam reminder; it rang on time ("Final: …", "Exam: Today, 9:22 PM") and opened the subject. The released Windows build (draft 1.10.0) in the Windows 11 VM: signed in, showed the semester and today's class, marked it (synced to the server) and showed the class in the calendar. The installed 1.5.0 Linux app still syncs with the new production server. Performance with 2,000 tasks and 16 subjects: no slow frames (`docs/performance.md`). Screenshots of the Lessons screens in all four designs in `design/`.
- **Web push checked after publishing** (Chrome, local server, the 1.10.0 web build): a class and an exam arrived as notifications ("Class: Today, …", "Exam: Today, …") with their `list:class:`/`list:exam:` ids, and a class cancelled for today was left out of the plan (next week's stays). The maintainer can still check it on the iPhone.
- **Next:** M21 (Photos on Cloudflare R2), when the maintainer wants it.

### Earlier (2026-12-09, M19)
- **Status for a new chat:** **M19 (Lists, 1.9.0) is published** (2026-12-09, together with 1.10.0). A Lists tab (on by default, hideable in Settings → Tasks) with series, anime, films, watch later and custom lists, seasons and episodes with half-star ratings, continuing-series reminders, stats, search, in all four designs (Brutal by Opus 5.5, Lapis by Codex and finished by Claude after Codex's usage limit, Slate and Classic by Antigravity). The production server takes the four new record types (no migration; backup taken first). Also fixed: the phones' background sync stopped before setting reminders from other devices (date names weren't loaded without the app on screen).
- **Checked:** 264 server tests, 182 shared, 710 app tests (+4 skipped), the live test with lists, an independent review of the lists sync and reminders by an OpenAI model (two findings fixed). A continuing series' reminder fired on Linux (real GNOME notification, "Open" only, opens the show), on the Android emulator with the app closed after a background sync (tapping it opens the show), and as web push in Chrome; the web app showed the lists. The installed 1.5.0 Linux app still syncs with the new server. Performance with 300 items in a list: 0 slow frames (`docs/performance.md`).
- **The three deferred small things are fixed too** (the draft was rebuilt): after a server is swapped for an older one, the same sync still sends the tasks (it fell back only on the next sync); a delete's time is placed after every earlier change to what it removes, so Undo never brings back something deleted in the same millisecond; a series reminder says "Comes out: Today, 8:00 PM" instead of "Due: …" (seen in a real GNOME notification). 714 app tests.
- **Still open:** no "delete a season" yet (an episode with no rating and no note is removed); can come with M20.
- **Next:** M20 (Lessons) and M21 (Photos on Cloudflare R2), as in `docs/superpowers/specs/2026-12-09-lists-design.md`, when the maintainer wants them.

### Earlier (2026-12-09, 1.8.1)
- **Status for a new chat:** **1.8.1 is published** with the four encryption items left over from M18: devices that have seen their account fully sealed refuse readable records unless they carry their sealed copy (`encCopy`, kept while turning off); turning off removes a sealed record that doesn't open and the device uploads its own copy; starting over is counted (`accounts.enc_resets`, migration 9) so a device that was away uploads what it has; a `file:` database uses `secure_delete`. Production runs migration 9 (backup and copy first, counts equal). Encryption is still off for the maintainer's account.
- **Checked:** 260 server tests, 167 shared, 640 app tests (+3 skipped), the live test against the real server, and the real web app against a local server with a file database (made-up and changed tasks refused, also in background sync; turning off with a damaged record; no titles left in the raw database file; a browser that was closed during a start-over uploads its tasks). The installed 1.5.0 Linux app still syncs with the new server.
- **Known limit:** a device that hasn't yet seen the account fully sealed, and every device once encryption is off, takes readable records as they come (`docs/encryption.md`).
- **Next:** to be chosen with the maintainer.

### Earlier (2026-12-09, M18)
- **Status for a new chat:** **M18 (optional encryption, 1.8.0) is published** (2026-12-09), and the web site redeployed with it. 1.8.0 contains 1.6.0, 1.7.0 and 1.7.1; those three stay drafts and must never be published. The production server runs migration 8 (two nullable columns on `accounts`; backup taken, run on a copy first, counts equal). Encryption is **off** for the maintainer's account.
- **Also in 1.8.0:** the sort order and collapsed sections are remembered per device, tasks can be dragged to another day in the calendar with a mouse, and the update banner no longer leaves a gap on phones (`TopBar` in `ui/shared/common/top_bar.dart`).
- **Checked:** 255 server tests, 167 shared, 636 app tests (+3 skipped); an independent review of the encryption by an OpenAI model and a final whole-branch review (one finding fixed: which person a device's tasks belong to now follows the typed username, not the server's answer). On a local server with an encrypted account: Chrome (two devices: turn on, interrupted turn-on finishes on reopening, the database holds no titles, wrong key refused, recovery code, edits both ways, a sealed web reminder shows its title, change key, turn off), WebKit with an iPhone user agent, Firefox, the Linux app (key kept in the keyring), the Android emulator (unlock and background sync) and the Windows VM (the 1.8.0 release build: unlock, pull, a new task uploaded sealed).
- **Still to do by the maintainer:** update every device to 1.8.0; try encryption on a test account first if you like (`docs/encryption.md`); the iPhone checks from M16 and M17 (invite, the Shortcut guide). Not tested on real hardware: an iPhone, a real Android phone, the Shortcut steps.
- **Known small gaps (deferred):** turning encryption off stops with an error while one record on the server can't be opened; old bytes may stay in the SQLite file and in Turso's own history after sealing; a server can still add made-up readable records (see `docs/encryption.md`, "Not covered").
- **Next:** to be chosen with the maintainer.

### Earlier (2026-12-09, M16 and M17)
- **Status for a new chat:** **M16 (friends' accounts, 1.6.0) and M17 (location reminders on the iPhone, 1.7.0) are built** and all are draft releases; the maintainer publishes them. The production server runs both (migrations 5 to 7, checked with a backup first). Invite links and the iPhone guide need the **published** releases, because the web site is deployed on publishing; publishing 1.7.1 alone is enough.
- **Checked:** 225 server tests, 167 shared, 548 app tests; the live test with two people; the invite/reset/pause/remove/undo flow in a real browser (English, Arabic, iPhone guide); an invite pasted into the Android app; a real 1.5.0 app syncing with the new server; an independent review for access across accounts.
- **Still to do by the maintainer:** publish, invite someone, and follow the iPhone guide on their iPhone. Nobody has tried the Shortcut steps yet; fix the guide's texts (`shortcut…` in the two `.arb` files and `docs/iphone-location-reminders.md`) from what they see.
- **1.7.1 (draft, publish this one; it contains 1.6.0 and 1.7.0):** tested in the maintainer's Windows 11 VM (update from 1.5.0, invite, account switch, change password, tray, reminders, Arabic). Found and fixed there: Done/Snooze did nothing on Windows (the plugin reports a button's own arguments as the payload), "Start on login" opened the window, the tray didn't slow syncing down, and on **every** platform local changes waited for the sync timer instead of going out after 2 s (drift doesn't see what triggers write; `AppDatabase.streamUpdateRules` now tells it).
- **Testing in the Windows VM:** libvirt domain `win11` (`qemu:///system`, 6 GB; not next to the emulator). Start it without touching its disk: `virsh dumpxml win11`, add `<transient/>` to the disk, make the interface `type='user'` (the guest then reaches a server on this laptop at `10.0.2.2`), and `virsh create` that file. Windows asks for its PIN: get it with the private secret box. The maintainer's own accounts are signed in there, so stay out of everything but Taskwise. Drive it with `virsh screenshot`, `virsh send-key` and QMP `input-send-event`.
- **Next:** M18, optional encryption, with its own plan.

### Earlier (2026-12-04)
- **Status for a new chat:** **1.5.0 adds "Open details of a new task"** (Settings → Tasks, device-only, on by default; a small feature asked for by the maintainer outside the milestones). Quick add (all four designs) and the calendar's add open the new task's details; with the setting off, quick add keeps the focus as before. Tests: 474 app tests (+1 skipped), shared 155, server 151. The integration helper `startApp` keeps the setting off so the location test can add tasks in a row. Memory, measured for this release (`docs/performance.md#memory`): the Linux release build uses about 220 MB resident (about 150 MB proportional) after start, the same as 1.4.0; with 2,000 tasks about 250–270 MB, and opening the details after adding tasks doesn't grow it. v1.5.0 is published (2026-12-04) and the web site redeployed with it. Still to do by the maintainer: update the devices and try the setting, and the M15 checks below.
- **Next:** to be chosen with the maintainer.

### Earlier (2026-11-28)
- **Status for a new chat:** **M15 (web reminders) is merged and tagged v1.4.0** (2026-11-28). The production server runs it (commit `684333c`) with the VAPID keys set (private key only in `~/.config/taskwise/server-secrets.env`). A live check on a server preview with a scratch database passed: a reminder due 2 minutes after the plan upload was delivered by Vercel Queues 1.7 s after its time, and an already-due one at once. Still to do by the maintainer: publish v1.3.0 and v1.4.0, update the other devices to 1.4.0 (they plan the browser's reminders), then the iPhone Home Screen test (Settings → Turn on notifications in this browser, a reminder 3 minutes ahead with the app closed) and a desktop browser test.
- **Next after M15:** to be chosen with the maintainer.

### Earlier (2026-11-27)
- **Status for a new chat:** **M14 (Taskwise on the web) is released as v1.3.0** (2026-11-27). Site: https://taskwise-web.vercel.app (home page; app at `/app/`). The Vercel project `taskwise-app` was created through the API; GitHub has the secrets `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID` and the variable `WEB_APP_URL`. The sync server redeployed itself from `main` and answers browsers (CORS checked live). The site deploys when the v1.3.0 release is **published**. To check by the maintainer: the home page, the web app on the iPhone (Home Screen), a desktop browser, Arabic and dark mode. Next: **M15, web reminders** (Web Push through Vercel Queues, design §7.4). v1.2.1 (Windows self-update fix) came before it.
- **Next: M15, web reminders** (Web Push through Vercel Queues; the web app has no reminders until then).
- **Before that:** **M13 (unfolding subtasks, Skip, missed repeats) is released as v1.2.0** (commit `M13: Unfolding subtasks, Skip and missed repeats`, 2026-11-18). Mockups per design in `design/m13/`, design doc and plan in `docs/superpowers/`. Built with design agents per design (Codex/Antigravity first, finished by Claude Sonnet agents) and a whole-branch review whose findings were fixed (sync gate and stamps for missed repeats, one overdue copy kept, live copies never overwritten). Next: the maintainer updates every device to 1.2.0 from inside the app (the first real in-app update, including the first Windows test) and tries the three features; the M13 known issues are listed below. Earlier still open: Siri on the iPhone and the 1.0.0 test results (tray menu, M9 and M10 checks).
- **Siri is unconfirmed on a free-signed install.** App Intents need no entitlement, so they should work, but nobody has reported it for sideloaded apps. If Siri doesn't see the commands after the steps in `docs/assistants.md`, check the release build log for "Extract App Intents Metadata" and whether iloader's re-signing keeps `Metadata.appintents` in the app bundle.
- **Android toolchain on the Linux machine:** Android builds need a full JDK 21: Eclipse Temurin 21 in `~/.local/jdk-21` (Fedora 45 has no JDK 21 package), set with `flutter config --jdk-dir`. Gradle on its own needs `JAVA_HOME=$HOME/.local/jdk-21` (the system has only a Java 25 runtime). `flutter config --enable-android` is on. The emulator is `Pixel_9_API_36` (google_apis, x86_64).
- **The repo is public** (2026-11-07). It was recreated on GitHub with a clean history: every commit is by `Krkr8` with the GitHub noreply email, and LICENSE says Krkr8. Don't put the maintainer's name, email or server address anywhere (commits, docs, the repo's homepage field). The docs say "the maintainer" and name no devices or server details. v0.6.0 is published (the earlier drafts were lost with the old repo). Vercel's GitHub app has access to the new repo, and pushes to `main` deploy again.
- v0.3.1 was confirmed on all devices (2026-11-05); v0.3.2 made the Undo bar fade after 5 seconds.
- **Things to watch in the M7 device test** (all untestable without the phone):
  - Region events with the app swiped away (iOS relaunches it in the background; `LocationReminderManager` starts in `AppDelegate`).
  - Precise updates started from the background need "Always" location access.
  - "Leave" fires after iOS reports leaving the ~100 m outer region (plus iOS's delay, often 20 s to 3 min), so usually 150-400 m from home on foot. The maintainer should know this; continuous tracking at home would drain the battery.
  - Background sync: iOS decides when it runs (rarely for a sideloaded app that's seldom opened). Settings → Sync's "Synced …" time shows whether it ran.
- **Server:** deployed on Vercel (Root Directory `server`, Node 24) with a Turso database. Pushes to `main` deploy automatically. The server address and secrets are only in the maintainer's `~/.config/taskwise/server-secrets.env` (never in the repo). The account exists.
- **Release files:** the release workflow builds drafts; Claude Code downloads them for the maintainer with `gh release download v<version> --dir ~/Downloads/taskwise-<version>`. The maintainer copies the Windows zip to the Windows machine (or downloads it from the draft release while signed in to GitHub), and installs the .ipa with iloader → Import IPA.
- **iPhone install:** with iloader only from the Linux machine (Way 1 in `docs/install-ios-sidestore.md`; SideStore sign-in is broken by Apple since 2026-10-12, error -80045). Refresh every 7 days with iloader → Import IPA.
- Running app tests on the Linux machine: take ccache off `PATH` (see `docs/dev-setup-fedora.md`), and re-run if a file fails with "Unable to connect to flutter_tester process" (or use `--concurrency=1`). The live sync test needs a local server: see the comment at the top of `app/test/sync/live_server_test.dart`.

| Milestone | Status | Date | Notes |
|---|---|---|---|
| M0 Project setup | ✅ Done | 2026-10-20 | Flutter 3.47.7 workspace (app/server/shared), placeholder screen, CI green. |
| M1 Core app | ✅ Done | 2026-10-20 | Local-only task manager: drift DB, list/quick add/details, subtasks, categories, tags, search/filter/sort, EN/AR with RTL, light/dark. 67 automated tests. Maintainer-tested on Fedora. |
| M2 Build pipeline | ✅ Done | 2026-10-30 | Release workflow builds Linux, Windows and unsigned iOS into a draft v0.1.0 release. Maintainer-tested on Fedora, Windows and iPhone. The iPhone app is installed with iloader from the Linux machine, because Apple blocks SideStore's own sign-in (-80045) since 2026-10-12. Also fixed from iPhone testing: tapping outside a text field (or scrolling) closes the keyboard, and selected Settings options use the accent colour. 69 automated tests. |
| M3 Calendar + recurrence | ✅ Done | 2026-10-30 | Calendar tab with week (7 day columns listing tasks, all-day first then by time) and month views on all platforms; repeating tasks (RRULE subset in `shared`, editor with presets and Custom, done copy + next occurrence with Undo); upcoming repeats shown faded in the calendar. Selected chips now clearly highlighted. 115 automated tests (shared tests run in 3 timezones in CI). |
| M4 Time reminders | ✅ Done | 2026-10-31 | Time reminders (relative + absolute, several per task, follow repeats), scheduling engine in `shared`, notifications with Done/Snooze/open, iOS 64-limit scheduling, desktop tray + single instance + start on login, notification settings. A real reminder fired on Fedora (GNOME) with Done/Snooze buttons. Closed by the maintainer on 2026-10-31 before device tests: **Windows and iPhone are untested** (see Where we left off). 138 automated tests. |
| M5 Sync server | ✅ Done | 2026-11-02 | TypeScript + Hono server in `server/` (Node 24): account setup with a setup secret, login (argon2id) with database-backed rate limiting, per-device tokens (SHA-256 stored, revocable), devices API, push/pull sync with last-write-wins and a change sequence, daily Vercel Cron (90-day tombstone purge with task children, 7 nightly backups in the database). Generic record store: the server doesn't interpret records. API in `docs/sync-api.md`; contract fixtures in `shared/test/fixtures/sync/` tested by both Dart and TypeScript. Runs on Vercel or Docker (built and run with Podman locally). Dart `server/` placeholder removed; CI has a Node job. Free limits checked 2026-10-31 (Vercel Hobby: 1 M invocations/month, cron daily; Turso Free: 5 GB, 500 M reads, 10 M writes). 228 automated tests (app 53, shared 106, server 69). Deployed on Vercel with Turso; health checked over HTTPS from the Linux machine and from the iPhone on mobile data. |
| M6 Client sync + devices | ✅ Done | 2026-11-03 | Optional sign-in from Settings (with account setup), one-time banner, sync engine (trigger-filled outbox, push/pull with last-write-wins, full resync on 410, device list), sync triggers (start, resume, 2 s after changes, every minute, Sync now), status icon, Settings → Sync and → Devices, sign out, "Notify on" per task with each device scheduling only its own reminders. Maintainer-tested v0.3.0: sync connects on Fedora, Windows and iPhone. Closed with the v0.3.1 fixes (Windows scrolling and tray Quit, iOS rescheduling bug, test-notification button, "time passed" reminders) and the **main device** (manages the other devices). Database schema v3. Live test: two app devices through the real TypeScript server (also in CI). 276 automated tests (app 85 incl. 1 live, shared 112, server 79). v0.3.1 confirmed by the maintainer on all devices (2026-11-05); v0.3.2 makes the Undo snackbar fade after 5 s. |
| M7 Location reminders | ✅ Done | 2026-11-06 | Map picker (flutter_map + OSM, Nominatim search behind a swappable `Geocoder`), saved places, location reminders on every device (Arrive / Leave, 30-500 m, fire every time, 30 min debounce), schema v4 (`reminders.label`). iPhone: native Swift geofencing (outer region + precise check, 20-region limit, debug screen), permission explanation and banner (EN/AR, Arabic `InfoPlist.strings`). iOS background refresh sync with `workmanager` 0.10.10; token readable after first unlock. New iOS CI workflow runs the Swift tests. 300 automated tests (app 102 + 1 live, shared 119, server 79) + 9 Swift tests. v0.4.1: `GeofenceEngine` + walk simulator, 3 geofencing bugs fixed, Linux integration test; 16 Swift tests. Closed by the maintainer without the iPhone walk test (skipped). |
| M8 Design + polish | ✅ Done | 2026-11-07 | Design tour screenshots; Opus/Gemini design contest; four designs selectable per device (Classic, Lapis, Slate & Indigo, Brutal default with warm charcoal dark mode); UI split into `ui/shared` + `ui/designs/<name>`; `docs/architecture.md`. v0.6.0: centred Settings, cloud button syncs, JSON backup export/import, logs viewer + error logging, 2,000-task performance test (Opus subagent) with lazy lists, README/CONTRIBUTING/self-hosting/CHANGELOG (Sonnet subagent), whole-word titles in the phone week view. 405 automated tests (app 207 + 1 live, shared 119, server 79) + 16 Swift tests; 3 Linux integration tests (location, design tour, performance). Signed off by the maintainer on 2026-11-07. |
| M9 Linux AppImage | ✅ Built (v0.6.1), maintainer test pending | 2026-11-07 | `taskwise-<v>-linux-x86_64.AppImage` next to the tar.gz, both built on Ubuntu 22.04. Bundles libsecret (RUNPATH fixed with patchelf, since plugins load it); pinned appimagetool and runtime. Start on login uses `$APPIMAGE`. Smoke test in podman: starts on Debian 12, Ubuntu 22.04, Ubuntu 24.04 and Arch; also run on Fedora with FUSE. Minimal Debian/Ubuntu installs need `libegl1 libgles2` (Flutter loads them; every desktop has them). 408 automated tests (app 210 + 1 live, shared 119, server 79). |
| M10 Android | ✅ Built (v0.7.0), emulator-tested | 2026-11-07 | Android app (minSdk 26, target 36), signed release APK from the release workflow (key `CN=Taskwise` in GitHub secrets and `~/.config/taskwise/`). `MobileNotifier` (iOS + Android, exact alarms via `USE_EXACT_ALARM`), WorkManager background sync, "Save to" export (`saveTextFile`). Location reminders in Kotlin (`app/packages/taskwise_android`): `GeofenceEngine.kt` port + `GeofencingClient` + precise-check foreground service + boot/update re-registration; 18 Kotlin tests incl. the walk simulator (8 walks, 300/300). `DeviceType.android` in shared and the server. Fixed on all platforms: Done on a set-time reminder of a one-off task opened it instead of ticking it off. Emulator (Pixel 9, Android 16, release build): time reminder on the minute with the app killed, Done/Snooze; fake walk with Google Maps keeping GPS on: Leave fired at 120 m, Arrive at 25 m, Done on a location notification ticked the task; geofences re-added after an app update; backup export/import; Back button. Not tested: sign-in/sync on Android (needs the maintainer's password), a real phone. 418 automated tests (app 211 + 1 live, shared 119, server 80) + 16 Swift + 18 Kotlin tests. |
| M11 Siri + Android shortcuts | ✅ Released (v1.1.0), device test pending | 2026-11-14 | Siri (App Intents, iOS 17+): add a task, add with a date (`DateComponents`, a day alone = all-day), what's due today/overdue; EN + AR phrases (`ar.lproj/AppShortcuts.strings`, `Localizable.strings`). Siri writes an inbox, the app imports it (start, resume, Siri while open, background sync) and writes a snapshot for "what's due" (`app/lib/assistant/`, `AssistantStore.swift`, `assistant.dart` in shared). Android: static "New task" shortcut and `ACTION_SEND text/plain` share target (`AssistantIntents.kt`), "Added …" message with Open. `ReminderRepository.addDefaultReminder` replaces four copies in the designs. Found by tests: an import started while another ran could miss a task Siri just added (now queued). Emulator (debug build): shortcut from Settings focuses quick add; share while open and from closed both add the task; Taskwise is listed as a share target. Siri compiled only by CI; not tried on the iPhone yet. 461 automated tests (app 225 + 1 live, shared 130, server 80) + 25 Swift + 22 Kotlin tests. |
| M12 In-app updates | ✅ Released (v1.1.0), device test pending | 2026-11-14 | Daily check of GitHub's latest published release, banner + dialog with the notes, Settings → About (check now, automatic switch). Signed releases: `tool/sign_release.sh` (SHA256SUMS + Ed25519 signature, checked against the app's key in the workflow), verified in the app with `cryptography` 2.9.0; key made locally (`~/.config/taskwise/update-signing-key.pem`), public key in `update_key.dart`. Installers: Windows (PowerShell + robocopy after quitting), Linux AppImage (rename over `$APPIMAGE`), Linux tar.gz (folder swap), restart through a detached `sh` waiting for the old pid; Android `PackageInstaller` (`AppUpdater.kt`); iPhone and source builds: notice + release page (`url_launcher` 6.3.3) and a SideStore source in each release. Found by tests: the saved "automatic" setting could overwrite a just-flipped switch. Emulator (debug builds, fake signed release from a local server): banner after 15 s, notes, download with progress, "Allow from this source" once, Android's update screen, updated to 1.2.0 with tasks kept; a retry reuses the verified download. Windows not tried (no Windows here). 468 automated tests (app 251 + 1 live, shared 137, server 80) + 25 Swift + 23 Kotlin tests. |
| M13 Subtasks tree, Skip, missed repeats | ✅ Released (v1.2.0), device test pending | 2026-11-18 | Subtasks unfold under their task on a tree line (list and calendar) with a per-device tap setting (`handleTaskTap`, `SubtaskTree` + a `SubtaskTreeStyle` per design); Skip any task (`Task.skipped` on top of `done`, schema v5, Undo); missed repeats roll over on their own (`missedRepeatDate`, `rollOverMissedRepeats`, `missedRepeatsProvider` waiting for sync), with derived (UUID v5) ids for every next copy. Four mockups by design agents, approved as they are. 536 automated tests (app 310 + 1 live, shared 146, server 80). |
| M14 Web app | ✅ Released (v1.3.0), maintainer test pending | 2026-11-27 | Taskwise in the browser (`/app/`) plus a home page (EN + AR) on Vercel, deployed by `web.yml` on a published release. `AppTarget`, conditional imports, drift on wasm/OPFS, own service worker, `DeviceType.web`, sign-in with a server address, Brutal + Lapis, iPhone Home Screen guide, CORS on the server. Local checks: 366 app tests (+1 live skipped), shared 146, server 85; browser smoke test (sign in, add a task, reload, second tab) passes in Chrome; native Linux integration tests unchanged. Web with 2,000 tasks (headless, software rendering, Fast 4G): first visit 6.0 s to the first screen (7.2 s with the list), 3.3 MB; list scroll about 30 frames a second, calendar switch one 367 ms frame (`docs/performance.md`). |
| M15 Web reminders | ✅ Built (v1.4.0), live queue check passed, device test pending | 2026-11-28 | Reminders in the browser through Web Push: a push plan per web device uploaded by the apps, server tables, Vercel Queues (Node timer on Docker), `web-push` with VAPID keys, service worker notification that opens the task, Settings → Notifications section in the web app (Brutal + Lapis), sign-out removes the subscription. Local checks: 436 app tests (+1 skipped), shared 152 (in 3 time zones), server 143; site check, browser checks (push shows a notification, tap opens the task) and the web smoke test pass; Linux location integration tests pass. |
| 1.5.0 Open a new task's details | ✅ Released (v1.5.0), device test pending | 2026-12-04 | Settings → Tasks → "Open details of a new task" (device-only, on by default): quick add in all four designs and the calendar's add open the new task's details. RAM measured: release build ~220 MB RSS / ~150 MB PSS at start, same as 1.4.0 (`docs/performance.md#memory`, new `integration_test/memory_test.dart`). |
| M16 Friends' accounts | ✅ Released in v1.8.0, iPhone test pending | 2026-12-09 | Invite links, private accounts, password reset and change, the People page, the question when signing in as someone else, fewer sync requests, `npm run backup`. The native iPhone app left the releases. |
| M17 Location reminders on the iPhone | ✅ Released in v1.8.0, iPhone test pending | 2026-12-09 | Place links that an Apple Shortcut calls, the reminders' texts uploaded by the apps, and a guide in the app (EN + AR). |
| M18 Optional encryption | ✅ Released (v1.8.0, fixes in v1.8.1) | 2026-12-09 | End-to-end encryption a person turns on for their own account (Argon2id key + recovery code, AES-256-GCM records, sealed web reminders), migration 8, unlock/turn-on/change/turn-off/start-over screens in EN + AR; remembered sorting and collapsed sections, calendar drag, no gap under the phone banner. Tested in four browsers, Linux, Android emulator and the Windows VM. |
| M19 Lists | ✅ Done (v1.9.0) | 2026-12-09 | A Lists tab in every design: series, anime, films, watch later and custom lists, seasons and episodes with half-star ratings, continuing-series reminders (Linux, Android, web push), stats and search; four new sync record types, sealed by encryption, in backups. Fixed the phones' background sync stopping before setting reminders. |
| M20 Lessons | ✅ Done (v1.10.0) | 2026-12-09 | Lessons on the Lists tab: semesters, subjects, classes with attendance, lectures, grades (Custom, Bologna, Semester) with "What do I need?", exams; class and exam reminders (Linux, Android, web push; a cancelled class doesn't ring); editable synced defaults; classes and exams in the calendar with a filter; an opt-in Today strip; delete a season. Five new sync record types, sealed by encryption, in backups. An updated device now pulls what its older app skipped. |
| M21 Photos | ✅ Done (v2.0.0) | 2026-12-10 | One photo per list item (posters, covers) on S3-compatible storage (Cloudflare R2), 250 MB per account, shrunk on the device, sealed when encryption is on and re-sealed when the key changes, a thumbnail in lists in every design; migration 10 (the `photos` table), schema 8 in the app (photo cache and outbox). Photos stay off on a server without S3 settings. |
| M22 Leaner and faster | ✅ Done (v2.0.0, build 31) | 2026-12-11 | The Lists tab builds only the cards on screen (opens in 22–47 ms instead of 148–211 with 400 titles); fonts cut to the characters the app needs (4.4 → 2.6 MB, screenshots identical) and loaded per design (the web downloads only the chosen design's); the map picker and photo code load when used on the web; shared location picker, reminder editor, places page and Lapis toolbar; dead code and 43 texts removed; first web visit on a slow phone 7.3 → 5.8 s. `docs/performance.md`. |
| M23 Import security fix | ✅ Done (v2.0.1, build 32) | 2026-12-11 | Backups and pulled records can only change the four shared settings (the server address and device id stay this device's own); radius clamped. |
| M26 Safety fixes | ✅ Built, not released | 2026-12-26 | Edits are stamped after the version they change, for every record type (12 new tests, with one clock behind); nightly copies in the app's backup format, with `npm run nightly` and an import that opens sealed records; a rate limit on the setup secret; package updates and Dependabot; CI builds Windows and Linux. |
| M27 Ask for an invite | ✅ Built, not released | 2026-12-26 | A form on the sign-in page emails the server's owner through Resend; nothing stored; limits per IP address and per day; the app explains servers that don't take requests. |
| M28 Add a device | ✅ Built, not released | 2026-12-26 | A QR code or link on a signed-in device; the new one is signed in after a yes there, with the same number on both screens; migration 13 (`device_links`); in the contract fixture and the live test. |
| M29 Faster adding and finding | ✅ Built, not released | 2026-12-26 | Dates and times typed in quick add, English and Arabic, shown before the task is added (all designs); search in subtasks and tags and in any Arabic spelling; the calendar's add gives the default reminder. |
| M30 Reminders and assistants | ✅ Built, not released | 2026-12-27 | Connected assistants in Settings → Sync, with Disconnect; Android's background sync every 15 minutes; Done and Snooze on browser reminders; tasks Claude adds ring in the browser without a device syncing first. |
| M31 Import | ✅ Built, not released | 2026-12-27 | Tasks from Todoist, Google Tasks and calendar files, with a preview and Undo; importing twice adds nothing twice. |
| M32 Order, links and shortcuts | ✅ Built, not released | 2026-12-27 | "My order" by dragging, synced; links in notes open; keyboard shortcuts in Classic and Slate; dragging in the calendar with a finger; location reminders that ring once, or only at certain hours. |
| M33 Lists for Claude | ✅ Built, not released | 2026-12-27 | Claude and a local AI can use series, films and Watch later lists, and semesters with classes, attendance and grades, if the person ticks the box for it when connecting; new episodes, classes and exams ring in the browser without a device syncing first. |
| M34 Windows installer | ✅ Built, not released | 2026-12-28 | A setup program next to the zip, for the user only, in English and Arabic; it takes over from the zip, and uninstalling asks about the tasks. |

### How to test the latest milestone
Test steps are given to the maintainer in the chat at the end of each milestone. They are not kept here, because this file is public.

### Known issues
- **Tray (fixed in 1.0.0):** with tray_manager 0.7+ the menu only opens if `setContextMenuTrigger` is set (`app/lib/desktop/desktop_shell.dart`); on Linux, without it the icon reports `Menu = /NO_DBUSMENU`. Check it with D-Bus: `gdbus call --session -d <bus name> -o /StatusNotifierItem -m org.freedesktop.DBus.Properties.Get org.kde.StatusNotifierItem Menu`.
- **Android (M10), tested on the emulator only.** Vendor battery savers (Samsung, Xiaomi …) can delay reminders and geofences; `docs/install-android.md` explains "Unrestricted" battery use. Geofencing needs Google Play services and **Location Accuracy** on (Location debug says so). Android shows at most 3 notification buttons, so with 3 snooze lengths the third is hidden. On the emulator, geofences only react while some app keeps GPS on (we used Google Maps); real phones also use Wi-Fi and cell.
- **iPhone:** SideStore can't sign in to Apple right now (-80045/-80046, Apple-side change from 2026-10-12). Taskwise is installed and refreshed weekly with iloader over USB instead. See Troubleshooting in `docs/install-ios-sidestore.md`.
- **Accounts (M16):** 5 wrong passwords for a username lock that username for 15 minutes, for everyone (it protects accounts, but someone who knows a username can do it on purpose). Undoing a removal doesn't sign the person's devices back in. The owner has no second owner: if the server's setup secret and the password are both lost, the database has to be edited.
- **Please review the Arabic text** (`app/lib/l10n/app_ar.arb`). Claude Code wrote the translations, and a native speaker should check them (M3 added the repeat and calendar texts, including Arabic plural forms; M7 added the location texts and `ios/Runner/ar.lproj/InfoPlist.strings`).
- **Location reminders:** "Leave" usually fires 150-400 m from the place on foot (after iOS reports leaving the ~100 m watched area), not at the 30 m radius. If you stand 30-50 m from the place's pin for more than 5 minutes (e.g. in the car in the driveway), "arrive" may not fire until you leave and come back. Accuracy indoors and in dense streets can be worse than 30 m; the debug screen shows the last position's accuracy. The map and address search need internet.
- `flutter pub get` reports that some packages "have newer versions incompatible with dependency constraints". This is expected and comes from the version pins below.
- Grouping is by date only: a task due at 9:00 today stays in **Today** after 9:00 rather than moving to Overdue. Its due label shows the time.
- **M13 (1.2.0):** a device still on 1.1.0 that edits a skipped task drops the "skipped" mark (it stays done), and one that completes a missed repeat before receiving another device's automatic copy makes a second copy (1.1.0 uses random ids). Two devices with a different "today" (time zones, right at midnight), or a device that rolls over while offline after another device already ticked the task, can make two copies of a repeat that both keep repeating (delete one). In the calendar's month view, tapping a task in the day list with the default tap setting opens the details in place of the day list, so its subtasks are only seen unfolded when the day is opened again (the week view shows them). Expanded rows don't announce "expanded" to screen readers yet, and subtask rows in the narrow week columns are small touch targets.
- **Web (M14):** a Safari tab on an iPhone keeps little (storage can be removed after a week without a visit), so use the Home Screen app for real use. The web app has no background sync; reminders come as Web Push (M15, see below). Firefox, Chrome and Edge on the iPhone are Safari underneath (the same storage limits); the device list names them after themselves, e.g. "Chrome on iPhone". A server older than 1.3.0 has no CORS and must be redeployed before the web app can connect. The first visit downloads about 3.3 MB (the 6.5 MB script compressed).
- **Web reminders (M15, 1.4.0):** a web device in a different time zone than the other devices only gets plans from itself (so only while its app is open). An iPhone needs the Home Screen app (iOS 16.4+) for notifications. iPhones and Safari show no buttons on it. Plans upload only while an app is open or resumed on a phone, so reminders added by a phone that stays closed reach the browser later. Reminders more than about 7 days ahead are queued by the daily job, not right away. The server needs the VAPID env vars and, on Vercel, the queue consumer's first live run is unchecked.
- Running `flutter run`/`build` from the repo root fails with `Target file "lib/main.dart" not found`. Run them from `app/`.
- GTK prints harmless `Atk-CRITICAL` / cursor-theme warnings to the terminal on GNOME.

### Notes for later
- **Web reminders (M15, decided not to build yet):** two items of the design's §7.4 were left out on purpose. (1) The warning when a browser's plan has less than 7 days of reminders left (no phone or computer has uploaded a fresh plan for a week); the notification settings only show "Reminders planned until <date>". (2) Vercel Schedules as a fallback for Vercel Queues (it can be up to 15 minutes late on the Hobby plan); the server needs Queues on Vercel, and the Node/Docker timer otherwise.
- **Web (M14, later):** a smaller first download (main.dart.js is 6.5 MB), a real GPU/phone scroll check on the web, a native speaker for the Arabic home page, and Web Push in M15 (iPhone needs the Home Screen app for it).
- **Updates (M12):** the MaterialBanner on phones leaves a gap under it (the page keeps its own top safe-area padding); cosmetic. On Android the app closes after updating itself and must be reopened (Android's behaviour). The Windows updater from 1.1.0/1.2.0 was broken (fixed in 1.2.1, tested on a Windows runner in CI). If the release key is lost or leaks, see docs/updates.md (one manual install everywhere).
- **Gemini (M11):** Gemini only calls other apps through AppFunctions (Android 16+, `androidx.appfunctions`), in a closed preview with trusted testers as of 2026-11; Google's Connected Apps platform (cloud MCP server or AppFunctions, Google Connected Console) opens in phases. When it opens, expose "add a task" and "what's due" as AppFunctions reusing the `taskwise/assistant` design (an inbox like the iPhone's, since Gemini may call while the app is closed). Old Assistant App Actions (`shortcuts.xml` capabilities) aren't invoked by Gemini.
- **Siri (M11, later):** the phrases can't carry the task title (Apple allows no free-text parameters in App Shortcut phrases). Siri tasks don't sync until Taskwise runs; pushing from Swift would need the token from the keychain and the sync API in Swift (not worth it now). A date-and-time said as exactly midnight is taken as all-day.
- **Android (M10):** building needs a full JDK 21 (`java-21-openjdk-devel`, see Where we left off). `workmanager_android` still applies the Kotlin Gradle plugin; Flutter warns that future versions will refuse such plugins, so update workmanager when it migrates to built-in Kotlin. `androidx.core` is pinned to 1.18.0 because 1.19 needs compileSdk 37. Gradle's heap is capped at 3 GB (`app/android/gradle.properties`) so builds fit next to the emulator. `adb emu kill`/`adb reboot` may stop the T3-started emulator; use the device panel to start it. `am force-stop` cancels an app's alarms (as Settings → Force stop does), so test "app closed" with Home + swipe away instead.
- **`test` is pinned to 1.31.1** because Flutter 3.47.7's `flutter_test` pins `test_api` 0.7.12, and a pub workspace resolves to one version. Whenever Flutter is upgraded, bump `test` (in shared) to the release that uses the new `test_api`. The same constraint caps `analyzer` below 14, which keeps `build_runner` at 2.15.x.
- Flutter's version is pinned in two places: `.github/workflows/ci.yml` and `docs/dev-setup-fedora.md`. Keep them in sync.
- GitHub notice (2026-10-20): the `ubuntu-latest` runner label is moving to Ubuntu 26 (from 2026-10-19). Consider pinning an explicit runner image in M2.
- **M2:** the Windows SmartScreen step in `docs/install-windows.md` is untested (the zip was unblocked first). macOS runners can be unavailable for a while ("job was not acquired"); just re-run the release workflow later.
- **iOS signing:** Apple broke free sideloader sign-in in October 2026 (SideStore -80045/-80046, workaround in `docs/install-ios-sidestore.md`). If free sign-in keeps breaking, consider the paid Developer Program + TestFlight (signing and upload in the release workflow, App Store Connect API key as GitHub secrets).
- **Repeats:** un-ticking an old done copy from Completed makes it a normal one-off task (its rule moved to the next copy). Rules are an RRULE *subset*; anything else from a future import should be validated with `RecurrenceRule.tryParse`.
- **Local test runner:** `flutter test` sometimes fails to start one test file with "Unable to connect to flutter_tester process" on the Linux machine. It's the runner, not the code; re-run, or use `flutter test --concurrency=1`.
- **Reminders (later):** Done/Snooze on iOS open the app; handling them in the background needs a background isolate with its own database connection. iOS snooze buttons are registered at launch, so changed snooze options apply on iOS after restarting the app. Windows `cancel` of shown toasts needs MSIX packaging. The first iPhone/Windows builds with `tray_manager` (which builds `cnativeapi` native code, iOS included) are untested; check the v0.2.0 release run.
- **M6:** after a sync pull, the reminder scheduler re-plans automatically (it watches the tasks and reminders streams). The default reminder setting is marked synced.
- **Vercel entry file:** Vercel uses the first file among `app.ts`, `index.ts`, `server.ts`, `src/app.ts`, `src/index.ts`, `src/server.ts` that imports `hono` itself. So the app factory lives in `src/api.ts` (not `app.ts`), and `src/index.ts` keeps a value `import { Hono } from 'hono'`. Both mistakes broke the first deploys (FUNCTION_INVOCATION_FAILED, then "No entrypoint found which imports hono").
- **Vercel `api/` folder (M15):** with the Hono preset, an `api/` folder (the queue consumer `api/push-delivery.ts`) makes Vercel route every `/api/*` request to the filesystem functions, so `/api/v1/*` answered Vercel's NOT_FOUND on a preview. `server/vercel.json` rewrites `/api/v1/:path*` to `/_hono/api/v1/:path*`, and the Vercel entry strips `/_hono` with Hono's `getPath` (`src/vercel_path.ts`, `vercelApp` in `src/wiring.ts`). The consumer has no public address. Check any new `api/` function on a preview first; previews share the production database unless branch-only variables point elsewhere.
- **M5 versions:** TypeScript is pinned to 6.0.3, because 7.0 (the new native compiler) was released on 2026-10-31 itself; move to 7.x once it has settled. `npm install` warns that esbuild's postinstall script (used only by the `tsx` dev runner) isn't approved; it works without it.
- **Sync (later):** `flutter_secure_storage` is pinned to 10.0.0 because 11.x needs `win32` 6, while `launch_at_startup` 0.5.1 (start on login) still needs `win32` 5. Move up when `launch_at_startup` does. When two devices had categories or tags with the same name before connecting, both copies are kept (merge them by hand). Signing in to a different server re-uploads everything.
- **Done in M6, for reference:** follow `docs/sync-api.md`. Push only settings with `synced = true`, as `setting` records `{id: key, value, updatedAt, deleted, updatedByDevice}`. Handle `410 resync_required` by pulling from 0 and dropping local synced records the server doesn't have. Push in batches of at most 500. Devices come from `GET /devices` (revoked = `deleted: true`), not from sync. Device ids are compared as strings to break `updatedAt` ties, so use the same id the device logged in with. The account setup page calls `POST /auth/setup` (needs the setup secret).
- **Server (later):** backups are stored in the same Turso database; an off-site copy (e.g. a GitHub Actions job downloading one) could be added. On a self-hosted server without a proxy, `X-Forwarded-For` can be spoofed, so only the per-username login limit is reliable there.
- **M6:** every table has `id` (UUID v7), `updatedAt` (UTC ms), `deleted`, `updatedByDevice`. `settings.synced` marks shared keys (only `week_start` so far). `task_target_devices` exists for "Notify on devices". Tombstoned tasks keep their subtasks and tag links (needed for undo), and the server's 90-day purge should remove the children too. The device name is pre-filled ("Fedora Laptop") and becomes editable in M6.
- **M7 (later):** time windows / days for location reminders and a one-shot option are not built (SPEC 3.3 "nice to have"). A repeating task's next copy is open at once, so its location reminder is active before its due date. No sync on geofence wake-ups (location events don't need it). Location notifications from the native side only exist on iOS; desktop never fires them. The Linux/Windows map needs internet for tiles and search.
- **M7, Riverpod 3:** providers nobody listens to are paused, so code outside the widget tree (background sync, tests) must `container.listen` a provider before awaiting it.
- **M7, iOS:** the background engine registers all plugins plus `LocationRemindersPlugin` (`AppDelegate.swift`). With UIScene, workmanager's launch handlers must be registered in `didFinishLaunching` (done). The database uses drift's `shareAcrossIsolates`, so the background engine talks to the app's database isolate when the app is alive.
- **M8:** JSON export/import can reuse the shared models' `toJson`/`fromJson`. New screens (export/import, logs) go in `app/lib/ui/shared/` so they're built once for all designs. Long words in the phone week view are cut with "…" (`WholeWordsText`), never split.
- **Testing tip:** in widget tests, drift query streams wait on the fake test clock. Read the database with plain queries inside `tester.runAsync`, and unmount the app at the end of each test (see `appTest` in `app/test/widget/app_test.dart`).
