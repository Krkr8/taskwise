# Optional encryption, and the small things left (version 1.8.0)

## Context

Your friends' tasks will sit on your server, where you could technically read them. You wanted a setting so each person can choose to encrypt their tasks with a key only they know. You also asked for whatever else is left, which is three small items from the notes.

## What you'll get

**Encryption: Settings → Sync → Encryption. Off until someone turns it on.**

1. **Turning it on.** The person picks an **encryption key** of at least 12 characters, different from their password. Taskwise also shows a **recovery code** to save, and asks them to type part of it back.
2. **Adding a device.** After signing in, they type the encryption key or the recovery code once.
3. **Forgot the key?** Any device that's already unlocked can set a new one. Otherwise the recovery code works. Your password reset link never unlocks anyone's tasks.
4. **Lost everything?** "Start over" turns encryption off and deletes the unreadable copy on the server. Tasks still on a device are uploaded again. If no device has them, **they're gone for good**.
5. **Reminders stay private too.** Web notifications are unlocked on the phone or computer that shows them.
6. **Turning it off** decrypts everything again.

**The small things left:**

7. Taskwise remembers your sort order and which sections you collapsed.
8. On a computer, you can drag a task to another day in the calendar.
9. On phones, the gap under the "update available" banner goes away.

### Good to know before you approve

- **What you could still see:** how many items someone has, when they change, and when their web reminders are due. Not titles, notes, places or due dates.
- **What it can't protect against:** you control the website, so in theory you could change its code to steal a key. The installed apps are safer. Old backups on your laptop stay readable.
- **All of a person's devices need 1.8.0.** Older ones stop syncing once that person turns encryption on.
- **One change from what we discussed:** no "approve on your old device". Typing the key once does the same job with much less to go wrong.
- **Your live database changes a little** (two new columns). I'll back it up and test on the copy first, as before. Approving this plan approves that. I won't turn encryption on for your account.
- **1.8.0 stays a draft.** It includes everything since 1.5.0, so you'd publish only that one.

### How I'll work

I'll write the code myself, test first. Then an OpenAI model reviews the encryption independently before anything goes live.

---

# Technical part

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (inline), task by task. On approval, first save this file as `docs/superpowers/plans/2026-12-09-m18-encryption.md`.

**Architecture:** A random 256-bit **data key** encrypts each record's contents before push. The server stores the data key only wrapped: by the encryption key (Argon2id) and by the recovery code (HKDF). Every sync and push-plan request names the key id it uses; the server refuses a mismatch with one error, which covers old apps, locked devices and races alike.

**Crypto:** `cryptography` 2.9.0, already a dependency (Argon2id measured: 0.1 s native, 0.7 s in Chrome at 19 MiB). No new packages.

**Rejected:** X25519 device approval (more protocol, same result as typing the key); encrypting with the account password (the server sees it at sign-in, and reset links would destroy the tasks); encrypting the local database (a device is already protected by its own lock).

## Global constraints

- Off by default. An account without encryption behaves exactly as in 1.7.1, and 1.5.0 to 1.7.1 apps keep working with it.
- **No silent downgrade:** a device holding a data key never sends plaintext because the server says encryption is off. It stops and asks the person first.
- Never log or send to the server: the data key, encryption key, recovery code, or decrypted text.
- Push nothing, branches included, until backup → migration 8 on the copy → equal counts.
- All text in `app_en.arb` and `app_ar.arb`; new screens in `app/lib/ui/shared/`. Commits `M18: …`.

## Review focus

1. **Server owner flips the flag off in the database** → clients must not push plaintext. Task 3.
2. **Closed or offline half-way through turning on or off** → continues later, nothing lost or stuck. Tasks 2 and 3.
3. **Another device pushes plaintext at the moment encryption turns on** → refused, retried encrypted, never dropped from its outbox. Task 2.
4. **The server swaps or relabels ciphertexts** → opening fails. Task 1.
5. **Sign-out, or signing in as someone else, on an unlocked device** → the old data key is gone, the new account never uses it. Task 3.

### Task 1: The vault (app)

**Files:** create `app/lib/encryption/vault.dart`, `app/test/encryption/vault_test.dart`, `shared/test/fixtures/sync/encrypted.json` (a fixed vector).

**Produces:**
- `class Vault { final String keyId; Future<Map<String, Object?>> seal(String type, Map<String, Object?> record); Future<Map<String, Object?>> open(String type, Map<String, Object?> record); Future<String> sealText(String text); Future<List<int>> pushKey(); String encode(); static Vault? decode(String) }`
- `Future<({Vault vault, WrappedKeys wrapped, String recoveryCode})> createVault(String key)`, `Future<Vault?> unlock(WrappedKeys, String keyOrCode)` (null = wrong), `rewrap(Vault, String key)`.

**Format:** sealed record = `{id, updatedAt, deleted, updatedByDevice, taskId?, enc: "1.<keyId>.<base64 nonce+ciphertext+tag>"}`, AES-256-GCM, random 12-byte nonce, AAD `1|keyId|type|id|updatedAt|deleted|taskId`. `taskId` stays visible because the server's purge needs it. Encryption key → Argon2id (64 MiB, t=3, p=1, 16-byte salt; constants, never taken from the server). Recovery code: 128 random bits, Crockford base32 in groups of 4; case, spaces, `O/0` and `I/L/1` don't matter. Push key: HKDF of the data key, so the service worker never holds the data key.

- [ ] Failing tests: round trip for all nine record types; no content field left outside `enc`; changed id, type, `updatedAt`, `deleted`, `taskId` or key id fails to open; wrong key → null; recovery code typed sloppily works; rewrap keeps the data key; the fixed vector opens.
- [ ] Implement.

### Task 2: The server

**Files:** migration 8 in `db/migrations.ts`; create `server/src/routes/encryption.ts`, `server/test/encryption.test.ts`; modify `accounts.ts`, `sync/{records,store}.ts`, `routes/{sync,push,places}.ts`, `push/deliver.ts`, `api.ts` (CORS header `Taskwise-Key`), `docs/sync-api.md`.

**Migration 8:** `ALTER TABLE accounts ADD COLUMN enc_key_id TEXT` and `enc_wrapped TEXT` (both nullable).

**The gate:** `GET/POST /sync`, `PUT /push/plan`, `PUT /push/places` need header `Taskwise-Key` equal to `enc_key_id` (absent = NULL), else `409 encryption_key`, message "Update Taskwise on this device, or enter your encryption key". In `push()` the INSERT also checks `(SELECT enc_key_id …) IS ?`, and the batch re-reads it: a mismatch is a 409, never `stale`. On encrypted accounts a record may hold only the sealed fields; on others `enc` is refused. `accountToJson` gains `encryption: keyId | null`.

| Endpoint | Does |
|---|---|
| `GET /encryption` | `{keyId, wrapped, remaining}`; `remaining` = records not sealed yet; `keyId: null` when off |
| `POST /encryption` `{keyId, wrapped, password}` | turns on; deletes the account's server backups, push items and place items; `409` if already on |
| `PUT /encryption` `{wrapped, password}` | new encryption key or recovery code, same key id |
| `POST /encryption/records` `{changes, plain}` (≤500) | swaps a record's form only if `updated_at` and `deleted` are unchanged; no new seq; returns `remaining` |
| `POST /encryption/off` `{password}` | `409` while any record is sealed |
| `POST /encryption/reset` `{password}` | start over: deletes records, backups and items, turns off |

Password checks use `confirmPassword` and its rate limit (`auth/confirm.ts`). `deliver.ts` passes sealed push texts (`enc1:` prefix, up to 2,000 characters) through unshortened.

- [ ] Failing tests: the table; the gate on every route, with and without the header; review focus 3 (two simultaneous requests); an edit between read and swap isn't overwritten; another account is untouched by all of it (extend `isolation.test.ts`); a version-7 database migrates with every row kept.
- [ ] Implement.

### Task 3: Sync with encryption (app)

**Files:** modify `sync_engine.dart` (`Vault? vault`: seal in `push`, open each page before its transaction), `sync_controller.dart`, `sync_api.dart`, `token_store.dart` (a second entry for the vault, deleted with the token), `background/background_sync.dart`, `test/sync/fake_server.dart`, `test/sync/live_server_test.dart`; test `test/sync/encryption_test.dart`.

**Produces:** `SyncPhase.locked` (needs the key) and `SyncPhase.encryptionOff` (the server says off, this device holds a key); `SyncState.encrypted`; controller methods `turnOnEncryption`, `unlock(keyOrCode)`, `changeEncryptionKey`, `turnOffEncryption`, `startOver`, `acceptEncryptionOff`.

- **On:** full sync → `POST /encryption` → store vault → convert. **Convert** = pull from 0, seal what isn't, `POST /encryption/records`, repeat until `remaining` is 0. Any unlocked device that sees `remaining > 0` carries on, so an interruption heals itself.
- **Off:** convert to plain, then `POST /encryption/off`. An interruption heals back to encrypted.
- **`acceptEncryptionOff` and `startOver`** drop the vault, reset the pull position and `queueAllForSync()`.
- A record that won't open is skipped and counted in the log, so one bad record can't block syncing.

- [ ] Failing tests: the five review-focus items; two devices exchange tasks while the fake server holds no title; a locked device keeps its local edits and sends them once unlocked; wrong key; a 1.7.1-style client gets the 409 and loses nothing.
- [ ] Implement. The live test gains an encrypted account.

### Task 4: Private web reminders

**Files:** `push_plan_uploader.dart` (`sealText` of `{title, body}`, shortened to 100 and 150 characters first), `app/web/sw.js` (opens `enc1:` with WebCrypto; on failure shows the plain "Taskwise reminder"), `platform/web_push*.dart` (keeps the push key in Cache Storage `taskwise-keys`, removed on sign-out), tests.

- [ ] Failing tests: uploads for an encrypted account hold no title; turning encryption on uploads fresh plans. In a real browser: a pushed sealed reminder shows its title.
- [ ] Implement.

### Task 5: Screens

**Files:** create `ui/shared/settings/encryption_page.dart` and `unlock_page.dart` with tests; modify `sync_section.dart` (an **Encryption** row: Off, On or Locked; a button when locked), `sync_banner` texts.

- **Turn on:** what it does and what's at risk → key twice plus account password (refused if equal to the key) → recovery code with **Copy** → type its last group back → progress.
- **Unlock:** one field for key or code, **Forgot it?** (another device, recovery code, start over).
- **Encryption was turned off elsewhere:** explains, then **Turn off here too** or **Sign out**.

- [ ] Failing widget tests per flow, English and Arabic; implement.

### Task 6: The small things left

- [ ] `TaskSortNotifier` and `CollapsedGroupsNotifier` (`state/providers.dart`) load from and save to device-only settings. Test: a restart keeps them.
- [ ] Calendar drag on desktop and wide web, in each design's `month_view.dart` and `week_view.dart`, through one shared helper `ui/shared/calendar/day_drop_target.dart` (`Draggable<Task>` → `DragTarget` per day → `TaskRepository` changes only the due date; same Undo message as other edits). Tests: the date changes, the time and relative reminders follow, Undo restores.
- [ ] `update_listener.dart`: no doubled top padding under the banner on phones. Test at phone size.

### Task 7: Review and release 1.8.0

- [ ] OpenAI review of Tasks 1 to 4 with the review focus; fix what it finds.
- [ ] `docs/encryption.md` (for friends, plain words), `friends.md`, `sync-api.md`, `architecture.md`, SPEC, CHANGELOG.
- [ ] Verify (below) → backup → migration on the copy → push → health, counts, a sync from the installed 1.5.0 app → CI green → tag → draft release, downloaded to `~/Downloads/taskwise-1.8.0`.

## Verification

- `cd server && npm run typecheck && npm test`; `cd shared && dart test`; `cd app && flutter analyze && flutter test`; `dart format --set-exit-if-changed .` from the root, exactly as CI runs it.
- **Real browsers, local server, two devices of one account:** turn on → **search the whole database file for the task titles: none** → unlock on the second device → edits both ways → a web reminder shows its title → change the key → turn off → titles are back.
- Kill the browser half-way through turning on, reopen: it finishes.
- Windows VM (throwaway disk, as for 1.7.1): unlock and sync once. Android emulator: the same, plus background sync. Never both at once.
- Screenshots of the new screens in English and Arabic, light and dark.
