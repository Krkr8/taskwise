# Taskwise sync API (v1)

The contract between the Taskwise app and its sync server (`server/`). The examples in [`shared/test/fixtures/sync/`](../shared/test/fixtures/sync/) are the source of truth for the JSON shapes. Both sides test against them:

- the server replays `flow.json` against itself (`server/test/contract.test.ts`);
- the app's shared models check that every record and device in it round-trips through `fromJson`/`toJson` (`shared/test/sync_fixtures_test.dart`).

If you change the API, change the fixtures first. Then both test suites tell you what else has to change.

## Basics

- Base path: `/api/v1` (`AppInfo.apiBasePath` in shared). Example: `https://<app>.vercel.app/api/v1/health`.
- JSON in, JSON out. Send `Content-Type: application/json` with bodies. Request bodies are limited to 1 MiB.
- Times are UTC ISO 8601 strings ending in `Z`, e.g. `2026-10-31T12:00:00.000Z`.
- **Auth:** every endpoint except `/health`, `/cron/daily`, and `/auth/setup`, `/auth/login`, `/auth/link`, `/auth/invite`, `/auth/invite-request`, `/auth/device-link`, `/auth/reset`, `/auth/owner-reset` and `/place/…` needs a device token:
  `Authorization: Bearer tw_…`
- **Errors** always look like this, with one of the codes below:
  ```json
  { "error": { "code": "bad_request", "message": "changes[3]: unknown type \"device\"." } }
  ```
  The message is for people (logs, debugging). Code against `code`.

| Status | `code` | When |
|---|---|---|
| 400 | `bad_request` | Invalid JSON, a missing or invalid field, a bad query parameter, more than 500 changes in a push |
| 401 | `unauthorized` | Missing, wrong or revoked device token; wrong password; wrong cron secret |
| 403 | `forbidden` | Wrong setup secret; a device that isn't the main one tries to manage other devices |
| 403 | `wrong_password` | A signed-in person typed their password wrong again: `/devices/claim-main`, `/auth/password`, `/people/…`, `/encryption…` (not 401, so the app doesn't take it as "signed out") |
| 403 | `account_paused` | The owner paused this account. The app keeps its token: syncing works again once resumed |
| 403 | `account_limit` | The server has as many accounts as it allows |
| 403 | `owner_only` | `/people/…` by someone who isn't the server's owner |
| 404 | `link_invalid` | An invite, a reset link or a link for a new device that was used, cancelled, refused, is too old or never existed |
| 404 | `invite_requests_off` | `/auth/invite-request` when the server has no mail settings |
| 404 | `not_found` | Unknown endpoint or device; a push plan for a device that isn't an active web device |
| 404 | `push_not_configured` | Any `/push/…` endpoint when the server has no VAPID keys (see [Web reminders](#web-reminders-push)) |
| 404 | `assistants_off` | `/assistants…` when the server's connector is off, or not open to this account |
| 404 | `photos_not_configured` | Any `/photos…` endpoint when the server has no photo storage (see [Photos](#photos)) |
| 409 | `conflict` | `/auth/setup` when the account already exists; a reset link for a removed account; `/auth/device-link` by the device that made the link; `/encryption…` when encryption is on, off or not finished already |
| 409 | `encryption_key` | The `Taskwise-Key` header isn't the key the account is encrypted with (see [Encryption](#encryption)) |
| 409 | `quota_full` | `POST /photos` when the account's photos would pass its quota |
| 409 | `not_uploaded` | `POST /photos/{id}/done` before the photo is in the storage |
| 409 | `username_taken` | `/auth/invite` with a name someone has |
| 410 | `resync_required` | `GET /sync` with a `since` older than purged deletions (see [Tombstones](#tombstones-and-purging)) |
| 413 | `payload_too_large` | Body over 1 MiB |
| 413 | `photo_too_large` | `POST /photos` with a `size` over `maxBytes` (1 MiB) |
| 429 | `rate_limited` | Too many wrong passwords or setup secrets, or too many invite requests; the `Retry-After` header holds the seconds to wait |
| 500 | `not_configured` | `DATABASE_URL` is not set on the server |
| 500 | `internal` | Anything else (details only in the server log) |
| 503 | `not_configured` | `/cron/daily` when `CRON_SECRET` is not set |
| 503 | `setup_disabled` | `/auth/setup` and `/auth/owner-reset` when `SETUP_SECRET` is not set |
| 502 | `email_failed` | `/auth/invite-request` when the email service didn't take the email |
| 502 | `storage_failed` | `DELETE /photos/{id}` or `POST /photos/{id}/done` when the photo storage didn't answer; the photo stays counted, try again later |
| 503 | `push_failed` | `/place/…` when no reminder could be sent |

## Health

`GET /health` needs no auth. It returns `200` when the server and its database work, and `503` with `"status": "error"` when the database can't be reached:

```json
{ "status": "ok", "apiVersion": 1, "time": "2026-10-31T12:00:00.000Z" }
```

## Browsers

The server answers cross-origin requests from any origin (`Access-Control-Allow-Origin: *`), including errors such as `401` and `404`, so the web app can talk to it. There are no cookies: a browser sends the token in the `Authorization` header, and `Content-Type` and `Taskwise-Key` are allowed too. Preflight (`OPTIONS`) answers are cached for one day.

## Accounts

Since v1.6.0 a server can have several accounts, each with its own devices, records, reminders and backups. **The device token decides the account**: no request names one, and nothing an account does reaches another. Two accounts may use the same device or record ids.

The first account is the **owner's**. It is created once, by someone who knows the server's `SETUP_SECRET` environment variable, because the server is public:

`POST /auth/setup`
```json
{ "setupSecret": "…", "username": "owner", "password": "at least 10 characters" }
```
- `201 {"username": "owner"}` on success.
- `403` for a wrong secret, `409` if the account already exists, and `503` if `SETUP_SECRET` isn't set.

The other accounts are made with invite links from the owner. `MAX_ACCOUNTS` (20 unless set) limits how many there are, the owner's included and removed ones not.

Passwords are stored as argon2id hashes. Usernames ignore upper and lower case.

### Invite and reset links

The owner makes a link, sends it to someone, and it works **once**: an invite for 7 days, a password reset for 24 hours. The server returns the link's `token` when it's made and keeps only the hash. The app turns it into `<web app>#server=<server>&invite=<token>` (or `&reset=`); browsers don't send what follows `#`.

Whoever has a link needs no device token:

- `POST /auth/link` with `{"token": "…"}` says what the link is for: `{"kind": "invite", "expiresAt": "…"}` or `{"kind": "reset", "username": "sam", "expiresAt": "…"}`.
- `POST /auth/invite` with `{"token", "username", "password"}` makes the account: `201 {"username": "sam"}`. Then log in as usual. `409 username_taken` and `403 account_limit` don't use the link up.
- `POST /auth/reset` with `{"token", "password", "signOutDevices": false}` sets the password: `{"username": "sam"}`. With `signOutDevices` it also signs out all of the person's devices.

Any of them answers `404 link_invalid` for a link that doesn't work (any more).

### Asking for an invite

`POST /auth/invite-request` with `{"name": "Sam", "email": "sam@example.org"}` (up to 60 and 254 characters) emails the server's owner that someone would like an account. It needs no device token and answers `202 {}`. The owner replies with an ordinary invite link.

- The server stores neither the name nor the address, and doesn't log them.
- `404 invite_requests_off` when `RESEND_API_KEY` and `INVITE_REQUESTS_TO` aren't both set. Servers from before this endpoint answer `401 unauthorized`.
- 3 requests an hour from one IP address and 20 a day in total, then `429 rate_limited`.

### Passwords

- `POST /auth/password` with `{"currentPassword", "newPassword", "signOutOthers": false}` changes the signed-in person's own password and answers `{}`.
- `POST /auth/owner-reset` with `{"setupSecret", "password"}` sets the **owner's** password, for an owner who forgot it. It needs no device token and answers `{"username": "owner"}`.

Wrong passwords and secrets count towards the [login rate limit](#login-and-devices).

### People (the owner only)

- `GET /people` lists the accounts (the owner's first) and the invites nobody has used yet. It shows nothing of what people wrote.
  ```json
  { "people": [ { "id": 2, "username": "sam", "owner": false, "createdAt": "…", "lastSeenAt": "…",
                  "devices": 2, "pausedAt": null, "deleteAt": null } ],
    "invites": [ { "id": 5, "label": "Alex", "expiresAt": "…" } ],
    "limit": 20 }
  ```
- `POST /people/invites` with `{"label": "Alex"}` (optional, at most 100 characters) makes an invite: `201 {"id", "token", "expiresAt"}`. `DELETE /people/invites/{id}` cancels it.
- `POST /people/{id}/reset-link` with the owner's `{"password"}` makes a reset link, `201` with the same fields. Older ones for that person stop working.
- `PATCH /people/{id}` with `{"paused": true}` or `false`. A paused person gets `403 account_paused` everywhere, and no reminders; nothing is lost.
- `POST /people/{id}/remove` with the owner's `{"password"}` signs out all of the person's devices. 30 days later (`deleteAt`) the daily job deletes the account and everything in it. Until then `POST /people/{id}/restore` brings it back.

The last four answer `400` for the owner's own account, and (except the reset link) `{}` on success.

### Connected assistants

Claude and a local AI bot connect through the server's [connector](claude-connector.md), not through this API. Settings in the app shows what is connected and can end it (since M30):

- `GET /assistants` lists the account's connections that still work, the newest first, and the address to type into Claude:
  ```json
  { "url": "https://tasks.example.com/mcp",
    "assistants": [ { "id": "…", "app": "claude", "canWrite": true, "canReadLists": false, "canReadSemesters": false, "createdAt": "…", "lastUsedAt": null } ] }
  ```
  `app` is `claude` or `localAi`. `canReadLists` and `canReadSemesters` (since M33) say whether it may use the lists and the semesters too; an older server leaves them out.
- `DELETE /assistants/{id}` ends one at once and answers `{}`, also when it had ended already.
- `404 assistants_off` when the connector is off or not open to this account. `account.assistants` in the answer of `GET /sync?include=account` is `true` when it is on, and missing otherwise, so the app knows whether to show the page.

## Login and devices

Each app install is a **device**. Logging in registers the device and returns its token:

`POST /auth/login`
```json
{
  "username": "owner",
  "password": "…",
  "device": { "id": "0199a3c0-…", "name": "Fedora Laptop", "type": "web",
              "timeZone": "Asia/Baghdad", "allDayMinutes": 540 }
}
```
- `device.id` is a UUID that the app makes once and keeps.
- `type` is one of `windows`, `linux`, `ios`, `android`, `other`, `web` (`android` since v0.7.0, `web` since v1.3.0; apps map a type they don't know to `other`).
- `timeZone` (optional, since v1.4.0) is the device's IANA time zone, e.g. `"Asia/Baghdad"`. Without it (older apps) the stored one is kept.
- `allDayMinutes` (optional, since v1.4.0; web devices send it) is when the device reminds of all-day tasks, in minutes after midnight (0–1439; `540` is 09:00). The apps that plan the device's reminders use it. Without it the stored one is kept.

The reply:
```json
{ "token": "tw_…", "device": { "id": "0199a3c0-…", "name": "Fedora Laptop", "type": "linux",
  "lastSeenAt": "…", "updatedAt": "…", "deleted": false, "updatedByDevice": null, "main": true },
  "account": { "username": "owner", "owner": true } }
```

`account` (since v1.6.0) is the name as it was first written, and whether this is the server's owner.

- Store the token securely (`flutter_secure_storage`). The server keeps only its SHA-256 hash, so it can't be shown again.
- Logging in again with the same device id replaces the token, and the old one stops working. It also re-activates a revoked device.
- **Rate limit:** 5 failed logins within 15 minutes, per client IP or per username, block further attempts with `429` until the 15-minute window ends. A successful login clears the count.

The `device` objects match the shared `Device` model. Two fields appear only when set, like `Device.toJson` (since v1.4.0):
- `"timeZone": "Asia/Baghdad"` once the device has reported its time zone;
- `"pushEnabled": true` while the device has at least one Web Push subscription;
- `"allDayMinutes": 540` once a web device has reported its all-day reminder time.

**The main device** (`"main": true`) manages the account's devices:
- The first device to sign in becomes the main device. If there is no active main device, the next one to sign in becomes it.
- Only the main device can remove other devices, rename other devices, and pass the role to another device.
- Any device can rename itself and sign itself out.
- If the main device signs out or is removed, the most recently seen other device becomes the main one.
- If the main device is lost, any signed-in device can take the role with the account password: `POST /devices/claim-main`.

The endpoints:
- `GET /devices` returns `{"devices": [...]}` with all devices, oldest first. Revoked devices are listed as `"deleted": true`.
- `PATCH /devices/{id}` with `{"name": "Work PC"}` renames a device. With `{"main": true}` it makes that device the main one. With `{"timeZone": "Europe/London"}` (or `null` to clear it) a device sets its own time zone, and with `{"allDayMinutes": 480}` (or `null`) its own all-day reminder time; for another device either is `403`. They can be combined. It returns the device.
- `DELETE /devices/{id}` revokes the device's token, deletes its push subscriptions and unsent push items, and returns the device with `"deleted": true`. From then on that device gets `401` everywhere, until it logs in again (it doesn't get the main role back). A device may always revoke itself (sign out).
- `POST /devices/claim-main` with `{"password": "…"}` makes the calling device the main one. A wrong password gets `403 wrong_password`. Failures count towards the same rate limit as logins.

`lastSeenAt` is updated at most once a minute, by any authenticated request.

### Adding a device

A signed-in device can let another one in without the password (since migration 13). Nothing is signed in before it says yes:

1. The signed-in device makes a link: `POST /devices/links` answers `201 {"id": 1, "token": "tw_…", "expiresAt": "…"}`. The app shows it as a QR code of `<web app>#server=<server>&user=<username>&device=<token>`. It works for 10 minutes, for one device; a device's new link replaces its earlier one.
2. The new device asks: `POST /auth/device-link` with `{"token": "<from the link>", "device": {…}}` (the same `device` as in a login) answers `{"token": "tw_…", "code": "0427", "expiresAt": "…"}`. This token isn't good for anything yet. The new device shows the `code`.
3. The signed-in device asks `GET /devices/links/{id}` every 2 seconds: `{"state": "open", "expiresAt": "…"}`, then `{"state": "asking", "code": "0427", "deviceName": "Pixel", "deviceType": "android", "expiresAt": "…"}`. The person compares the two numbers.
4. `POST /devices/links/{id}/approve` registers the new device and returns it. `DELETE /devices/links/{id}` refuses it, or takes the link back.
5. The new device asks `GET /auth/device-link` every 2 seconds, with its token as the bearer: `{"state": "waiting"}`, then `{"state": "approved", "device": {…}, "account": {…}}`. From then on the token is its device token. `DELETE /auth/device-link` takes the question back (and signs the device out again if the yes came just before).

- Only the device that made a link sees or answers it. Once someone has asked, there are at least 2 minutes to answer.
- After a no, or when the link is too old, both sides get `404 link_invalid`. A server from before this answers `POST /devices/links` with `404 not_found`.
- The server stores only hashes of both tokens. An encrypted account stays locked on the new device until its key is entered there.

## Sync

### Records

The server stores records of these types and doesn't look inside them beyond the envelope fields:

| `type` | Shared model | Notes |
|---|---|---|
| `task` | `Task` | since 2.1.0 `position` (a number or null) is its place in "My order"; without one the task stands at its `createdAt` in ms. Older apps drop it when they change a task |
| `subtask` | `Subtask` | has `taskId` |
| `category` | `Category` | |
| `tag` | `Tag` | |
| `taskTag` | `TaskTag` | has `taskId`, `tagId` |
| `reminder` | `Reminder` | has `taskId`; location reminders (M7) may carry a `label` (older apps ignore it). Since 2.1.0 also `once` (rings a single time), `rangAt` (when it did; null: not yet, or saved again since), and `fromMinutes` and `untilMinutes` (the hours it may ring at, minutes after local midnight, the end not included, a start after the end goes past midnight). Older apps drop these when they change a reminder |
| `place` | `Place` | |
| `setting` | (none) | `{id: <setting key>, value: <string>, …}`. Only settings marked synced are pushed. |
| `taskTargetDevice` | `TaskTargetDevice` | has `taskId`, `deviceId` |
| `list` | `TaskList` | since 1.9.0: `name`, `type` (`series`, `anime`, `films`, `watchLater`, `custom`), `colorValue`, `sortOrder` |
| `listItem` | `ListItem` | since 1.9.0: has `listId`; `rating` is 1–10 (half stars); `schedule` is `{rule, minutes, remind}` for a continuing series; since 2.0.0 `kind` (`series`, `anime`, `films` or null) says what a watch-later entry is |
| `listPart` | `ListPart` | since 1.9.0: a season or an episode (`kind`), has `itemId` |
| `watchLog` | `WatchLog` | since 1.9.0: episodes of `itemId` watched on `day`; the id is derived from both |
| `semester` | `Semester` | since 1.10.0: `name`, `colorValue`, `start`, `end`, `totalCredits`, `grading` (`{system: custom\|bologna\|semester, passMark, bands: [{label, min}]}`) |
| `subject` | `Subject` | since 1.10.0: has `semesterId`; `credits`, `classTimes` (`[{id, weekday 1–7, start, end, room}]`, minutes after midnight), `absenceLimit` (percent), `remindMinutes` (null: no reminder) |
| `classMark` | `ClassMark` | since 1.10.0: has `subjectId`; one class (`date`, `slotId` = a class time's `id`) marked `attended`, `absent` or `cancelled`; the id is derived from the three |
| `lecture` | `Lecture` | since 1.10.0: has `subjectId`; `status` (`none`, `attended`, `studied`, `revised`), `links`, `notes` |
| `gradeItem` | `GradeItem` | since 1.10.0: has `subjectId`; `kind` (`quiz`, `midterm`, `final`, `assignment`, `other`), `score` (null until graded), `fullMark`, and for an exam `date`, `timeMinutes`, `remindMinutes` |

The synced setting `lesson_defaults` (since 1.10.0) holds the Lessons defaults as JSON (`{system, scales, absenceLimit, remindMinutes}`); older apps keep it untouched.

Devices are not synced as records; use `/devices`.

Every record has the envelope fields from SPEC.md §4:

| Field | |
|---|---|
| `id` | string, 1–128 characters (UUID v7 for records made by Taskwise); unique per account and type |
| `updatedAt` | UTC ISO time of the last change, set by the device that made it: its clock's time, or 1 ms after the version it changes if that is later |
| `deleted` | `true` for a tombstone (a deleted record) |
| `updatedByDevice` | set by the **server** to the pushing device's id; whatever the client sends is ignored |

### Push: `POST /sync`

```json
{ "changes": [ { "type": "task", "record": { "id": "…", "updatedAt": "…", "deleted": false, "title": "Buy milk" } } ] }
```

- Send at most 500 changes per request. Send more in several requests.
- If any change is invalid, the whole push is rejected with `400` and nothing is stored. The message names the bad change, e.g. `changes[3]: …`.
- **Last write wins, per record.** A change replaces the stored record only if its `updatedAt` is later. If the times are equal, the change from the device with the greater device id (compared as strings) wins, so every device agrees on the result.
- A replaced record is stored whole: there is no field-level merge.

The reply has one result per change, in order, and the server's latest sequence number:
```json
{ "results": [ { "type": "task", "id": "…", "status": "applied" },
               { "type": "category", "id": "…", "status": "stale" } ],
  "seq": 11 }
```
- `stale` means the server already has a newer (or the same) version. If the client hasn't seen that version yet, it comes with its next pull.
- A client must stamp an edit **later than the version it changes**, even if its own clock says otherwise. Clocks differ: stamped with the time of a clock that is behind, the edit would lose to the version it changes. The client has already pulled that version, so it wouldn't come again, and the devices would stay different. (Apps up to 2.0.1 did this.)
- Re-sending a push (for example after a timeout) is safe: the repeated changes come back `stale`.

### Pull: `GET /sync?since=<seq>&limit=<n>&include=account`

Every stored change gets the next number in a server-wide **change sequence**. A pull returns the records changed after `since`, oldest first, with each record in its latest version:

```json
{ "changes": [ { "type": "task", "seq": 10, "record": { "…": "…" } } ],
  "nextSince": 10, "hasMore": false }
```

- `since` defaults to 0 (everything).
- `limit` defaults to 500, maximum 1000.
- Keep pulling with `since = nextSince` while `hasMore` is true. After a full pull, save `nextSince` for next time.
- With `include=account` (since v1.6.0) the last page, the one with `"hasMore": false`, also has `"devices": [...]` (as `GET /devices`) and `"account": {"username": "…", "owner": true}`, so a sync with nothing to send is one request. Older servers ignore it; the app then asks `GET /devices`.
- Since 1.9.0 that last page also has `"types": [...]`, the record types the server takes. An app keeps changes of other types in its outbox until the server is updated (a missing `types` means the nine types before lists), so a newer app works with an older self-hosted server.
- The numbers can have gaps (stale pushes use up a number).
- A pull also returns the device's own changes. Applying them again is harmless.

A full sync is: push local changes, then pull until `hasMore` is false.

### Tombstones and purging

Deleting a record means pushing it with `"deleted": true`. A daily job (`GET /cron/daily`) removes:

- tombstones older than 90 days;
- the `subtask`, `reminder`, `taskTag` and `taskTargetDevice` records of those purged tasks (deleted tasks keep their children so undo works);
- expired login counters.

A device whose `since` is older than the purged tombstones would never learn about those deletions. It gets `410 resync_required` and should pull again from `since=0` and drop local synced records the server no longer has.

## Encryption

Since v1.8.0 each person can turn on end-to-end encryption for their account (what it protects and how it works: [`encryption.md`](encryption.md)). It's off unless they do, and then nothing below applies. `account.encryption` in the answers of `/auth/login` and `GET /sync?include=account` is the **key id**, or `null` while it's off. `account.resets` (since 1.8.1) counts how often the person started over; a device that sees it go up uploads everything it has.

**The gate.** `GET` and `POST /sync`, `PUT /push/plan/…` and `PUT /push/places/…` compare the `Taskwise-Key: <key id>` header with the account's key id. Without encryption the header must be absent. If they differ the answer is `409 encryption_key` and nothing is stored. So an app from before 1.8.0, a device that hasn't been unlocked and a device that missed the switch are all stopped in the same way, and keep their unsent changes.

**Sealed records.** On an encrypted account a record has only these fields:

```json
{ "id": "…", "updatedAt": "…", "deleted": false, "updatedByDevice": "…", "taskId": "…",
  "enc": "1.<key id>.<base64 of nonce, ciphertext and tag>" }
```

Anything else in it is a `400`. (`taskId` stays readable because purging a deleted task needs it.) Sealed reminder texts are `enc1:<base64>` in `title`, at most 2,000 characters, with an empty `body`. `shared/test/fixtures/sync/encrypted.json` has an example of each; `server/test/encryption_format.test.ts` opens them without the app's code.

| Endpoint | What it does |
|---|---|
| `GET /encryption` | `{"keyId", "wrapped", "remaining"}`. `remaining` counts the records that aren't sealed yet. Off: `{"keyId": null, "wrapped": null, "remaining": 0}` |
| `POST /encryption` `{"keyId", "wrapped", "password"}` | Turns it on, and deletes the account's server backups and planned reminders. `409 conflict` if it's on |
| `PUT /encryption` `{"wrapped", "password"}` | A new encryption key or recovery code; the key id stays |
| `POST /encryption/records` `{"changes": […], "plain": false}` | At most 500 changes, as in a push. Stores records in sealed form (`plain: true`: readable again), each only if nobody changed it since (`updatedAt`, `deleted` and `updatedByDevice` match). No new sequence number. Answers `{"remaining"}`. With `plain: true`, a record may keep its sealed form in `encCopy`, and `"drop": [{"type", "id", "updatedAt"}]` (since 1.8.1) deletes sealed records that don't open, if they still have that `updatedAt` |
| `POST /encryption/off` `{"password"}` | Turns it off, and removes the `encCopy` fields. `409 conflict` while any record is sealed |
| `POST /encryption/reset` `{"password"}` | Starts over: deletes the sealed records, turns it off, and adds one to `account.resets` |

`PUT`, `/records` and `/off` need the `Taskwise-Key` header. `password` is the account's password. `wrapped` is JSON of at most 4,000 characters that the server can't open.

Turning it on: `POST /encryption`, then pull from 0, seal, `POST /encryption/records`, until `remaining` is 0. Any device with the key may finish that. Turning it off: the same with `plain: true` (each record with its `encCopy`, and the ones that don't open in `drop`), then `/encryption/off`.

## Web reminders (push)

Since v1.4.0 the server sends time reminders to web devices as Web Push. The apps plan them (the server doesn't read records): every app uploads a **push plan** for each web device, and the server sends each item at its time. Push data lives in its own tables (`push_subscriptions`, `push_items`), not in the synced records, so devices on 1.2.x/1.3.0 sync unchanged.

All these endpoints need a device token. When the server has no VAPID keys (`VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`), each one answers `404 push_not_configured`. A server older than v1.4.0 answers `404 not_found`. Apps treat both as "this server can't send reminders" and stop uploading until the next start or sign-in: on `404 push_not_configured` from any of them, and on a `404` with another code from `PUT /push/plan` when `GET /push/key` answers `404` too (a 1.4.0 server also answers `404 not_found` for a plan of a device that isn't an active web device).

- `GET /push/key` returns `{"publicKey": "B…"}`, the VAPID public key a browser subscribes with.
- `PUT /push/subscription` with the browser's subscription saves it for the calling device and answers `204`. The same endpoint again replaces it.
  ```json
  { "endpoint": "https://…", "keys": { "p256dh": "B…", "auth": "…" } }
  ```
- `DELETE /push/subscription` with `{"endpoint": "https://…"}` removes the calling device's subscription and answers `204` (also when there was none).
- `PUT /push/plan/{deviceId}` replaces the plan of a web device and answers `204`. The device must be an active (not revoked) device of type `web`, otherwise `404 not_found`. Any signed-in device may upload it.
  ```json
  { "items": [ { "key": "1234", "fireAt": 1793448000000, "taskId": "0199…", "title": "Pay rent", "body": "Today at 09:00" } ] }
  ```
  - `fireAt` is the time in UTC milliseconds (an integer). `key` is the planner's id for that reminder occurrence, unique within the list.
  - Apps since v1.4.0 keep the items of the last 60 minutes in the list, so an upload just after a reminder's time doesn't delete it before it's sent. Each app plans a web device whose time zone shows the same clock as its own over the next 60 days, with the all-day time that device reported (and skips it until it has).
  - At most 500 items. `title` and `body` are at most 1000 characters (the push shortens them).
  - Unsent items that aren't in the new list are deleted and won't be sent. An item whose `fireAt` changed is sent at the new time. A changed `title` or `body` is used when the item is sent. Items already sent are not sent again.

The server queues one message per item due within 7 days minus an hour (on Vercel with Vercel Queues; on Node an in-process timer); an item due up to 60 minutes ago is queued to arrive at once. The daily job queues the items that have come within that window since. When a message arrives, the server checks that the item is still unsent with the same `fireAt`, marks it sent and pushes it to every subscription of the device. It marks the item sent before pushing it, so a crash between the two loses that one reminder but never sends it twice (a failed push un-marks it for a retry). A message that arrives more than 60 minutes late sends nothing. Subscriptions the push service reports gone (404/410) are deleted.

The push's JSON payload, which the web app's service worker shows:
```json
{ "title": "Pay rent", "body": "Today at 09:00", "taskId": "0199…", "key": "1234", "act": "WzEs…" }
```

`act` (since M30, not on reminders at a place) lets the notification's buttons answer this one reminder. The server signs it; it says nothing about the task.

- `POST /push/act` with `{"act": "WzEs…", "action": "done"}` or `{"act": "WzEs…", "action": "snooze", "minutes": 5}` (1 to 1440). **No device token**: the service worker has none. It answers `{"result": "…"}`:
  - `done`: the task is completed, as in the apps (a repeating one goes on to its next date), or was done already.
  - `snoozed`: the same reminder comes again after that many minutes, unless the task is done or deleted by then. Uploading a plan doesn't remove it.
  - `open`: the server can't do it, so the person should open the task: it's gone, the reminder is for a later date of a repeating task, the account is encrypted (only Done), or the device was signed out.
  - An `act` this server didn't sign gets `403 forbidden`.

The server also plans reminders itself, for tasks it changed (Claude's, and Done above) on accounts without encryption. It follows the apps' rules (`shared/test/fixtures/push_plan.json`), with the same keys, so the next upload from an app replaces them.

## Location reminders on the iPhone (place links)

Since v1.7.0. A web page can't watch the location. Instead, an Apple Shortcut on the iPhone calls a private link when the person arrives at a saved place or leaves it, and the server pushes that place's reminders to the web app. The server never learns where the place is. Without Web Push every endpoint answers `404 push_not_configured`, and a server older than v1.7.0 answers `404 not_found`.

- `PUT /push/places/{deviceId}` replaces the reminders at places of a web device and answers `204`. The device must be an active device of type `web`, otherwise `404 not_found`. Any signed-in device of the account may upload it.
  ```json
  { "items": [ { "placeId": "0199…", "trigger": "arrive", "taskId": "0199…", "title": "Water the plants", "body": "You're at Home" } ] }
  ```
  `trigger` is `arrive` or `leave`. At most 200 items; `title` and `body` are at most 1000 characters. A task listed twice for the same place and trigger counts once.
- `GET /push/place-links` lists the calling device's links: `{"links": [{"placeId": "0199…", "trigger": "arrive", "calledAt": "2026-12-09T12:00:00.000Z"}]}`. `calledAt` is the last call, or `null`.
- `POST /push/place-links` with `{"placeId": "0199…", "trigger": "arrive"}` makes the calling web device's link and answers `201 {"token": "tw_…"}`. The token is shown once (the server keeps a hash) and replaces the link's old one. At most 100 links per device.
- `DELETE /push/place-links` with the same body removes the link and answers `204`.
- `GET` or `POST /place/{token}` is what the Shortcut calls. **No device token.** It answers `200` with the text `OK`, `404` when the link was replaced or removed, or `503 push_failed` when nothing could be sent. `HEAD` does nothing. Unless the account is encrypted, the server reads the `reminder` records of the tasks: one with `once` and a `rangAt`, or outside its hours in the web device's time zone, isn't sent, and one with `once` gets its `rangAt` after it was sent.

A call sends the reminders uploaded for that place and trigger, at most 10, and at most once every 30 minutes per link (a Shortcut can fire several times at the edge of a place). A call with nothing to send doesn't start the 30 minutes. A paused account gets nothing. Signing a device out removes its links. Whoever has a link can make those reminders appear on that device, and nothing else.

## Photos

Since v2.0.0. A list item's own photo (a poster, a cover) is stored in S3 storage (Cloudflare R2 for the maintainer's server, any S3 service for a self-hoster; see [photos.md](photos.md)). The server keeps the storage keys and counts each account's photos against its quota; devices get links that work for 15 minutes. The item record says which photo it has (`photoId`); the bytes never go through the sync.

Without the settings `PHOTOS_S3_ENDPOINT`, `PHOTOS_S3_BUCKET`, `PHOTOS_S3_ACCESS_KEY_ID` and `PHOTOS_S3_SECRET_ACCESS_KEY` every endpoint answers `404 photos_not_configured`; a server older than v2.0.0 answers `404 not_found`. Apps treat both as "no photos here" and hide the photo button. `PHOTOS_S3_REGION` (default `auto`) and `PHOTO_QUOTA_MB` (default 250) are optional.

All these endpoints need a device token. Photo ids are the app's UUIDs (letters, digits and `-`, at most 64).

- `GET /photos` → `{"quotaBytes": 262144000, "usedBytes": 1234567, "maxBytes": 1048576}`.
- `POST /photos` with `{"id": "<uuid>", "size": <bytes>, "thumbSize": <bytes>, "replaces": "<uuid>"}` (`thumbSize` and `replaces` are optional) counts the photo and its thumbnail and answers `201 {"url", "headers", "thumb": {"url", "headers"}, "expiresAt"}` (`thumb` only when `thumbSize` was sent). `PUT` exactly `size` bytes to `url` with `headers`, and the thumbnail to `thumb.url`: the length and `content-type: application/octet-stream` are signed (browsers set the length themselves). The photo named in `replaces` (the one this photo takes the place of on its item; the app deletes it once this one is up) doesn't count against the space, so a photo can be changed when the space is nearly full. Asking again for the same id keeps the larger size counted. `409 quota_full` when it doesn't fit, `413 photo_too_large` over `maxBytes` (or a thumbnail over 64 KiB). Needs the `Taskwise-Key` header when the account is encrypted, like a push, so that a device that doesn't know yet can't upload a plain photo. A sealed photo is `TWP1`, one byte with the key id's length, the key id, and the AES-GCM box of the JPEG (nonce, ciphertext, tag) with the associated data `taskwise photo 1:<id>` (`<id>.t` for its thumbnail); see [encryption.md](encryption.md).
- `POST /photos/{id}/done` after the uploads: the server checks the storage and counts what's really there → `{"size"}`. `409 not_uploaded` when the photo isn't in the storage yet. Until this call other devices don't see the photo (`404`), and a photo whose upload isn't done within a day is forgotten by the daily job (bytes too).
- `GET /photos/{id}` → `{"url", "expiresAt"}`: `GET` the bytes from `url`; `GET /photos/{id}?thumb=1` gives the thumbnail's link (the storage answers `404` for a photo stored without one). `404 not_found` for a photo this account doesn't have (or whose upload isn't done). Needs the `Taskwise-Key` header when the account is encrypted.
- `DELETE /photos/{id}` deletes it and its thumbnail from the storage and frees its space: `204`, also when it was gone already. `502 storage_failed` when the storage didn't answer.

`POST /photos`, `POST /photos/{id}/done` and `GET /photos/{id}` count toward a limit of 1,200 a 10 minutes per account: over it, `429 rate_limited` with `Retry-After` (seconds). When the daily job deletes a removed account, its photos go too; an account whose photos the storage couldn't delete waits for the next day.

## Daily job: `GET /cron/daily`

Vercel Cron calls it once a day (03:00 UTC ± 1 h; see `server/vercel.json`) with `Authorization: Bearer <CRON_SECRET>`. Calling it more than once is safe. It deletes accounts removed over 30 days ago, and links that stopped working over a week ago. Then it purges as described above, and saves a JSON copy of each account's records in the database's `backups` table, keeping the newest 7 of each. It also removes push items whose time is more than 2 days past, and queues the pushes that are now due within that window.

The reply is `{"purgedRecords": 3, "purgedLoginAttempts": 1, "backupRecords": 120, "purgedPushItems": 4, "queuedPushes": 2, "deletedAccounts": 0}`.
