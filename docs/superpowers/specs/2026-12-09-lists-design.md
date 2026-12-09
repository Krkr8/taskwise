# Lists: design (M19 Lists, M20 Lessons, M21 Photos)

Agreed with the maintainer on 2026-12-09. Each milestone gets its own plan;
this document is what all three argue from.

## Why

The maintainer's friends asked for lists the app doesn't have: what they're
watching (series, anime, films), what to watch later, and their studies
(semesters, classes, absences, grades). Taskwise already has accounts, sync,
encryption, reminders on every device and a web app, so the lists live in
Taskwise as a new tab rather than in a separate app. Each person has their
own lists; nothing is shared between accounts.

## Goals

- A **Lists** tab in all four designs and the web app, **shown by default**,
  which can be hidden per device (Settings).
- **List types:** Series, Anime, Films, Watch later, Custom (a plain list with
  check boxes: books, games, shopping), and Lessons (M20).
- **Series and anime:** seasons and episodes, progress ("S2 · E5") with a
  **+1 episode** button, status (watching, completed, on hold, dropped, plan
  to watch), ratings for the show, each season and each episode, where to
  watch, who recommended it, rewatch count, notes, favourite.
- **"Continuing" series:** a check box with a day/time and daily, weekly or
  monthly repeat; it reminds the person when a new episode is out.
- **Films:** rating, date watched, rewatch count, notes, and a collection
  with a part number (Part 1, 2, 3).
- **Watch later:** priority, who recommended it, and **Pick something for
  me** (a random pick, optionally from one type).
- **Stats** per list and overall: episodes this month, hours watched, average
  rating.
- **Lessons (M20):**
  - **Semesters** are managed like categories (name, colour) plus a **start
    and end date** and **total credits**; the semester shows "24 / 30
    credits" as subjects are added.
  - **Subjects** have credits, weekly **class times** (day, start, end,
    optional room) and an **absence limit** in percent.
  - Class times fill every week of the semester. Each class can be marked
    attended, absent or cancelled (holiday). The subject shows "Absent 3 of
    32 · 9%", counted against all classes in the semester minus cancelled
    ones, with a warning at 80% of the limit and a stronger one at the limit.
  - **Lectures** have a status (attended → studied → revised), links (slides,
    PDFs, recordings) and notes; a subject shows a progress bar.
  - **Grades:** the grading system is chosen per semester: **Custom** (quizzes,
    midterm, final and other items, each with its own full mark), **Bologna**
    and **Semester** (credit-hour average). Bologna and Semester are editable
    presets (pass mark, letter bands), since universities differ.
    **What do I need on the final?** and an overall average across semesters.
  - **Exam dates** with reminders.
  - **The calendar gets a filter:** Everything, Tasks only, or one
    semester's classes.
- **Reminders and the Tasks list are opt-in** for classes and continuing
  series: no reminder unless turned on, and they don't appear in the Tasks
  list unless turned on.
- **Photos (M21):** a person adds their own photo (a poster, a cover) to an
  item. Stored in **Cloudflare R2**. Each person has a quota (250 MB by
  default, about 3,000 posters).
- English and Arabic for everything; encryption covers every new record and
  the photos.

## Non-goals

- Sharing a list between accounts.
- Filling in posters, episode counts or air dates from an online database
  (AniList, TMDB). Possible later; it sends searches to that service.
- Importing from MyAnimeList or Letterboxd (later).
- Photos in the backup file (they stay on R2).

## Anti-goals (a failure even if it works)

- Lists making the Tasks list noisy: classes and episodes never appear there
  unless the person turns it on.
- A friend on an older app losing tasks or failing to sync because of lists.
- One person's photos filling the free storage for everyone.
- The server owner being able to see an encrypting person's lists or photos.
- Slowing the app down: 2,000 tasks plus a few hundred list items must stay
  as smooth as today (`docs/performance.md`).

## Constraints

- Older apps (1.5.0 to 1.8.1) must keep syncing. They skip record types they
  don't know (`sync_engine.dart`: "From a newer app version"), so new types
  are safe for them.
- A self-hosted server older than M19 rejects unknown record types with 400,
  which would fail the whole push batch, tasks included. The server therefore
  tells the app which record types it accepts, and the app keeps the rest in
  its outbox until the server is updated.
- The server stores every record type in one generic `records` table, so new
  types need no database migration (only `recordTypes` in
  `server/src/sync/records.ts`). Photos (M21) need one migration (a photos
  table for the quota), run with the usual backup → copy → compare counts.
- Each design normally has its own copy of a main screen. Lists screens are
  built once in `app/lib/ui/shared/lists/` and styled per design through a
  small set of design-specific pieces (item card, header, tab icon), so a
  change isn't made four times.
- Never log titles, notes, ratings' text or photo contents (same rule as tasks).
- The maintainer's rules in `SPEC.md` §0 and `CLAUDE.md` apply.

## Approaches considered

1. **Classes and continuing series as hidden repeating tasks** (first
   proposed and agreed in the conversation). Rejected after checking the code:
   ticking a repeating task, and the missed-repeat rule, make a **new task
   with a new id** for every occurrence (`task_repository.dart`, `derivedId`).
   A link from a list item to "its" task would break every week, and an older
   app would show the hidden tasks and drop any new field when it makes the
   next copy.
2. **List schedules feed the existing reminder planner (chosen).** A class
   time or a continuing series keeps its own schedule (a repeat rule, which
   `shared` already parses, ending on the semester's last day). When
   reminders are on, the app turns each schedule into in-memory task-like
   entries and passes them to the same `planNotifications` used for tasks, so
   the notifications on every platform and the iPhone's web push work as they
   do for tasks. They're marked `projected`, so they get no Done button; a tap
   opens the list item. Nothing is stored as a task, so older apps see nothing
   and ids never change. "Show in Tasks" (M20) shows that day's classes and
   episodes as rows in the Today group, built from the same schedules.
3. **Classes as plain calendar events with their own notification code.**
   Rejected: it duplicates the reminder scheduling for four platforms plus web
   push.
4. **A separate app.** Rejected with the maintainer: it would need its own
   accounts, sync, server, encryption and releases.

**Photos:** Cloudflare R2 (maintainer's pick) over Cloudinary/ImageKit (their
resizing must see the photo, so they can't work with encrypted photos, and
their free plans stop hard), Vercel Blob (1 GB, blocked for 30 days when
exceeded), Backblaze B2 (close second) and the Turso database (would bloat
sync and backups). R2 speaks S3, so a self-hoster can use any S3 storage.

## Decided

**Data (M19).** New synced record types, encrypted like tasks (only `id`,
`updatedAt`, `deleted`, `updatedByDevice` stay visible):

- `list`: name, type (`series`, `anime`, `films`, `watchLater`, `custom`,
  later `lessons`), colour, sort order.
- `listItem`: list, title, notes, status, rating, progress (season, episode),
  episode length in minutes (defaults: anime 24, series 45, film 120),
  where to watch, recommended by, rewatch count, date watched, favourite,
  priority, collection and part, done (custom lists), sort order, the
  continuing schedule (repeat rule, time, remind on/off), and later a photo id.
- `listPart`: a season or an episode of an item, with number, title, rating
  and notes. Episodes are stored only when rated or given a note, so a show
  with 1,100 episodes doesn't make 1,100 records.
- `watchLog`: episodes watched per item per day (id derived from item and
  date), for "episodes this month" and "hours watched".

**Ratings:** 5 stars with half stars (stored as 1 to 10).

**Deleting** a list or item tombstones its children on the device; the
server's 90-day tombstone purge removes them later.

**Lessons (M20)** adds `semester`, `subject` (with class times and absence
limit), `classMark` (one per subject, date and start time: attended, absent,
cancelled; id derived so two devices agree), `lecture` and `gradeItem`, plus
the grading presets. The calendar gets the filter in all four designs. Missed
repeats don't apply (nothing is a task).

**Photos (M21):** the app shrinks a photo to 600 px wide (about 50–100 KB),
encrypts it if the person uses encryption, and asks the server for a
short-lived upload link; the R2 keys never leave the server. The server
records each photo's size for the quota (migration 10), signs short-lived
download links, and deletes a photo when asked. Devices keep a copy. A server
without R2 settings says photos are off, and the app hides the photo button.
The maintainer creates the Cloudflare account and bucket with step-by-step
instructions; the keys go in the private secret box and Vercel's settings.

**Design work.** Brutal is the main design: its Lists screens are designed
and built by Claude (Opus 5.5) itself. Classic, Lapis and Slate get their
look from Codex (OpenAI) and Antigravity (Gemini) working with the
`frontend-design` skill (installed for both on 2026-12-09), each in its own
worktree with a brief in the repo; Claude reviews their screenshots and
merges.

**Smaller calls (Claude's, from the builder read-through):**
- The tab order is Tasks, Calendar, Lists, Settings. Hiding Lists is a
  device-only setting.
- List reminders ring on all of the person's devices (no "notify on" choice).
  The notification reads "New episode: <title>" (or the class name and time),
  and is sealed for web push like a task's.
- A Watch later item has **Start watching**, which moves it to a Series,
  Anime or Films list the person picks.
- Items can be sorted by hand, by title, rating or last change. A search
  field finds items across all lists.
- The backup file (Settings → Backup) includes lists. Photos are left out.

## Left to the builder

- Screen layouts within each design's style, icons, empty states and copy
  (English and Arabic, reviewed against the existing tone).
- How "Pick something for me" animates, how stats are laid out.
- Exact table and column names, the drift migration (schema 5 → 6), and the
  record JSON field names (documented in `docs/sync-api.md`).
- The image-resizing package for M21 (checked against current docs then).
