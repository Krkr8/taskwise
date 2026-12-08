# Friends' accounts, and location reminders on the iPhone

## Context

Friends without a tech background should be able to use Taskwise on your server. Today a server holds one account, and creating it needs a long secret. The iPhone app is too much work to keep installed, so it leaves the releases and iPhones use the web app. A website can't watch your location, so an Apple Shortcut will do that, with a guide inside Taskwise.

## What you'll get

**Milestone 16 → version 1.6.0: friends' accounts**

1. **Invite links.** You send a link, and your friend picks a username and password. It works once and lasts 7 days.
2. **Private tasks.** Everyone has their own. Yours stay as they are, and your devices stay signed in.
3. **Password reset.** You send a one-use link that lasts 24 hours. Anyone signed in can change their own password. If you lock yourself out, the server's setup secret lets you set a new one.
4. **People page** (Settings → Sync → People, only for you). Invite, reset, pause or remove someone. Reset and remove ask for your password. Removing locks them out at once and deletes their tasks from the server after 30 days; you can undo it until then. It never shows anyone's tasks.
5. **Fewer requests**, so the free Vercel plan lasts longer. With Taskwise hidden, other devices' changes can take up to 5 minutes to appear instead of 1.
6. **A backup on your computer**, made by one command.
7. **No iPhone app** in new releases. Its code stays in the project.

**Milestone 17 → version 1.7.0: location reminders on the iPhone**

8. **Shortcut links.** Taskwise makes a private link for each saved place, for arriving or leaving.
9. **A step-by-step guide** in English and Arabic. It opens when someone on an iPhone adds a location reminder, and from Settings. It shows when the shortcut last ran, so people can tell whether it works.

**Later, with its own plan:** optional encryption (Milestone 18).

### Good to know before you approve

- **Two people on one computer:** today, signing in uploads every task on that device to the account. With several accounts, one person's tasks could land in another's. 1.6.0 will ask first: remove the tasks from this device, merge them, or cancel.
- **Deploying changes your live database.** I'll make the backup first and try the change on that copy. Approving this plan also approves that deployment.
- **The Shortcut is untested.** The steps come from Apple's guide and other websites. 1.7.0 stays an unpublished draft until you've tried it on your iPhone.

### How I'll work

I'll write the code myself. Before the accounts go live, an OpenAI model checks independently that no one can reach another person's tasks. After 1.6.0 you test it before I start Milestone 17.

---

# Technical part

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline), task by task. On approval, first save this file as `docs/superpowers/plans/2026-12-09-m16-m17-friends-and-iphone-location.md`.

**Architecture:** One database. Every row gets an `account_id`; account 1 is the owner. The device token decides the account, so no request names one. Invite and reset links are random tokens stored as SHA-256 hashes and carried in the web app's `#` fragment. Place links are random tokens the Shortcut calls; the server then sends texts the apps uploaded beforehand (the pattern of M15's push plan).

**Rejected:** a Turso database per friend (doesn't raise the free limits, needs a platform token and a migration per database); more Vercel accounts (against its Acceptable Use Policy); email or Google sign-in (outside service for every self-hoster).

## Global constraints

- Apps on 1.5.0 keep working with the new server, and 1.6.0 apps with a 1.5.0 server.
- Until Task 1's backup exists and the migration has run on that copy, **push nothing, branches included**: Vercel previews share the production database.
- Never log or commit titles, notes, places, tokens, links, or the server's address. `AppInfo.webAppUrl` (the public site) is fine.
- All new text in `app_en.arb` and `app_ar.arb`. New screens go in `app/lib/ui/shared/`, so all four designs get them.
- No new packages. Tests first. Commit after each task (`M16: …` / `M17: …`).
- Account limit: `MAX_ACCOUNTS` env, default **20** (the owner counts, removed accounts don't).

## Review focus

1. **Same ids in two accounts** (one browser used by two people; setting records such as `week_start` always share an id): no overwriting or leaking. Task 2.
2. **A link opened twice, or by two people at once:** exactly one account is made. Task 3.
3. **Signing in as someone else on a device with tasks:** nothing uploads before the person chooses. Task 5.
4. **An invite opened in iPhone Safari:** it must survive the move to the Home Screen app, which has separate storage. Task 6.
5. **A Shortcut that fires repeatedly** at the edge of a place: one round of reminders per 30 minutes. Task 9.

---

## Milestone 16

### Task 1: Backup on the maintainer's computer

**Files:** create `server/scripts/backup.ts`, `server/test/backup_script.test.ts`; modify `server/package.json` (script `backup`), `docs/self-hosting.md`.

**Produces:** `copyDatabase(from: Client, to: Client): Promise<Record<string, number>>` — copies schema and all rows of every table in one read transaction; returns rows per table. CLI reads `DATABASE_URL` and `DATABASE_AUTH_TOKEN`, writes `~/.local/share/taskwise-backups/taskwise-<UTC time>.db` (folder 0700, file 0600), keeps the newest 14.

- [ ] Failing test: a seeded migrated database copies with equal rows in every table, and `migrate()` on the copy is a no-op.
- [ ] Implement; test passes.
- [ ] Run it on production with the secrets file; print only table names and counts.

### Task 2: Accounts in the server

**Files:** modify `server/src/db/migrations.ts` (migration 5), `devices.ts`, `auth/middleware.ts`, `routes/{auth,devices,sync,push,cron}.ts`, `sync/{store,purge,backup}.ts`, `push/{store,deliver,due,schedule,consumer}.ts`; create `server/src/accounts.ts`, `server/test/isolation.test.ts`; extend `migrations.test.ts`, `cron.test.ts`, `helpers.ts` (`addAccount(username)`, `login` takes a username).

**Migration 5** (one transaction; existing rows get account 1):
- `accounts(id INTEGER PRIMARY KEY AUTOINCREMENT, username, username_key UNIQUE, password_hash, created_at, paused_at, removed_at, purged_seq DEFAULT 0)`, filled from `account` and `meta.purged_seq`; drop `account`.
- Rebuild `devices` as PK `(account_id, id)` with `token_hash` still UNIQUE; `records` as PK `(account_id, type, id)` with index `(account_id, seq)`; `push_items` as PK `(account_id, device_id, key)`.
- Add `account_id NOT NULL DEFAULT 1` to `push_subscriptions` and `backups`.
- `meta.seq` stays one counter for the whole server.

**Produces:** `ownerId = 1`; `usernameKey(name) = name.trim().normalize('NFC').toLowerCase()`; `class AccountStore { findByUsername, get, setPassword, pause, resume, remove, restore, deleteExpired }`; `DeviceRow.accountId: number`; every store function takes `accountId`; `PushMessage.accountId` (messages already queued without it mean 1).

**Rules:** login ignores case in usernames. Paused → `403 account_paused` (the app must not sign out); removed → 401, devices revoked. Neither gets pushes. Purge matches child records to tasks inside the same account. One backup row per account, 7 kept each. Cron deletes accounts removed over 30 days ago with all their rows.

- [ ] Failing `isolation.test.ts`: accounts A and B with the **same device id, task id and setting key**. B's pull has only B's records; a push, rename, revoke, main-device change, push plan or purge in B leaves A's rows equal; A can't upload a plan for B's device (404).
- [ ] Failing migration test: a version-4 database with data keeps every row, the old token still works, the old password still signs in.
- [ ] Failing tests for paused, removed (401; restore works on day 29; gone after day 30) and a queued message without `accountId`.
- [ ] Implement; then check every SQL statement in `server/src` for `account_id` (`grep -rnE "FROM|INTO|UPDATE" server/src`). `npm test && npm run typecheck`.

### Task 3: Invites, resets, passwords and people (server)

**Files:** create `server/src/links.ts`, `server/src/routes/{links,people}.ts`, `server/test/{links,people}.test.ts`; modify `migrations.ts` (migration 6), `api.ts`, `routes/auth.ts`, `config.ts`, `docs/sync-api.md`.

**Migration 6:** `account_links(id, token_hash UNIQUE, kind 'invite'|'reset', account_id, label, created_at, expires_at, used_at)`.

| Endpoint | Who | Does |
|---|---|---|
| `POST /auth/link` `{token}` | anyone | `{kind, username?, expiresAt}`; unknown, used or expired → `404 link_invalid` |
| `POST /auth/invite` `{token, username, password}` | anyone | 201 `{username}`; `409 username_taken` (link stays usable), `403 account_limit` |
| `POST /auth/reset` `{token, password, signOutDevices}` | anyone | sets the password |
| `POST /auth/owner-reset` `{setupSecret, password}` | setup secret | sets account 1's password |
| `POST /auth/password` `{currentPassword, newPassword, signOutOthers}` | signed in | `403 wrong_password` |
| `GET /people` | owner | `{people: [{id, username, owner, createdAt, lastSeenAt, devices, pausedAt, deleteAt}], invites: [{id, label, expiresAt}], limit}` |
| `POST /people/invites` `{label?}`, `DELETE /people/invites/:id` | owner | token returned once |
| `POST /people/:id/reset-link` `{password}` | owner | token returned once; cancels older ones |
| `PATCH /people/:id` `{paused}`, `POST /people/:id/remove` `{password}`, `POST /people/:id/restore` | owner | account 1 → 400 |

Using a link and its effect are one transaction. Every password or secret check uses `LoginRateLimit`. Non-owners get `403 owner_only`.

- [ ] Failing tests: each row's success and errors; two simultaneous `POST /auth/invite` → one 201, one 404; expiry after 7 days and 24 hours; a friend gets 403 on every `/people` route; `GET /people` contains no task text; the 21st account is refused.
- [ ] Implement; tests pass.

### Task 4: Fewer requests

**Files:** modify `server/src/routes/{sync,auth}.ts`, `app/lib/sync/{sync_api,sync_engine,sync_controller}.dart`, `app/test/sync/*`, `shared/test/fixtures/sync/flow.json`, `docs/sync-api.md`, and the wrong request estimate in `docs/server-setup-vercel.md`.

**Produces:** `GET /sync?…&include=account` adds `devices` and `account: {username, owner}`. Dart: `typedef SyncAccount = ({String username, bool owner})`, `PullPage.devices`, `PullPage.account`, `SyncState.account`, `Duration syncIntervalFor(AppLifecycleState)` (resumed/inactive 1 min, otherwise 5 min).

- [ ] Failing tests: a sync with nothing to send makes **one** request; with an old server (no `devices` in the reply) it also calls `/devices`; hidden for 10 minutes → 2 syncs; resume syncs at once.
- [ ] Implement. Check on Linux that hiding to the tray slows syncing; if Flutter doesn't report it, call it from `desktop_shell.dart` where it hides the window.

### Task 5: Signing in as someone else

**Files:** modify `sync_controller.dart`, `settings_repository.dart` (device-only key `sync_data_owner` = `<serverUrl>|<username lowercase>`), `app_database.dart`, `sign_in_page.dart`; test `app/test/sync/account_switch_test.dart`.

**Produces:** `enum LocalDataChoice { remove, merge, cancel }`; `signIn(…, Future<LocalDataChoice> Function() onOtherAccountData)`; `AppDatabase.deleteSyncedData()` (synced rows and outbox; keeps device-only settings and this device's id). The key is set after sign-in, kept on sign-out, and filled in at start for installs already signed in.

- [ ] Failing tests: same account → no question. Never signed in → no question, tasks upload as today. Other account → no push before the answer; remove → only the new account's tasks; merge → all upload; cancel → the new device is revoked and tasks stay.
- [ ] Implement with a dialog.

### Task 6: Invite, reset and change-password screens

**Files:** create `shared/lib/src/logic/account_link.dart`, `app/lib/ui/shared/settings/{account_link_page,change_password_page}.dart`, tests beside each; modify `AppInfo` (`webAppUrl`), `sign_in_page.dart`, `sync_section.dart`, `add_to_home_screen_page.dart`, `web_launch_params.dart`, `app.dart`, `sync_api.dart`.

**Produces:** `AccountLink { String server; String? invite; String? reset; String toUrl(); static AccountLink? tryParse(String) }`, form `<webAppUrl>#server=<url>&invite=<token>` (or `reset=`). `index.html` already takes `#server=…` out of the address bar.

- **Invite page:** username, password (10+ characters), device name → creates the account and signs in. Already signed in → says as whom, and offers sign-out. "Copy invite for the app" for Windows, Linux and Android.
- **iPhone Safari with an invite:** the Home Screen guide gains a first step, **Copy my invite**. The sign-in page gains **I have a link**, which pastes it. Reset links work straight in Safari.
- **Reset page:** new password, plus "Sign out my other devices" (unticked).
- **Sign-in page:** **Forgot password?** says to ask whoever invited you, and for the server's owner opens the setup-secret form.

- [ ] Failing tests: link round trip and junk text; invite page success, taken name and expired link; Safari guide copies the link; pasting opens the invite page; wrong current password.
- [ ] Implement in English and Arabic.

### Task 7: People page

**Files:** create `app/lib/ui/shared/settings/people_page.dart`, `app/test/widget/people_page_test.dart`; modify `sync_section.dart` (tile only when `sync.account?.owner == true`), `sync_api.dart`, `fake_server.dart`.

```
People                        [ + Invite someone ]
You (owner)   3 devices   active now
Friend A      2 devices   active today         ⋯
Friend B      paused                           ⋯
Friend C      deleted on 8 Jan         [Undo]
Invite sent   expires in 5 days        [Cancel]
⋯  Password reset link  /  Pause  /  Remove
```

- [ ] Failing tests: hidden for friends; invite shows a link with **Copy**; reset and remove ask for the password and explain a wrong one; pause, remove and undo update the row; the offline message.
- [ ] Implement.

### Task 8: iPhone app out, release 1.6.0

- [ ] `release.yml`: drop the `ios` job and the SideStore source; delete `tool/make_sidestore_source.sh`. `ios.yml`: manual runs only. `app/ios` stays.
- [ ] `web/site/` (both languages): the iPhone download becomes "open the web app"; `web/test_site.sh` expects 4 download links. Update README, `docs/{web-app,assistants,updates,install-ios-sidestore,self-hosting,architecture}.md`, SPEC, CHANGELOG. New `docs/friends.md` for people you invite.
- [ ] Verify (below). OpenAI review of Tasks 2, 3 and 5 for access across accounts; fix what it finds.
- [ ] Fresh backup → run migrations on the copy → compare counts → push → check health, a sync from a 1.5.0 device, and production counts. Rollback: Vercel's previous deployment plus restoring the backup.
- [ ] Version 1.6.0, tag, draft release, test steps for the maintainer. **Stop here until they've tested.**

---

## Milestone 17

### Task 9: Place links (server)

**Files:** create `server/src/push/places.ts`, `server/src/routes/places.ts`, `server/test/places.test.ts`; modify `migrations.ts` (migration 7), `api.ts` (`onError` must not log `/place/…` paths), `devices.ts` (`revoke` deletes both tables' rows), `docs/sync-api.md`.

**Migration 7:** `place_links(token_hash PRIMARY KEY, account_id, device_id, place_id, trigger, created_at, called_at, fired_at, UNIQUE(account_id, device_id, place_id, trigger))`; `place_items(account_id, device_id, place_id, trigger, task_id, title, body)`.

| Endpoint | Does |
|---|---|
| `PUT /push/places/:deviceId` `{items: [{placeId, trigger, taskId, title, body}]}` | replaces a web device's texts (at most 200) |
| `GET /push/place-links` | this device's links: `{placeId, trigger, calledAt}` |
| `POST /push/place-links` `{placeId, trigger}` | `{token}`, replacing the old one; `DELETE` removes it |
| `GET` or `POST /place/:token` (no sign-in) | "OK"; unknown → 404 |

A call sets `called_at`, then sends at most 10 notifications if none went out in the last 30 minutes (one atomic update on `fired_at`, set only when there is something to send). `HEAD` does nothing. Paused or removed accounts send nothing. The server never learns coordinates from a call.

- [ ] Failing tests: arrive sends that place's arrive items only; a second call within 30 minutes sends nothing but updates `called_at`; two at once send once; HEAD; revoked device; another account's device → 404.
- [ ] Implement.

### Task 10: Upload the texts (app)

**Files:** modify `push_plan_uploader.dart`, `sync_api.dart`, `fake_server.dart`; create `shared/lib/src/logic/place_plan.dart`; tests beside them.

**Produces:** `List<PlacePlanItem> buildPlacePlan({tasks, reminders, places, required bool Function(Task) notifiesDevice, required String Function(Place, LocationTrigger) body})` — open tasks at **saved** places only. Any device uploads it for each web device with notifications on, whatever its time zone, and only when it changed.

- [ ] Failing tests: done and deleted tasks, one-off spots and other devices' tasks are left out; unchanged → no upload; an older server (404) stops quietly.
- [ ] Implement.

### Task 11: The guide

**Files:** create `app/lib/ui/shared/location/iphone_shortcut_guide_page.dart`, test, `docs/iphone-location-reminders.md`; modify `web_shell.dart` (`isIos`, true in the Home Screen app too), `location_permission.dart` (`ensureLocationPermission` runs when a location reminder is added; on the iPhone web app it offers the guide once), Brutal and Lapis settings pages (the web's two designs: "Location reminders on this iPhone").

The page:
1. **Check:** notifications are on in the Home Screen app; if not, a button to turn them on.
2. **Choose** a saved place, and "when I arrive" or "when I leave". A one-off spot → "Save it as a place first".
3. **Copy my link.**
4. **Steps:** Shortcuts → **+** → add **Get Contents of URL** and paste the link → run it once and allow what it asks → **Edit → Automation → Arrive** (or **Leave**) → pick the place → turn **Automation** on and **Confirm Before Run** off → **ⓘ → Privacy → Allow Running When Locked** on.
5. **Status:** "Not run yet", or "Last ran 5 minutes ago".
6. **If it doesn't work:** internet, location access for Shortcuts, wrong place, and that iOS may show its own extra notification.

Recheck the button names against Apple's current guide when writing the text.

- [ ] Failing tests: each notification state; copying makes a link; the status text; the one-time offer on the iPhone and never elsewhere.
- [ ] Implement in English and Arabic.

### Task 12: Release 1.7.0

- [ ] Docs, SPEC, CHANGELOG, verification, backup, push, draft release.
- [ ] The maintainer follows the guide on their iPhone. Fix the steps from what they see, **then** they publish.

---

## Verification (both milestones)

- `cd server && npm run typecheck && npm test`; `cd shared && dart test`; `cd app && flutter analyze && flutter test` (ccache off `PATH`).
- The live test (`app/test/sync/live_server_test.dart`) gains a second account: two people, two devices each, tasks never cross.
- In a real browser against a local server: owner invites → friend opens the link → signs up → adds a task → the owner's app doesn't show it → reset → pause → remove → undo.
- Linux app: the same from the People page, plus the account-switch dialog. Android emulator: invite pasted into the app.
- Design tour screenshots of the new screens, English and Arabic, light and dark.
- M17 without an iPhone: call the place link with `curl` against a local server and check the browser shows the notification.
