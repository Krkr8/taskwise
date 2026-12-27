# Improvements from the project review (M26 to M35)

A review of the whole project on 2026-12-26 found a few bugs, some missing features and some upkeep. The maintainer chose what to build. Each stage is one milestone and one pull request; the maintainer merges it, and the next stage starts without waiting.

## Stages

| Milestone | What |
|---|---|
| **M26 Safety fixes** | An edit on a device whose clock is behind isn't lost any more. The nightly server copy can be restored. Packages with known security problems updated, Dependabot on. The setup secret can't be guessed by trying many. CI builds the Windows and Linux apps. |
| **M27 Ask for an invite** | "Ask for an invite" on the sign-in page: name and email, sent to the owner by email. |
| **M28 Add a device** | A QR code and a link on a signed-in device; the new device signs in once the old one says yes. |
| **M29 Faster adding and finding** | Dates typed in quick add (English and Arabic). Search in subtasks and tags, and Arabic spelling variants. |
| **M30 Reminders and assistants** | Done and Snooze on browser reminders. Reminders for tasks Claude adds ring without a device syncing first. Faster background sync on Android. A page with the connected assistants. |
| **M31 Import** | Todoist (CSV), Google Tasks (Takeout) and calendar files (.ics). |
| **M32 Order, links and shortcuts** | Tasks in your own order. Links in notes open. Keyboard shortcuts in Classic and Slate. Dragging in the calendar with a finger. Location reminders that ring once, or only at certain hours. |
| **M33 Lists for Claude** | The connector reads and changes lists and semesters too. |
| **M34 Windows installer** | A setup program next to the zip. |
| **M35 Upkeep** | README and changelog up to date, SPEC.md's old log in its own file, accessibility tests, a version in `/health`. |

A stage may become two pull requests if it gets too big to review.

## Decided with the maintainer (2026-12-26)

- **Not wanted:** an app lock, and an Android Home Screen widget.
- **Offered, not picked:** a Recently deleted page, clearing old completed tasks, duplicating a task, selecting several tasks, importing from TickTick.
- **Add a device:** scanning the code or opening the link isn't enough by itself. The signed-in device asks "Let this device in?" and nothing is signed in before Yes. The link works once, for 10 minutes. An encrypted account still needs its key typed.
- **Ask for an invite:** email only. The server doesn't store who asked, and there is no list in the app. The owner makes the invite link in People, as before, and answers the email with it. The form is in the app, once a server's address is typed.
- **Email goes through Resend**, whose key and the owner's address are environment variables on the server. Without them the server takes no requests, and the app tells the person so.
- **Merging:** the maintainer merges every pull request. After M26, `main` takes changes only through pull requests with green checks, and Dependabot alerts are on.

## Rules for every stage

- A new feature that isn't in the table is asked about first.
- **Database:** Vercel previews share the production database, so a branch with a migration isn't pushed before `npm run backup` has run and the migration has been tried on that copy. Of these stages, M28 surely needs one (requests waiting for a yes).
- The repository is public: no email address, server address or key in the code, the docs, commits or pull requests.
- Older apps keep working with the new server, and new apps with an older server.
- Every text in English and Arabic, and every changed design screen in all four designs.

## M26 in detail

**Lost edits.** The server and the app keep the version with the later `updatedAt`. Every repository stamped an edit with the device's own clock, so on a device whose clock was 10 minutes behind, an edit of a task that another device had just changed was stamped *before* the version it changed. The server refused it (`stale`), the app dropped it from its outbox, and the devices stayed different until someone edited the task again.

`RepositoryBase.edited` now stamps an edit with the later of now and 1 ms after the stored version, inside the SQL statement, and every write of a stored row goes through it (`putJson` and the tombstones do the same in their own SQL). The connector on the server already worked this way. Nothing changes in the sync API.

Rejected: a database trigger (it can't tell an edit from a pulled record, and hides the rule), and a hybrid logical clock for the whole database (one device with a wrong clock would pull every later stamp with it).

**Nightly copies.** The daily job's copies are now in the app's own backup format. `npm run nightly` lists them and saves one as a file, and Settings → Backup → Import reads it. Copies of encrypted accounts stay sealed in the file; the import opens them with the device's key. Restoring this way merges, like every import: deleted records come back, and newer edits stay.
