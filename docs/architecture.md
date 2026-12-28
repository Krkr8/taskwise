# How the code is organized

Taskwise is three projects in one repository:

| Folder | What it is |
|---|---|
| `app/` | The Flutter app for Linux, Windows, Android and the web. (The iPhone app's code is kept, but isn't released since 1.6.0.) The web shell (page, service worker, database files) is in `app/web/` (see `app/web_README.md`). |
| `app/packages/taskwise_android/` | Taskwise's own Android code as a local plugin: location reminders (`GeofenceEngine.kt`, a port of the Swift engine, and `LocationReminderManager.kt`), the "Save to" dialog, and the "New task" shortcut and share (`AssistantIntents.kt`). A plugin, so it is also registered in the background-sync engine. |
| `shared/` | Pure Dart models and logic used by the app (and mirrored by the server's tests): tasks, reminders, places, repeat rules, the reminder schedule, task grouping, the location plan. No Flutter in here. |
| `server/` | The TypeScript + Hono sync server (Vercel + Turso). API: `docs/sync-api.md`. |
| `tools/geofence_sim/` | The walk simulator and Linux runner for the iPhone's Swift location code (the Android twin is `GeofenceWalkTest.kt`). |
| `design/` | Screenshots of every design (made by the design tour, see below). |
| `web/` | The public home page (`web/site/`, English and Arabic) and the scripts that build and check the whole site, with the app under `/app/` (`build_site.sh`, `test_site.sh`). Deployed by `.github/workflows/web.yml`. |
| `docs/` | Setup and install guides, the sync API, this file. |

## Inside `app/lib/`

| Folder | What lives there |
|---|---|
| `main.dart`, `bootstrap.dart`, `app.dart` | Start-up (database, device id, settings) and the app root. `app.dart` picks the theme and the first screen from the chosen design. |
| `data/` | The drift database (`db/`), repositories that read and write it (`repositories/`), `app_settings.dart` (all user settings, including the design) `backup.dart` (JSON export/import, merged like a sync) and `task_importer.dart` (adds the tasks of other apps' files; M31). |
| `logging/` | `appLog`: the app's log (memory + a rotating file in the app support folder), and the hooks that log uncaught errors. Never log task titles, notes, places or tokens. |
| `state/` | Riverpod providers shared by everything: the database, repositories, today's date, the open task, the selected tab, which tasks have their subtasks unfolded. `missed_repeats.dart` gives repeating tasks that weren't done in time their next copy (at start, at midnight, on resume and when tasks change). |
| `sync/` | Talking to the sync server: the API client, the sync engine and controller, the token store. |
| `notifications/` | Time reminders: scheduling, the desktop notifier and the phones' notifier (`mobile_notifier.dart`, iPhone and Android). |
| `location/` | Location reminders: the address search, the bridge to the phones' native code (`taskwise/location` channel: Swift on the iPhone, Kotlin on Android, same methods), keeping the phone's list up to date. |
| `background/` | The phones' background sync job (iOS background refresh, Android WorkManager). |
| `update/` | In-app updates: checking GitHub Releases, verifying the signed `SHA256SUMS`, and the installers for Windows (the same for the setup program and the zip), the Linux AppImage and tar.gz, and Android (`AppUpdater.kt`, channel `taskwise/update`). See `docs/updates.md`. |
| `assistant/` | Siri's inbox and snapshot on the iPhone, and Android's "New task" shortcut and share (channel `taskwise/assistant`: `AssistantPlugin.swift` and `AssistantIntents.swift` on the iPhone, `TaskwiseAndroidPlugin.kt` on Android). See `docs/assistants.md`. |
| `desktop/` | Tray icon, single window, start on login. |
| `platform/` | Which kind of device the app runs on. `AppTarget` (`app_target.dart`) replaces `Platform.isX` checks (`dart:io`'s `Platform` throws in a browser). Browser-only code (`package:web`, `dart:js_interop`: storage, the service worker, the browser name, the Home Screen guide) sits behind conditional imports, `if (dart.library.js_interop)`, with a plain Dart twin for the VM so tests still compile. Tests set `debugAppTargetOverride` (`test/flutter_test_config.dart` sets it to the host). |
| `version.dart` | The app version (a test keeps it equal to `pubspec.yaml`). |
| `l10n/` | English and Arabic texts (`app_en.arb`, `app_ar.arb`); the Dart files next to them are generated. |
| `ui/` | Everything on screen, split by design (below). |

None of the folders outside `ui/` know which design is in use.

On the web only Brutal and Lapis are offered (any other stored design shows Brutal), and a few things are off: location reminders, background sync, in-app updates (each checks `AppTarget`). See `docs/web-app.md`. On an iPhone, an Apple Shortcut calls a private link instead of the app watching the location: `ui/shared/location/iphone_shortcut_guide_page.dart` makes the link and explains the steps, `notifications/push_plan_uploader.dart` uploads the reminders' texts (`buildPlacePlan` in shared), and `server/src/push/places.ts` sends them (`docs/iphone-location-reminders.md`).

## Accounts (1.6.0)

A server holds several people's accounts (`server/src/accounts.ts`); account 1 is the owner's. Every table with people's data has an `account_id`, and the account of a request comes only from its device token (`auth/middleware.ts`). **A new table or query must be limited to the account** (and the table added to `accountTables`); `server/test/isolation.test.ts` has two people with the same ids everywhere.

- Invite and reset links: `server/src/links.ts`, `routes/links.ts`; their form is `AccountLink` in `shared/`. The app's side is `ui/shared/settings/account_link_page.dart`.
- Asking for an invite (M27): `server/src/routes/inviteRequests.ts` emails the owner through `mail.ts` (`Mailer`, with Resend behind it; off without its settings) and stores nothing. The app's page is `ui/shared/settings/request_invite_page.dart`. All counters of requests (logins, photo links, Claude's calls, these) share the `login_attempts` table; new ones use `countRequest` in `auth/requestLimit.ts`.
- Adding a device (M28): `server/src/deviceLinks.ts` and `routes/deviceLinks.ts` (table `device_links`, migration 13). The waiting device's token becomes its device token when the other one says yes, so no token is ever handed out later. In the app: `ui/shared/settings/add_device_page.dart` (signed in) and `join_account_page.dart` (new), with `SyncController.askToJoin` and `finishJoin`; the QR code is `ui/shared/common/qr_code.dart` over the `qr` package.
- The owner's People page: `server/src/routes/people.ts` and `ui/shared/settings/people_page.dart`.
- A device that held someone else's tasks asks before mixing them: `SyncController.signIn`.

## Encryption (1.8.0)

Off unless a person turns it on for their account. What it does and how: `docs/encryption.md`.

- `app/lib/encryption/vault.dart` is all the cryptography. `SyncEngine` seals records just before they're sent and opens them as they arrive, so the local database, the screens and the repositories never see anything sealed.
- `SyncController` holds the vault (from the keychain, `TokenStore`) and the two phases that wait for the person: `locked` (needs the key) and `encryptionOff` (the server says it's off, this device disagrees). **Nothing may be sent to the server in readable form while `SettingsRepository.getEncryptionKeyId` is set.** Anything new that uploads what people wrote has to go through the vault (as `push_plan_uploader.dart` does).
- The screens are `ui/shared/settings/encryption_page.dart` and `unlock_page.dart`.
- **A new field in a record type** is sealed by itself. A field the *server* must read has to be added to `Vault._visible`, to the authenticated data, and to the server's check in `server/src/sync/records.ts`.
- **A new endpoint that takes people's texts** must call `requireKey` (`server/src/context.ts`).
- **Readable records (1.8.1).** Once a device has seen its account fully sealed (`SettingsRepository.getEncryptionSealed`, set in `SyncController._sealRest`), `SyncEngine.trustReadable` is false and readable records are refused unless they carry their sealed copy (`Vault.sealedCopyField`). Anything that builds a `SyncEngine` (the controller, `background/background_sync.dart`) must set it.
- **Starting over** adds one to `accounts.enc_resets` (migration 9). `SyncController._checkResets` compares it with `getEncryptionResets` after each sync and uploads everything when it went up.

## Claude connector (M24)

A remote MCP server inside the sync server, for Claude and, since M25, for a local AI bot on the person's own computer. For people and for the rollout: `docs/claude-connector.md`. Everything hangs on `MCP_PUBLIC_URL` (`config.ts`): without it `api.ts` doesn't register the routes, and their addresses give the usual 404. To the app, Claude's changes are like another device's. All it has of the connector is Settings → Sync → Connected assistants (M30, `ui/shared/settings/assistants_page.dart`), which lists the connections and ends them through `/assistants` (`server/src/routes/assistants.ts`).

- **Signing in:** `server/src/oauth/` is a small OAuth 2.1 server with PKCE. `clients.ts` lists the only clients there are (claude.ai, Claude Code, the fallback id `taskwise-claude`, and `taskwise-local-ai`) with their return addresses; nothing is registered and no address is ever fetched. `clientIdsOf` groups them by assistant, for the disconnect page. **A new client** needs an id and a return address there and, for a new assistant, its own words in `pages.ts` (above all where the data goes), a choice on the disconnect page and tests like `server/test/local-ai.test.ts`. `pages.ts` has the pages (English and Arabic), `store.ts` the grants, codes and tokens (migration 12; only SHA-256 hashes). Access tokens last 1 hour; refresh tokens 90 days, replaced on every use. Using a code or an old refresh token a second time ends the grant, and so does a password change. Wrong passwords count together with the app's.
- **Requests:** `server/src/mcp/routes.ts` (token, origin, 300 calls per 10 minutes counted in `login_attempts`) and `server.ts` (the MCP SDK, loaded on the first call; a new server object per request, plain JSON, one message per request, no sessions and no streams).
- **Isolation:** the account comes only from the token. The tools never get the database, only `AccountRecords` (`account_records.ts`), which holds all of the connector's SQL on `records`. **A new tool** goes into `mcp/tools/` and needs a case in `server/test/mcp-isolation.test.ts`, which fails without one. No tool may take an account, user or device.
- **Permissions (M33):** the scopes `tasks:…`, `lists:…` and `semesters:…`, each with `read` and `write` (`oauth/store.ts`), are kept in the grant's text, so a new one needs no migration, and old connections don't get it. `toolsFor` in `mcp/server.ts` picks the tools. **Anything that shows an assistant a new kind of data** needs a scope and words on the sign-in page (`pages.ts`) that say so.
- **Writing** goes through the same `parsePush` and `push` as a device's sync. The stored record is read first and spread into the new one, so fields this server doesn't know survive. `updatedByDevice` is `mcp:<grant id>`, which isn't a device.
- **Changes at the same moment:** `AccountRecords` remembers the `seq` of what a tool read, and `write` puts a guard statement in front of `push`'s, in the same transaction. If a device or another call changed one of those records, or made a tag or category while a new one was being made, nothing is stored and the tool runs again from the start (up to 5 times). So **a tool must write once, at its end, and read what it changes through the same `AccountRecords`**.
- **Rules that exist twice:** `mcp/recurrence.ts` and `nextCopy` in `mcp/edits.ts` repeat `shared/lib/src/logic/recurrence.dart` and `TaskRepository._spawnNext`. The ids of a next copy must be the same everywhere, or people get a task twice. Both sides are tested against `shared/test/fixtures/recurrence.json`: **change them together**. The same goes for the lists: `mcp/lists.ts` repeats `ListRepository`, `episodes.dart` and `foldText`, and `seriesSource` in `push/refresh.ts` repeats `listReminderSources`; both sides are tested against `shared/test/fixtures/lists.json`. For semesters, `mcp/lessons.ts` repeats `LessonRepository` and `lessons.dart`, and `lessonSources` in `push/refresh.ts` repeats `lessonReminderSources`, with `lessons.json`.
- **Deleting from the lists and semesters** stamps an entry and everything in it with one time (`mcp/entries.ts`), as the app does. Undo in the app and the restore tools find by that time what went together, whoever deleted it.
- **Logs** name tools, account ids and kinds of errors, never what a task says.

## Lists (1.9.0)

The Lists tab: series, anime, films, watch later and checklists. Design: `docs/superpowers/specs/2026-12-09-lists-design.md`.

- **Records:** four sync types, `list`, `listItem`, `listPart` (a season, or an episode that is rated or has a note) and `watchLog` (episodes watched on one day). Models and logic in `shared/lib/src/models/list*.dart` and `shared/lib/src/logic/lists.dart` (stats, continuing-series reminders). The server keeps them in its generic `records` table.
- **Tables** (schema 6) store each record's JSON in a `data` column, plus the ids they are looked up by. A field a newer app adds needs no migration and survives an older app's edit (`ListRepository._put` merges). Part and watch-log ids are derived (`derivedId`), so two devices rating the same episode write one record.
- **Old servers:** the last pull page lists the record types the server takes (`types`). The app keeps it (`sync_server_types`) and holds back the others, so an app on an old self-hosted server keeps its lists on the device instead of failing to sync. A missing `types` means the nine types from before 1.9.0.
- **Continuing-series reminders** are not tasks. `listReminderSources` makes an in-memory task and reminder with the id `list:<itemId>` for each item whose schedule has "Remind me" on; `notifications/list_reminders.dart` feeds them to the same planners as tasks (this device, the web push plan, background sync). They are always "projected" (no Done button); Done or Open opens the item (`openListItemRequest` in `ui/shared/lists/lists_tab.dart`), Snooze works as for tasks. A repeating task would get a new id every week, which is why they aren't tasks.
- **Screens** are shared (`ui/shared/lists/`); each design gives them its look with a `ListsSkin` (`ui/designs/<name>/lists/`), set in its shell. A design without one gets `DefaultListsSkin`.
- **The tab** is `ShellTab.lists`; `visibleShellTabsProvider` leaves it out when Settings → Tasks → "Show the Lists tab" is off (device-only), and the open tab goes back to Tasks.

## Lessons (1.10.0)

Semesters, subjects, classes, lectures and grades, behind the Lessons card on the Lists tab. Design: `docs/superpowers/specs/2026-12-09-lists-design.md`; plan: `docs/superpowers/plans/2026-12-09-m20-lessons.md`.

- **Records:** five sync types, `semester`, `subject` (with its weekly `classTimes` and absence limit), `classMark` (attended, absent or cancelled for one class), `lecture` and `gradeItem` (an exam when it has a date). Models in `shared/lib/src/models/lessons.dart`; the maths (classes, absences, grades, averages, "What do I need?") in `shared/lib/src/logic/lessons.dart`. Lessons are **not** a list type: 1.9.0 would show an unknown type as a custom list.
- **Classes are computed, never stored:** `classOccurrences` walks a subject's class times between the semester's dates. Only a mark is stored, with a derived id (`LessonRepository.markId`), so two devices marking the same class write one record. A class time keeps its id when its day or time changes; marks that no longer match a class show under "Other marks" and don't count.
- **Tables** (schema 7) store each record's JSON in a `data` column plus the parent id, like the lists (`JsonRecords` in `data/repositories/json_records.dart`). Deleting a semester or a subject deletes what's in it; Undo brings back only what that delete removed (`deleteTime`).
- **Defaults** (`lesson_defaults`, a synced setting with JSON): the grading new semesters start with, each system's pass mark and grades, and the absence limit and class reminder of new subjects. Semesters and subjects copy them when made.
- **`list:` ids.** Classes and exams reach the reminder planners, the calendar and the Today strip as in-memory tasks, like continuing series: `list:class:<subjectId>:<slotId>` (a weekly rule up to the semester's end) and `list:exam:<gradeItemId>`. `parseListTarget` (`shared/lib/src/logic/lists.dart`) tells the three kinds apart, and `openListItemRequest` opens the item or the subject. The planners take a `skip(taskId, date)` so a cancelled class doesn't ring. They are always projected: no Done button, no dragging; `CalendarItem.isLesson` keeps them from looking like repeats (`dimmed`).
- **Calendar filter:** `calendarFilter` (device-only: `all`, `tasks` or `semester:<id>`), read by `calendarFilterProvider`; `calendarItemsProvider` merges `lessonCalendarItems` into the tasks. The button is `ui/shared/calendar/calendar_filter_button.dart`, styled by each design.
- **Today strip** (since 2.0.0 only episodes and exams; classes are in Classes this week): with `showLessonsInTasks` on (device-only, off by default), `taskListRowsProvider` adds a `TaskListRow.extras` row under Today's header (and a Today section when no task is due today); each design draws it with `TodayExtras` (`ui/shared/tasks/today_extras.dart`) in its Lists look.
- **Screens** are shared (`ui/shared/lists/lessons/`) and use the design's `ListsSkin`, which since 1.10.0 takes plain card and row data (`ListCardData`, `ItemRowData`) instead of a list or an item, plus a `meter` for the absence and lecture bars.

## Photos (2.0.0)

A list item's own photo. Plan: `docs/superpowers/plans/2026-12-09-m21-photos.md`; API: `docs/sync-api.md` → Photos; setup: `docs/photos.md`.

- **Server:** `server/src/photos/` (`storage.ts`: the `PhotoStorage` interface and its S3 version with aws4fetch; `store.ts`: the `photos` table of migration 10, one row per photo with the size of the photo and its thumbnail, and migration 11's `uploaded` flag; `linkLimit.ts`: 1,200 links per account per 10 minutes, counted in the `login_attempts` table) and `server/src/routes/photos.ts`. The keys stay on the server; devices get 15-minute links. Objects are `a<accountId>/<photoId>`, thumbnails `a<accountId>/<photoId>.t`. Upload links sign `content-length` and `content-type`, so a device can't upload more than was counted or anything else than bytes. After uploading, the app calls `POST /photos/{id}/done`: the server checks the storage (HEAD) and counts the real size; photos never confirmed are forgotten after a day by the daily job, which also deletes removed accounts' photos (an account waits when the storage fails). `test/s3-live.test.ts` checks the links against a real S3 service (skipped without its settings).
- **Record:** `ListItem.photoId` names the photo; the bytes never go through the sync.
- **App:** two local tables (never synced): `photo_cache` (the plain bytes this device has, and how the server's copy is sealed; a thumbnail is the row `<id>.t`) and `photo_ops` (the outbox: `upload` or `delete`, with a not-before time, and since schema 9 `replaces`: the photo a new one takes the place of). `PhotoService` (`app/lib/photos/photo_service.dart`) shrinks a picked file (`photo_codec.dart`, `image` package, in an isolate): pictures over 52 million pixels are refused from their header before they're read; the photo is a 600 px JPEG made again at lower qualities (82 down to 50, then smaller) until it's at most 80 KB, and its thumbnail is 120 px wide (about 3 to 5 KB). It stores both and queues the upload, runs the outbox after every sync (deletes first; a 404 without photos or a 429 makes everything wait longer), downloads and opens photos on demand (list rows only the thumbnail: `loadThumb`, `photoThumbProvider`), and re-uploads under a new id each photo whose server copy is sealed otherwise than the account is now (encryption turned on or off). `photoQuotaProvider` asks `GET /photos` after the first sync: null hides the photo button.
- **Changing a photo:** `ListRepository.setPhoto` links a new photo that waits to upload to the one it replaces (`replaces`); the old one stays on the server until the new one is up (then it's deleted), and comes back on the item if the server refuses the new one. `POST /photos` doesn't count the replaced photo, so a change fits when the space is nearly full.
- **Sealed photos:** `Vault.sealPhoto`: `TWP1`, the key id, then AES-GCM with the photo id in the associated data (`<id>.t` for a thumbnail, so the two can't be swapped). A device whose account is locked shows a lock.
- **Deletes:** `ListRepository` queues a delete of an item's photo 10 minutes after the item's delete (and of the photo it replaces, if the new one wasn't up yet); Undo cancels them, uploads a photo that never got up, or re-uploads this device's copy.
- **Screens:** `ui/shared/lists/item_photo.dart` (the item page's panel, the list rows' thumbnail; bytes that aren't a picture show the placeholder); each design frames them with `ListsSkin.photoFrame` (Brutal has its own).

## Lists rework (2.0.0)

Plan: `docs/superpowers/plans/2026-12-10-2-0-0-rework.md`.

- **Titles, not lists.** A series, anime or film is a `ListItem` on a hidden **shelf**: one `TaskList` per type with the id `derivedId('shelf/<type>')`, the same on every device (`ListRepository.shelfId`, `addTitle`; a deleted shelf comes back when a title is added). The Lists tab (`lists_home_page.dart`) shows no title lists: it shows a card per title from every series, anime and films list (old ones included), the Semesters card and the Watch later lists, with filter chips (`ListsFilter`). On 1.9.0 and 1.10.0 the shelves are ordinary lists.
- **Watch later:** `ListType.isWatchLater` (watch later, and old `custom` checklists shown the same way). An entry has a `kind` (`ListItem.kind`: series, anime or films); `startWatching(itemId, kind)` moves it to that shelf. `pickRandom(listId:)` serves Pick for me inside one list.
- **Episodes:** progress is still `item.season`/`item.episode`; an episode is watched when it's at or before it (`shared/lib/src/logic/episodes.dart`: `episodeWatched`, `progressAfterTick`, `progressAfterSeason`, `averageEpisodeRating`). A season's episode count is its `ListPart.episodeCount`; an episode's rating is an episode part (`rateEpisode` removes it when cleared and without notes). The panel is `_EpisodesPanel` in `item_page.dart`; with `film` it lists a film's parts, which are the episodes of its season 1 (listed when more than one). `addTitle(type, title, seasons:, episodes:)` starts a title with its seasons (`new_title_dialog.dart` asks); `setSeasonCount` adds seasons (with the last one's episode count) or deletes the last ones (`undoSeasonCount`); `setStatus` to Completed moves the progress to `progressAllWatched`. Stats and watch logs stay in the data but aren't shown.
- **Photos** can't be added in 2.0.0 (`item_photo.dart` only shows and removes them); the rest of the photo code is unchanged.
- **Classes this week:** `TaskGroup.classes` is a section whose rows aren't tasks: `taskListRowsProvider` adds it after Today (when not filtered and `weekClassesProvider` has classes) with `TaskSection.extraCount`, and one `TaskListRow.classes` row that each design draws with `WeekClasses` (`ui/shared/tasks/week_classes.dart`) and `LabelledMarkButtons`. The Today strip (`todayExtrasProvider`) keeps only new episodes and exams.
- **Calendar:** each design's `openTask` calls `openCalendarListItem` first; a class opens `ClassMarkSheet` (both in `ui/shared/lists/lists_tab.dart`).
- **Web back:** `WebBackObserver` (`app/lib/platform/web_back.dart`, a `NavigatorObserver` per design) pushes a browser history entry for every page, dialog or sheet and pops it when it closes; `taskwiseHistory` in `web/index.html` turns a browser Back (or iOS's edge swipe) into `Navigator.maybePop`, catching the event before Flutter's own history code. On iOS, touches that start within 24 px of either edge are stopped, so Safari doesn't take the swipe.
- **Defaults:** `defaultTaskTapAction()` is "subtasks only" when the screen's short side is under 600 px. On Linux, `--hidden` (start on login) keeps the window from showing on the first frame (`linux/runner/my_application.cc`).

## Web reminders (push)

How a reminder reaches a browser that is closed:

1. **Plan (app).** `app/lib/notifications/push_plan_uploader.dart` computes a push plan for each web device (next 60 days, at most 500 items, only tasks that notify on that device) from the same reminder schedule in `shared/`, and uploads it when it changes.
2. **Server tables.** `server/src/push/store.ts` keeps the subscriptions and plan items.
3. **Queue.** `server/src/push/schedule.ts` queues one Vercel Queues message per item with a delay (`vercel_queue.ts`, topic `taskwise-push`, up to about 7 days ahead; the daily cron queues the rest). On Docker or Node a 30-second timer (`due.ts`) takes its place.
4. **Delivery.** `server/api/push-delivery.ts` (the queue consumer, `consumer.ts`) calls `deliver.ts`, which re-checks the item (messages can't be cancelled) and sends it with `web_push_sender.ts` (`web-push`, VAPID keys from the environment).
5. **Notification.** The service worker `app/web/sw.js` shows it; a tap opens the app on that task.
6. **Done and Snooze (M30).** The push carries a token for this one reminder, signed with a key made from the VAPID private key (`server/src/push/actions.ts`). The service worker sends it to `POST /push/act` (`routes/pushActions.ts`), so the buttons work while the app is closed. `WebPushRenewer` leaves the server's address and the buttons' texts for it in the `taskwise-keys` cache. Snoozed items have a key that starts with `snooze:`, and `replacePlan` leaves them alone.

**Tasks the server changes itself** (Claude's, and Done) ring without a device syncing first: `push/refresh.ts` plans them with `push/plan.ts`, a copy of `planNotifications` and `buildPushPlan` in `shared/`. Both sides are tested against `shared/test/fixtures/push_plan.json`: **change them together**, or a reminder rings twice.

The browser side (permission, subscription, status) is `app/lib/ui/shared/settings/web_notifications_section.dart`; `app/lib/notifications/web_push_renewer.dart` checks the subscription at start and when that section opens, and subscribes again when the server lost it. Time zones are matched by `app/lib/notifications/time_zones.dart` (the same clock over the plan's 60 days), and each web device's all-day reminder time comes from the device list (`allDayMinutes`).

## Designs (`app/lib/ui/`)

The app has four designs, picked per device in **Settings → Appearance → Design**:

| Design | Folder | Fonts |
|---|---|---|
| Classic (the original) | `ui/designs/classic/` | Noto Sans + Noto Sans Arabic |
| Lapis | `ui/designs/lapis/` | IBM Plex Sans Arabic |
| Slate & Indigo | `ui/designs/slate/` | Noto Sans + Noto Sans Arabic |
| Brutal (the default) | `ui/designs/brutal/` | Space Grotesk + Alexandria |

```
ui/
  designs/
    design.dart      the list of designs: each one's light/dark theme and its shell
    classic/ lapis/ slate/ brutal/
                     each design's own screens: shell (navigation), task list,
                     task details, calendar, settings, theme, and the skin of
                     the shared Lists screens (lists/)
  shared/            screens and widgets every design uses as they are: sign-in,
                     sync section, devices, categories, location permission and
                     debug, the map's providers, dialogs, the repeat editor,
                     subtasks, labels, base tokens (spacing, breakpoints), the
                     design picker, Backup, About and the logs page, and
                     messages (`common/messages.dart`: showMessage, guardAction)
```

**Unfolding subtasks and Skip (M13).** The behaviour is shared and the look is per design:
`ui/shared/tasks/task_actions.dart` has `handleTaskTap` (what a tap on a task does, following
the "Tapping a task with subtasks" setting), `showsDetailsArrow` and `skipTask`, and
`ui/shared/tasks/subtask_tree.dart` draws the subtasks on a tree line. Each design passes a
`SubtaskTreeStyle` from `designs/<name>/tasks/subtask_tree_style.dart` and draws its own
Skip button and skipped look. The mockups each design follows are in `design/m13/`.

**Opening a new task (1.5.0).** Each design's `QuickAddField` takes an `onCreated` callback
(the list page's "open task"), and the calendar's add opens the task too; both ask
`opensNewTaskDetails` in `ui/shared/tasks/task_actions.dart`, which reads the "Open details of a
new task" setting.

**Import from other apps (M31).** `readTaskFile` (`shared/lib/src/logic/task_import/`) tells by the
content whether a file is from Todoist, Google Tasks or a calendar, and gives `ImportedTask`s. A new
source is a new reader there and a case in `ImportSource`. `TaskImporter` derives the records' ids
from `ImportedTask.key`, so a file imported twice, or on two devices, adds nothing twice: keep the keys
as they are. The page is `ui/shared/settings/import_tasks_page.dart`.

**My order (M32).** `orderOf` (`shared/lib/src/logic/task_order.dart`) is a task's `position`, or the
moment it was made; `moveInOrder` usually changes only the moved task. `TaskRowList` and
`OrderHandle` (`ui/shared/tasks/task_order.dart`) draw every design's list and its handles. Another
field like this needs a schema step that also sets `sync_seq` to 0: an app that was updated late pulls
everything again and picks up the fields it dropped before (`RecordCodec.addsTo`).

**Location reminders that ring once, or at certain hours (M32).** The rule is `ringsAtMinute` and
`hasRung` in `shared/lib/src/logic/location_plan.dart`, with copies in `GeofenceEngine.kt`,
`GeofenceDecider.swift` and `server/src/push/places.ts`: change them together. A phone rings without
the app running, so `LocationReminderSync` asks it afterwards (`lastRang`) and notes `rangAt`, stamped
just after the reminder itself so that a real change on another device wins. The phone also stays
silent by itself once a reminder rang after `onceSince`.

**Shortcuts.** `AppShortcuts` (`ui/shared/common/app_shortcuts.dart`) wraps the shells of Classic,
Lapis and Slate; Brutal has its own in its task page.

**Quick add (M29).** `readQuickAdd` (`shared/lib/src/logic/quick_add.dart`) reads a date and a time
out of the typed line, in English and Arabic; its test file is the list of what it reads and what it
must leave alone, so a new phrase starts there. `QuickAddEntry` in `ui/shared/tasks/add_task.dart`
does the rest for every design (shows the date, adds the task, opens it), and a design's
`QuickAddField` only draws the field in `buildField`. Tasks are added with `addTask` in the same
file, which gives one with a time the default reminder.

**Search.** `TaskFilter` looks through a task's title, its notes and `TaskEntry.searchText` (the names
of its subtasks and tags). Both sides go through `foldText` (`shared/lib/src/logic/text_fold.dart`),
which gives Arabic one spelling; any new search should use it too.

**How a design finds a file.** A design folder holds only the files that design changed. For any other file it uses Classic's copy, and otherwise the one in `shared/`. For example, Lapis has no task toolbar of its own, so its task list imports `designs/classic/tasks/task_filters.dart`, and every design imports the reminder editor from `shared/tasks/reminder_editor.dart` (Brutal passes its own look for the map picker). Shared files never import from a design folder.

**Themes do most of the work.** Shared screens take their colours, fonts and shapes from the current design's theme, so the sign-in page looks right in every design without four copies.

### How to change a screen

1. Find every copy of it: `find app/lib/ui -name task_detail.dart`.
2. Change each copy, or the shared one if it lives in `shared/`.
3. New texts go in both `app_en.arb` and `app_ar.arb`.
4. Run the tests (`flutter test` runs every design's widget tests) and the design tour, then look at the new screenshots for every design.

Keep new screens in `shared/` unless a design really needs its own version, so a new feature is built once.

### How to add a design

1. Add a value to `AppDesign` in `data/app_settings.dart`.
2. Create `ui/designs/<name>/` with at least `theme/app_theme.dart` (an `AppTheme` with `light()` and `dark()`) and `shell/adaptive_shell.dart` (an `AdaptiveShell`). Copy the Classic files you want to change; everything else falls back to Classic.
3. Register it in `ui/designs/design.dart`, and give it a name and swatch in `ui/shared/settings/design_picker.dart` (texts `design<Name>` in both ARB files).
4. Add the design picker row to its settings page.
5. Add its fonts to `app/assets/fonts/` (open-licensed, with the licence file; cut down with `tool/subset_fonts.sh`) and to `DesignFonts` in `ui/shared/theme/design_fonts.dart`, which loads them when the design shows.
6. Add `test/widget/designs/<name>_app_test.dart` (copy another design's and pin the design with `appDesignProvider`).

## Tests

| What | Command (from `app/`) |
|---|---|
| Widget tests, every design | `flutter test` (take ccache off `PATH` first) |
| Switching designs | `flutter test test/widget/design_switch_test.dart` |
| The real app in a window: places, location reminders, the map | `flutter test integration_test/location_test.dart -d linux` |
| Screenshots of every screen, design and look | `flutter test integration_test/design_tour_test.dart -d linux --dart-define=SHOTS=$PWD/../design` |
| Speed with 2,000 tasks, every design | `flutter drive --profile -d linux --driver=test_driver/integration_test.dart --target=integration_test/performance_test.dart` (see `docs/performance.md`) |
| The web app in Chrome against a local server | `flutter drive -d web-server ... --target=integration_test/web_smoke_test.dart` (see `docs/dev-setup-fedora.md`, "The browser test") |
| The built site | `web/build_site.sh <version> <out_dir> && web/test_site.sh <out_dir>` |
| The Windows setup program (`app/windows/installer/taskwise.iss`, Inno Setup; built with the zip by `tool/package_windows.ps1`) | `tool/test_windows_installer.ps1`, only in CI: it installs and removes Taskwise |
| Shared logic | `cd shared && dart test` |
| Server | `cd server && npm test` |
| iPhone location logic and Siri's inbox | `tools/geofence_sim/run.sh test` and `tools/geofence_sim/run.sh` |
| Android location logic, shortcut and share (unit tests and the walk simulator) | `cd android && JAVA_HOME=$HOME/.local/jdk-21 ./gradlew :taskwise_android:testDebugUnitTest` (build the APK once first) |
| Android app on the emulator | `flutter run -d emulator-5554` (see `docs/install-android.md` for Location Accuracy) |
