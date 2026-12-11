# Performance with 2,000 tasks

The M8 performance check: is the app still quick with a lot of tasks, in
every design? It is. Below is how to measure it, what we measured on the
a Fedora laptop, and what was changed.

## How to run it

The test fills the app with 2,000 tasks (spread over 60 days back and 60
days ahead, plus some without a date; about a fifth with subtasks, a third
with tags, some with reminders, some repeating, some done). Then, for each
design, at desktop size (1280×800) and phone size (390×844), it times the
main things you do.

The numbers to go by come from a **profile build**, which runs like the
real app:

```bash
cd app
flutter drive --profile -d linux \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/performance_test.dart
```

A quicker check as a normal (debug) test. Debug builds are several times
slower than the real app, so expect bigger numbers:

```bash
cd app
flutter test integration_test/performance_test.dart -d linux
```

Options: `--dart-define=DESIGNS=brutal,lapis` for some designs only,
`--dart-define=TASKS=500` for another number of tasks. Each run takes about
6 minutes for all four designs and prints a table at the end. A window opens
while it runs; leave it alone.

### What the columns mean

All times are in milliseconds. "Frame" is how long one picture took to make
(build, layout and paint). Under 16 ms means the screen stays smooth at 60
frames a second. The Linux engine doesn't report the GPU part separately.

| Column | What is timed |
|---|---|
| design→list | Switch to the design until the task list shows. In brackets: the slowest frame meanwhile. |
| tab→list | From the Calendar tab back to Tasks. |
| scroll frame p50/p90/max | Frame times while flinging the list down and up again: typical, 9 in 10 under, worst. |
| scroll frames >16ms | How many scroll frames were slow, out of all of them. |
| open task | Tap a task until its details show. |
| tick done | Tap a check box until the task leaves the list. About 250 ms of this is the check's own animation, which waits on purpose. |
| search | Type "garden" letter by letter, then clear the search. |
| month view / next month | Switch the calendar to the month, then go to the next month. |
| lists tab | Open the Lists tab until the first card shows (since 2.0.0: 400 titles as cards). |
| lists search | Type "show 01" letter by letter on the Lists tab, then clear it. |
| card scroll / card frames | Frame times while flinging through the cards, as for the task list. |
| open 300-item list / list scroll | Open a Watch later list of 300 names, then fling through it. |

## Results

Profile build, 2,000 tasks, Fedora laptop, 2026-11-06.

**Before:**

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search | month view | next month |
|---|---|---|---|---|---|---|---|---|---|---|
| classic | desktop | 59 (37.3) | 17 (0.7) | 0.3/0.9/7.4 | 0/804 | 46 (11.4) | 291 (7.0) | 133 (8.7) | 55 (33.3) | 42 (19.2) |
| classic | phone | 57 (27.1) | 17 (0.6) | 0.3/0.9/1.7 | 0/800 | 34 (5.4) | 291 (7.1) | 150 (22.7) | 28 (8.3) | 31 (12.8) |
| lapis | desktop | 62 (39.0) | 17 (0.8) | 0.2/0.9/1.7 | 0/805 | 63 (45.6) | 299 (9.3) | 149 (22.5) | 38 (17.2) | 48 (20.1) |
| lapis | phone | 65 (37.7) | 18 (0.8) | 0.2/0.9/2.1 | 0/804 | 35 (4.3) | 292 (7.6) | 134 (10.1) | 38 (17.5) | 32 (14.3) |
| slate | desktop | 62 (36.4) | 18 (0.8) | 0.4/1.0/1.7 | 0/800 | 24 (6.5) | 293 (7.5) | 149 (19.3) | 40 (18.9) | 49 (26.1) |
| slate | phone | 59 (30.6) | 17 (0.8) | 0.3/1.0/2.3 | 0/799 | 35 (4.0) | 292 (6.7) | 132 (4.6) | 34 (13.4) | 32 (14.0) |
| brutal | desktop | 68 (38.4) | 17 (0.9) | 0.2/0.9/2.1 | 0/803 | 24 (6.8) | 318 (12.0) | 166 (20.1) | 50 (23.3) | 54 (28.9) |
| brutal | phone | 80 (55.7) | 17 (0.8) | 0.2/0.8/1.5 | 0/801 | 35 (4.4) | 299 (12.7) | 150 (13.7) | 30 (9.2) | 34 (16.5) |

**After:**

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search | month view | next month |
|---|---|---|---|---|---|---|---|---|---|---|
| classic | desktop | 31 (11.6) | 18 (1.1) | 0.2/0.8/4.2 | 0/804 | 39 (4.9) | 301 (11.6) | 150 (8.4) | 50 (29.9) | 51 (25.3) |
| classic | phone | 28 (8.1) | 18 (0.7) | 0.2/0.8/1.4 | 0/801 | 35 (4.3) | 295 (7.2) | 132 (10.0) | 28 (8.2) | 31 (13.8) |
| lapis | desktop | 42 (19.8) | 17 (0.8) | 0.2/0.9/1.6 | 0/805 | 63 (45.6) | 305 (20.1) | 150 (16.8) | 41 (20.8) | 48 (20.9) |
| lapis | phone | 35 (14.9) | 19 (1.3) | 0.2/0.9/1.7 | 0/800 | 38 (4.5) | 298 (14.0) | 150 (12.0) | 28 (8.2) | 36 (17.5) |
| slate | desktop | 29 (8.0) | 18 (0.8) | 0.2/0.8/1.3 | 0/803 | 23 (6.5) | 291 (6.3) | 133 (6.1) | 52 (30.1) | 57 (24.6) |
| slate | phone | 33 (6.8) | 18 (1.0) | 0.2/0.8/1.4 | 0/805 | 38 (5.1) | 293 (9.2) | 133 (8.2) | 48 (25.8) | 34 (14.9) |
| brutal | desktop | 30 (9.5) | 18 (1.3) | 0.2/0.9/1.7 | 0/799 | 24 (7.0) | 311 (18.6) | 151 (10.9) | 38 (17.9) | 39 (18.3) |
| brutal | phone | 27 (7.3) | 18 (0.9) | 0.2/0.8/1.5 | 0/803 | 37 (11.5) | 290 (6.6) | 150 (10.9) | 33 (13.2) | 32 (13.8) |

**Debug build** (`flutter test`), the columns that changed. Everything
else stayed about the same; the full tables are printed by the test.

| design | look | design→list before | design→list after | scroll p50/p90/max before | scroll p50/p90/max after |
|---|---|---|---|---|---|
| classic | desktop | 235 (197.2) | 109 (76.3) | 1.0/4.3/15.3 | 0.7/4.2/15.5 |
| classic | phone | 209 (174.5) | 75 (52.9) | 1.0/4.0/11.1 | 0.7/3.7/9.2 |
| lapis | desktop | 189 (155.6) | 76 (50.0) | 0.6/3.9/9.1 | 0.6/3.9/8.6 |
| lapis | phone | 162 (129.5) | 72 (46.0) | 0.5/3.6/17.2 | 0.6/3.6/11.9 |
| slate | desktop | 170 (138.0) | 62 (39.8) | 0.9/3.3/8.9 | 0.5/3.0/11.2 |
| slate | phone | 142 (111.7) | 61 (39.4) | 0.8/3.2/10.4 | 0.5/2.9/7.1 |
| brutal | desktop | 157 (123.9) | 60 (37.5) | 0.5/3.0/9.0 | 0.5/3.0/13.8 |
| brutal | phone | 137 (105.6) | 54 (32.6) | 0.5/2.8/9.8 | 0.5/2.8/15.7 |

Even in a debug build no scroll frame was over 16 ms after the change (one
was before, in Lapis on the phone).

### What this tells us

- **Targets met in every design.** The task list shows well under a second
  after switching to it (about 30 ms), and no scroll frame went over 16 ms
  (worst 4 ms).
- **Switching design (and opening the app) got about twice as fast,** and
  its slowest frame went from 27–56 ms (a visible hitch) to 7–20 ms.
- Search, ticking a task and opening a task were already quick; they stay
  the same. Small differences between runs (a few ms) are noise.
- **Not fixed: the calendar's month view** takes one frame of 20–30 ms on
  desktop when you switch to it or change the month. That's the cost of
  drawing about 120 task chips at once (every day is full with 2,000 tasks;
  with 20 tasks it's about 13 ms). It's one frame when you switch, not
  while scrolling, so it doesn't feel slow. Making it faster would mean
  drawing the chips differently, which would change how the month looks.
- Lapis' "open task" on desktop has one 46 ms frame, before and after.
  It's most likely the first build of its task panel in the run (the
  other designs and Lapis on the phone take 4–12 ms). Not looked into
  further.

## What was changed

1. **Task lists build only the rows on screen.** All four designs used
   `ListView(children: …)`, which creates a widget for every one of the
   2,000 rows on every change (each search letter, each tick). Flutter only
   lays out the visible ones, which is why scrolling was already smooth, but
   the list of widgets was rebuilt each time. Now each design uses
   `ListView.builder` over one shared list of rows
   (`app/lib/ui/shared/tasks/task_rows.dart`). The rows are worked out once
   per change of tasks, filter, sort or collapsed sections (a Riverpod
   provider), not on every build. Rows keep their keys, so a row that moves
   keeps its state.
2. **Tabs are built when first opened.** Each design's shell used an
   `IndexedStack` that built Tasks, Calendar and Settings at start-up, even
   though only one shows. Now `LazyIndexedStack`
   (`app/lib/ui/shared/common/lazy_indexed_stack.dart`) builds a tab the
   first time you open it and keeps it after that. This made starting the
   app and switching designs faster.

Both changes look exactly the same: the design tour's 144 screenshots
(every screen, design and look) are byte-for-byte identical before and
after.

### Checked and fine as they are

- **Database.** Every index the queries need is there (tasks by
  done/deleted, subtasks, tags and reminders by task). Reading all 2,000
  tasks with their subtask counts and tags is one query of a few
  milliseconds, on a background thread. No schema change was needed.
- **No per-row queries.** Rows get their subtask counts and tags from that
  one query, and reminders, categories and devices from shared lookups. No
  row runs its own database query.
- **Grouping, search and calendar logic.** Sorting 2,000 tasks into
  sections takes about 0.5 ms, and the month's calendar items (including
  repeats) about 0.5 ms.

## Memory

Measured on 2026-12-04 for 1.5.0, on the Fedora laptop (16 GB).

**The real release app**, started with an empty database (a separate data folder, `XDG_DATA_HOME=<temp dir>`), read 30 seconds after start from `/proc/<pid>/status` and `smaps_rollup`, three runs each:

| Build | Resident (RSS) | Proportional (PSS) | Private (PSS anon) | Peak RSS |
|---|---|---|---|---|
| 1.4.0 release | 219–229 MB | 149–159 MB | 112–122 MB | 219–239 MB |
| 1.5.0 release | 215–227 MB | 146–158 MB | 108–121 MB | 218–234 MB |

RSS counts the shared libraries (GTK, the Flutter engine) in full; PSS splits them with the other programs that use them, so it is closer to what Taskwise itself adds. For comparison, the installed 1.4.0 with the maintainer's own tasks, after 10 minutes: RSS 216 MB, PSS 145 MB.

**With 2,000 tasks and the new "Open details of a new task"**, in a profile build (`integration_test/memory_test.dart`; the test framework runs inside the app, so a few MB more than a release build):

```bash
cd app
flutter drive --profile -d linux \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/memory_test.dart
```

| Step | RSS (MB) | Change (MB) |
|---|---|---|
| started, no tasks | 231.6 | +0.0 |
| 2,000 tasks in the list | 253.4 | +21.8 |
| +20 tasks, details open (desktop) | 262.1 | +30.5 |
| +20 tasks, details open (phone) | 261.1 | +29.5 |
| +20 tasks, details closed (phone) | 269.8 | +38.1 |
| +20 tasks, details open again (phone) | 264.8 | +33.1 |

Peak: 284 MB. Between runs the numbers move by about 10 MB (the Dart garbage collector decides when to give memory back). Opening the details after each new task costs no lasting memory: the second round with the details open ended lower than the round with them closed, so nothing leaks.

## Lists (1.9.0)

Since 1.9.0 the test also fills five lists with 500 items (a 300-item series list, a third of it rated and in progress, plus four lists of 50) and, after the calendar, times opening the Lists tab, opening the 300-item list, and flinging through it. Run it for one design with `--dart-define=DESIGNS=brutal`.

Profile build, 2,000 tasks and 500 list items, Brutal, Fedora laptop, 2026-12-09:

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search | month view | next month | lists tab | open 300-item list | list scroll p50/p90/max | list frames >16ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| brutal | desktop | 46 (22.0) | 19 (1.6) | 0.2/1.0/5.7 | 0/805 | 47 (13.0) | 316 (22.9) | 234 (31.1) | 44 (22.4) | 39 (19.2) | 21 (3.7) | 46 (10.8) | 0.2/0.8/2.3 | 0/800 |
| brutal | phone | 30 (10.3) | 18 (0.9) | 0.2/1.0/2.0 | 0/803 | 40 (4.8) | 309 (18.4) | 150 (9.2) | 34 (13.6) | 34 (14.9) | 21 (4.3) | 36 (7.3) | 0.2/0.7/3.3 | 0/802 |

The Lists tab shows in about 20 ms, the 300-item list in under 50 ms, and no list frame took more than 16 ms. The 500 items didn't slow the task screens either.

## Lessons (1.10.0)

Since 1.10.0 the test also adds two semesters of 8 subjects (two classes a week each, with reminders, four marks and an exam), so the calendar's week and month views carry a full timetable next to the 2,000 tasks.

Profile build, 2,000 tasks, 500 list items and 16 subjects, Brutal, Fedora laptop, 2026-12-09:

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search | month view | next month | lists tab | open 300-item list | list scroll p50/p90/max | list frames >16ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| brutal | desktop | 27 (7.7) | 18 (1.3) | 0.2/0.8/2.8 | 0/805 | 45 (10.1) | 305 (19.4) | 134 (6.7) | 52 (28.5) | 35 (15.7) | 22 (5.2) | 42 (7.8) | 0.2/0.6/2.6 | 0/799 |
| brutal | phone | 32 (12.9) | 18 (0.9) | 0.2/0.9/1.6 | 0/801 | 35 (4.3) | 306 (21.2) | 150 (9.1) | 37 (15.5) | 33 (16.2) | 25 (7.0) | 51 (12.4) | 0.2/0.7/2.6 | 0/804 |

The month view on the desktop takes about 8 ms longer than without lessons (52 against 44 ms, once, when you switch to it); everything else is unchanged, and no frame while scrolling took more than 16 ms.

## Web

Measured on 2026-11-27 with the release web build (`flutter build web --pwa-strategy=none`, the same files the site serves under `/app/`), in Chrome for Testing 158 on the Fedora laptop, **headless with software rendering** (no GPU). Real browsers with a GPU should do at least as well. 2,000 tasks, spread like the desktop test's, were imported with Settings → Backup → Import from a file (a file made with the same generator idea; no subtasks, tags or reminders).

| What | Result |
|---|---|
| Size of `build/web` | 50 MB on disk. Most of it is the unused renderer variants in `canvaskit/` (37 MB); a browser downloads one of them. |
| `main.dart.js` | 6.5 MB (1.5 MB gzip, 1.2 MB brotli) |
| `sqlite3.wasm` | 744 KB |
| First visit on "Fast 4G" (DevTools' setting: 9 Mbit/s, 562 ms delay), nothing cached | The app's first screen after **6.0 s**; 3.3 MB transferred (brotli). With the 2,000 tasks in the browser's storage, the list shows after **7.2 s**. Later visits start from the service worker's cache: a second or two. |
| Scrolling the list (down and back up, 2,000 tasks) | Median frame 33 ms (about 30 frames a second), 9 in 10 under 50 ms, worst 83 ms. The same measure on the Settings page gave 16.7 ms (60 frames a second). |
| A hard fling through the list | Median 33 ms, worst 117 ms. |
| Switching to the calendar | One slow frame of 367 ms (building the month), then 60 frames a second. |

Scrolling is smooth but not at 60 frames in this software-rendered setup; the native apps' profile numbers above are for a different engine and aren't directly comparable. Nothing here looks like a blocker. Ideas if it ever matters: a smaller first download (the 6.5 MB script is most of it), and checking the list on a real phone.

## Leaner and faster (2.0.0, M22)

On 2026-12-11 the app was trimmed and the slow spots found by the test were fixed, still as 2.0.0. The same test (updated for 2.0.0: 300 series, 50 anime and 50 films as cards, and a Watch later list of 300 names, next to the 2,000 tasks and 16 subjects) was run on the code before and after, in every design, on the same Fedora laptop.

What changed:

- **The Lists tab builds only the cards on screen** (a lazy list of rows), and its search no longer sorts or rebuilds every card for each letter. The 300-item list does the same.
- **Fonts:** cut down to the characters the app needs (Latin with its accents, Greek, Cyrillic, Arabic, punctuation and symbols) by `tool/subset_fonts.sh`: 4.4 MB down to 2.6 MB. The design tour's 416 screenshots are pixel for pixel the same. On the web, only the chosen design's fonts are downloaded (`DesignFonts`), not all 13 files.
- **Loaded only when used:** the map picker and the photo shrinking code are separate parts of the web app.
- **Less code:** the location picker, reminder editor and places page are shared by all designs (they were copies), and so is Lapis's task toolbar; code and texts left over from 1.9.0 and 1.10.0 that no screen used any more are gone. 14 providers of one task, list item or subject now close when nothing shows them.

| What | Before | After |
|---|---|---|
| Hand-written app code (`app/lib`, no blank lines) | 46,908 lines | 45,859 lines |
| of which the four designs' own screens | 21,686 lines | 19,691 lines |
| Generated code | 27,602 lines | 27,174 lines |
| Texts in each language | 871 | 828 |
| Fonts in every download | 4.4 MB | 2.6 MB |
| Web app's main script | 7.8 MB (1.5 MB compressed) | 7.3 MB (1.4 MB compressed), plus 0.5 MB loaded only for the map or a photo |
| Lists tab opens | 148–211 ms, slowest frame up to 168 ms | 22–47 ms, slowest frame 18 ms |
| Lists search (7 letters and clear) | 299–434 ms, slowest frame up to 192 ms | 149–167 ms, slowest frame 11 ms |
| Open the 300-item list | 54–86 ms | 36–42 ms |
| Task screens (switch design, scroll, open, tick, search, calendar) | see the tables | the same: differences either way of up to about 20 ms on one step, as between two runs of the same code |

The search times include the test's own pauses between letters (about 130 ms for the task search too); what matters is that no frame is slow any more.

### Web start

`node tool/web_startup.mjs app/build/web --runs 5` serves a release web build with Brotli, like the site, and opens it in headless Chromium as a phone (390×844) on "Fast 4G" (150 ms, 9 Mbit/s) with the CPU four times slower. It needs Playwright with its Chromium (see the top of the script). Median of 5 runs:

| | Before | After |
|---|---|---|
| First visit: first picture after | 7.3 s | 5.8 s |
| Downloaded before it | 5.1 MB | 3.6 MB |
| Later visit (files in the browser's cache) | 2.3 s | 2.2 s |

What a first visit still downloads before the first picture: the renderer (`canvaskit.wasm`, 1.7 MB), the app's script (1.4 MB) and Brutal's six font files (0.4 MB).

### The full tables

Before:

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search (6 letters, clear) | month view | next month | lists tab | lists search (7 letters, clear) | card scroll p50/p90/max | card frames >16ms | open 300-item list | list scroll p50/p90/max | list frames >16ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| classic | desktop | 29 (8.7) | 18 (1.0) | 0.2/0.9/2.9 | 0/804 | 40 (5.4) | 310 (24.9) | 132 (9.5) | 68 (45.8) | 63 (41.8) | 182 (128.1) | 367 (137.3) | 0.1/0.2/4.0 | 0/795 | 82 (7.6) | 0.1/0.4/1.7 | 0/800 |
| classic | phone | 32 (13.2) | 17 (0.8) | 0.1/0.7/2.5 | 0/800 | 36 (4.3) | 306 (16.0) | 167 (12.1) | 49 (17.1) | 34 (15.7) | 181 (130.5) | 333 (125.1) | 0.1/0.2/0.8 | 0/800 | 75 (7.4) | 0.1/0.4/1.5 | 0/805 |
| lapis | desktop | 38 (17.0) | 18 (0.9) | 0.1/0.8/3.6 | 0/803 | 67 (46.4) | 306 (15.6) | 166 (10.4) | 43 (21.2) | 55 (33.1) | 154 (106.6) | 317 (96.0) | 0.1/0.2/2.7 | 0/800 | 77 (9.2) | 0.1/0.4/2.6 | 0/799 |
| lapis | phone | 34 (15.0) | 17 (0.8) | 0.1/0.8/3.4 | 0/804 | 36 (4.6) | 326 (34.8) | 149 (15.9) | 37 (14.7) | 32 (14.0) | 148 (97.8) | 299 (96.8) | 0.1/0.2/0.8 | 0/804 | 75 (8.7) | 0.1/0.4/2.4 | 0/804 |
| slate | desktop | 29 (10.4) | 17 (0.8) | 0.1/0.7/2.3 | 0/799 | 30 (12.6) | 304 (18.9) | 149 (8.9) | 50 (26.9) | 43 (20.7) | 211 (168.0) | 434 (178.6) | 0.1/0.2/2.8 | 0/795 | 84 (12.0) | 0.1/0.4/2.6 | 0/800 |
| slate | phone | 35 (14.9) | 18 (1.5) | 0.1/0.8/2.7 | 0/803 | 43 (8.9) | 323 (31.9) | 133 (8.9) | 45 (19.3) | 36 (16.3) | 211 (168.1) | 434 (191.8) | 0.1/0.2/2.7 | 0/796 | 86 (13.1) | 0.1/0.4/1.1 | 0/805 |
| brutal | desktop | 28 (8.7) | 17 (0.9) | 0.1/0.7/2.4 | 0/805 | 28 (11.0) | 342 (46.9) | 149 (14.3) | 49 (17.7) | 43 (21.1) | 194 (151.6) | 400 (174.7) | 0.1/0.2/1.9 | 0/797 | 57 (2.7) | 0.1/0.4/1.2 | 0/801 |
| brutal | phone | 34 (15.3) | 16 (0.9) | 0.1/0.8/3.6 | 0/799 | 35 (5.3) | 310 (24.9) | 133 (9.3) | 38 (16.0) | 32 (12.9) | 195 (147.2) | 401 (186.3) | 0.1/0.2/0.8 | 0/793 | 54 (4.7) | 0.1/0.4/1.6 | 0/802 |

After:

| design | look | design→list | tab→list | scroll frame p50/p90/max | scroll frames >16ms | open task | tick done | search (6 letters, clear) | month view | next month | lists tab | lists search (7 letters, clear) | card scroll p50/p90/max | card frames >16ms | open 300-item list | list scroll p50/p90/max | list frames >16ms |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| classic | desktop | 32 (12.8) | 17 (0.9) | 0.1/0.6/2.6 | 0/803 | 46 (11.3) | 315 (25.2) | 135 (10.7) | 58 (35.1) | 41 (19.3) | 47 (12.0) | 150 (4.0) | 0.1/0.6/2.4 | 0/800 | 37 (3.6) | 0.1/0.4/1.7 | 0/802 |
| classic | phone | 28 (8.2) | 18 (0.8) | 0.1/0.7/1.7 | 0/803 | 39 (4.1) | 316 (26.8) | 133 (8.0) | 49 (26.4) | 34 (15.6) | 25 (7.6) | 149 (2.9) | 0.1/0.4/1.9 | 0/801 | 42 (3.0) | 0.1/0.4/0.9 | 0/801 |
| lapis | desktop | 35 (14.3) | 17 (0.9) | 0.1/0.8/1.6 | 0/800 | 76 (42.0) | 307 (20.7) | 150 (7.2) | 51 (23.9) | 36 (16.2) | 26 (7.9) | 150 (4.8) | 0.1/0.6/1.3 | 0/799 | 36 (3.1) | 0.2/0.4/1.2 | 0/800 |
| lapis | phone | 33 (14.4) | 19 (1.4) | 0.1/0.8/1.7 | 0/803 | 38 (4.3) | 323 (37.6) | 150 (13.4) | 34 (14.1) | 32 (13.1) | 22 (4.8) | 150 (4.5) | 0.1/0.4/1.6 | 0/805 | 37 (4.9) | 0.1/0.4/2.3 | 0/800 |
| slate | desktop | 33 (13.2) | 18 (0.9) | 0.1/0.7/1.5 | 0/800 | 41 (4.5) | 302 (13.5) | 133 (6.5) | 61 (38.9) | 44 (20.7) | 40 (18.3) | 149 (5.2) | 0.1/0.9/2.5 | 0/805 | 37 (3.3) | 0.1/0.4/1.7 | 0/805 |
| slate | phone | 26 (6.8) | 18 (1.0) | 0.1/0.7/2.1 | 0/799 | 39 (4.3) | 306 (20.2) | 149 (12.1) | 27 (7.1) | 32 (14.3) | 27 (9.0) | 150 (3.3) | 0.1/0.6/1.9 | 0/801 | 39 (5.1) | 0.1/0.4/1.7 | 0/803 |
| brutal | desktop | 35 (15.8) | 18 (0.8) | 0.1/0.7/1.8 | 0/803 | 47 (14.1) | 307 (15.8) | 133 (6.8) | 41 (18.2) | 37 (16.1) | 33 (15.5) | 167 (11.3) | 0.1/1.1/2.5 | 0/804 | 38 (3.1) | 0.1/0.4/0.9 | 0/802 |
| brutal | phone | 26 (7.5) | 19 (1.3) | 0.1/0.8/2.9 | 0/801 | 37 (4.2) | 310 (19.5) | 133 (9.1) | 49 (27.5) | 33 (15.4) | 30 (12.8) | 149 (4.3) | 0.1/0.6/1.7 | 0/801 | 37 (3.1) | 0.1/0.4/1.3 | 0/805 |
