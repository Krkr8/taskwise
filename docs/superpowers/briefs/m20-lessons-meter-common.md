# M20: a design's progress bar for the Lessons screens (shared part of the brief)

Taskwise 1.10.0 adds **Lessons** to the Lists tab: semesters, subjects with weekly classes and attendance, lectures, grades and exams. The screens are shared (`app/lib/ui/shared/lists/lessons/`) and take each design's Lists look from its skin (`app/lib/ui/designs/<design>/lists/<design>_lists_skin.dart`, made in M19). They need one new piece from the skin: **`meter`**, a bar for how far something got:
- absences against the subject's limit ("Absent 2 of 36 · 5.6%"), which turns to a warning near the limit and a strong warning over it;
- lecture progress ("Lectures 50%").

Read your design's own brief (`m20-lessons-<design>.md`) for which design and what it stands for.

## What to build

1. Override `meter` in your design's skin class. The interface and the default look are in `app/lib/ui/shared/lists/lists_skin.dart`; read all of it:

       Widget meter(BuildContext context, {required double value, MeterLevel level = MeterLevel.normal, String? label});

   - `value` is 0 to 1 (clamp it). `level` is `MeterLevel.normal`, `warn` (close to a limit) or `over` (at or over it). The three must be clearly different, and not by colour alone: the `label` text above the bar carries the words, so make the label heavier or tinted at `warn`/`over` too.
   - `label`, when given, sits above the bar and must stay visible (the tests find it by text).
   - Right to left: in Arabic the bar fills from the right. A `LinearProgressIndicator` does that by itself; if you paint it yourself, check `Directionality`.
2. Look at **every Lessons screen** in your design and fix what looks wrong **inside your skin file only** (for example a card or row style that doesn't suit these screens).

**Edit only files in `app/lib/ui/designs/<design>/lists/`**, plus the screenshots below. Don't change the shared screens, the l10n files, other designs or tests. If something in a shared screen blocks a good result, say so in your final report instead of changing it.

## How to design it

- **Use the `frontend-design` skill.** The direction is fixed: the bar must belong to its design. Study `design/<design>/README.md`, the design's theme (`app/lib/ui/designs/<design>/theme/`) and its existing Lists skin first.
- **Reference, not a template:** Brutal's `meter` in `app/lib/ui/designs/brutal/lists/brutal_lists_skin.dart` is an ink-outlined ruler with ticks at the quarters and a flat fill (cobalt, yellow when close, tomato over). Its screenshots: `design/brutal/<look>/13-lessons.png`, `14-semester.png` (the bars), `15-subject.png`, `16-tasks-today-strip.png`. Brutal is loud; find what fits *your* design and keep it quiet if your design is quiet.
- Use the design's own colours and tokens; no new packages, fonts or assets. Check the warning colours read well in light and dark.

## Check your work

From `app/` (take ccache off `PATH` first: `export PATH=$(echo $PATH | tr ':' '\n' | grep -v ccache | paste -sd:)`):

    flutter analyze
    flutter test test/ui/lists test/widget/lists_tab_test.dart test/widget/lessons_in_tasks_test.dart
    flutter test integration_test/design_tour_test.dart -d linux --dart-define=SHOTS=$PWD/../design --dart-define=DESIGNS=<design>
    cd .. && dart format --output=none --set-exit-if-changed .

All must pass. The tour writes screenshots to `design/<design>/<look>/`. **Look at 13-lessons, 14-semester, 15-subject and 16-tasks-today-strip in all four looks** (desktop light, desktop dark, phone light, phone Arabic), fix what looks wrong, and shoot again. Keep these screenshots in your commit: `06-calendar-week`, `07-calendar-month`, `13-lessons`, `14-semester`, `15-subject`, `16-tasks-today-strip` (the calendar now shows classes). Run `git checkout -- design/<design>/` for any other screenshot that changed.

The machine has 15 GB of memory and other agents may be building at the same time: run one Flutter command at a time.

## Commit

One commit, as the repository's maintainer account, with no names or emails of your own:

    git -c user.name=Krkr8 -c user.email=Krkr8@users.noreply.github.com commit -m "M20: <Design>'s Lessons bar"

Stage only files in `app/lib/ui/designs/<design>/lists/` and the screenshots (never `.claude/` or `.superpowers/`). Then report: how your bar looks and why it fits the design, which screenshots you checked, anything in the shared screens that looked wrong, and the test results.
