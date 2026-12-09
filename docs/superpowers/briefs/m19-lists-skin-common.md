# M19: a design's look for the Lists screens (shared part of the brief)

Taskwise 1.9.0 adds a **Lists** tab: what you watch (series, anime, films), a watch-later list and plain checklists. The screens are written once, in `app/lib/ui/shared/lists/`, and every design gives them its own look through a small **skin**. Brutal's skin is done; you are making one other design's skin.

Read your design's own brief (`m19-lists-<design>.md`) for which design and what it stands for.

## What to build

1. `app/lib/ui/designs/<design>/lists/<design>_lists_skin.dart`: `class <Design>ListsSkin extends ListsSkin` (the interface is `app/lib/ui/shared/lists/lists_skin.dart`; read all of it). It styles:
   - `pageTitle`: the big title at the top of the Lists tab.
   - `listCard`: one list on the Lists tab (name, type label and icon, item count, the list's colour `Color(data.list.colorValue)`, tap to open). This is where the design's personality should show most.
   - `statTile`: one of the three numbers (episodes this month, hours watched, average rating).
   - `sectionHeader`, `emptyState`, `itemRow` (one item in a list: title, subtitle like "S1 · E5", a ready-made `leading` check box or `trailing` "+1" button, a rating widget, tap), `panel` (the card around a group of controls on an item's page), and `cardExtent` (the list card width in the wide-screen grid; two cards plus 12 px must fit in 688 px).
2. In `app/lib/ui/designs/<design>/shell/adaptive_shell.dart`, change the one line `static const ListsSkin _listsSkin = DefaultListsSkin();` to use your skin, and import it.

Nothing else. **Edit no file outside those two**, except the screenshots in step "Check your work". Don't change the shared screens, the l10n files, other designs or tests. If something in a shared screen blocks a good design, say so in your final report instead of changing it.

## How to design it

- **Use the `frontend-design` skill** (it is installed for you). The brief's visual direction is fixed: your skin must look like it belongs to its design. Study the design before drawing anything:
  - `design/<design>/README.md` (the design's idea) and its screenshots in `design/<design>/*/` (01-tasks, 02-task-detail, 08-settings).
  - The design's theme and widgets: `app/lib/ui/designs/<design>/theme/` and `common/`, and how its task list draws rows and section headers (`tasks/task_list_page.dart`, `tasks/task_tile.dart`).
- **Reference, not a template:** Brutal's skin `app/lib/ui/designs/brutal/lists/brutal_lists_skin.dart` and its screenshots `design/brutal/*/10-lists.png`, `11-list.png`, `12-list-item.png`. Brutal draws each list as a cinema ticket because Brutal is loud. Don't copy the ticket: find the one memorable element that fits *your* design's idea, and keep everything else quiet.
- Use the design's own colours, type and spacing tokens; no new packages, fonts or assets.
- Lessons from Brutal's skin:
  - A `panel` with a coloured background must put a `Material(type: MaterialType.transparency, child: ...)` inside it, or the list tiles in it throw "ListTile background color or ink splashes may be invisible".
  - Leave room for any shadow or outline you paint outside a box (padding on the end and bottom), or neighbouring cards overlap it.
  - Right to left: the Arabic look mirrors everything. Use `EdgeInsetsDirectional` and `AlignmentDirectional`, never left/right.
  - Text in the list's colour block must stay readable on every colour in `categoryPalette` (`app/lib/ui/shared/theme/tokens.dart`): pick dark or white text by the colour's luminance.
  - The tests find things by text and tooltip, so keep the texts the screens pass in visible (don't hide the subtitle, the count label or the stat label).

## Check your work

From `app/` (take ccache off `PATH` first: `export PATH=$(echo $PATH | tr ':' '\n' | grep -v ccache | paste -sd:)`):

    flutter analyze
    flutter test test/ui/lists test/widget/lists_tab_test.dart
    flutter test integration_test/design_tour_test.dart -d linux --dart-define=SHOTS=$PWD/../design --dart-define=DESIGNS=<design>
    cd .. && dart format --output=none --set-exit-if-changed .

All must pass. The design tour writes screenshots to `design/<design>/<look>/`. **Look at your 10-lists, 11-list and 12-list-item screenshots in all four looks** (desktop light, desktop dark, phone light, phone Arabic), fix what looks wrong, and shoot again. Keep only the 10, 11 and 12 screenshots in your commit (`git checkout -- design/<design>/` for the others if they changed).

The machine has 15 GB of memory and another agent may be building at the same time: run one Flutter command at a time.

## Commit

One commit, as the repository's maintainer account, with no names or emails of your own:

    git -c user.name=Krkr8 -c user.email=Krkr8@users.noreply.github.com commit -m "M19: <Design>'s Lists look"

Stage only your skin file, the shell file and the screenshots (never `.claude/` or `.superpowers/`). Then report: what your memorable element is and why it fits the design, which screenshots you checked, and the test results.
