# Changelog

All notable changes to Taskwise are written here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the versions follow [Semantic Versioning](https://semver.org/).

When a version is released, its section becomes the text of the draft GitHub release (see [CONTRIBUTING.md](CONTRIBUTING.md#releases)).

## [Unreleased]

## [2.1.0] - 2026-12-28

### Added

- **Add a device without typing your password.** On a device that is signed in, choose **Settings → Sync → Devices → Add a device**. Scan the code with the new device, or open the link there. The first device then asks whether to let it in, and both show the same number, so you know it's yours. The link works once, for 10 minutes. Update the server first.
- **Ask for an invite.** Someone without an account can ask for one on the sign-in page, with their name and email address. The person who runs the server gets an email and answers it with an invite link. The server needs [two settings](https://github.com/Krkr8/taskwise/blob/main/docs/self-hosting.md#let-people-ask-for-an-invite) for this, and doesn't keep the name or the address.
- **Type the date with the task.** "Math homework tomorrow 5pm" in the quick-add field adds "Math homework", due tomorrow at 5 PM. It works in English and Arabic: today, Friday, next week, in 3 days, 26 December, at 5, 17:30 and more. The date shows under the field before you press Enter. Tap its × to keep the words in the title.
- **Search finds more.** It also looks in subtasks and tags, and finds Arabic words however they are spelled ("أحمد" and "احمد", "مدرسة" and "مدرسه"), in your tasks and in the Lists tab.
- **Connected assistants.** Settings → Sync shows which assistants (Claude, a local AI) can use your tasks, what each may do and when it was last used, and disconnects one with a tap. It's there when your server has [the connector](https://github.com/Krkr8/taskwise/blob/main/docs/claude-connector.md) on.
- **Your lists and semesters in Claude.** Claude, or a local AI, can use your series, films and Watch later lists, and your semesters with classes, attendance and grades, if you allow it: "I watched Dark up to season 2, episode 5", "what do I need in the maths final to pass?". The sign-in page has a new box for it. A connection you have now keeps seeing only your tasks; to add the rest, disconnect it under Connected assistants and connect it again. A program for a local AI has to ask for the new permissions.
- **Done and Snooze on browser reminders.** They work while Taskwise is closed. iPhones and Safari don't show buttons on notifications. On an encrypted account Done opens the task.
- **Tasks Claude adds ring in the browser** without another device syncing first.
- **Import from another app.** Settings → Backup → Import from another app reads the files of Todoist, Google Tasks and calendars (.ics), with due dates, repeats, reminders, subtasks, projects and labels. You see what will be added first, can undo it, and importing a file twice doesn't add its tasks twice.
- **My order.** A new way to sort the task list: drag tasks by their handle into the order you want, within Today, Tomorrow and so on. The order is the same on all your devices. Update every device: an older app that changes a task forgets its place.
- **Location reminders that ring only once, or only at certain hours.** Two switches where you pick the place. On an iPhone they need an account without encryption, because your server has to read them. Update every device: an older app ignores them.
- **A setup program for Windows.** Download it, click through it in English or Arabic, and Taskwise is in the Start menu and in Windows' list of installed apps, where you can uninstall it too. It takes over from the zip and keeps your tasks. The zip is still there. See [Install on Windows](https://github.com/Krkr8/taskwise/blob/main/docs/install-windows.md).
- **Links in notes open.** The web links in a task's notes show as buttons under them. The same goes for lists and subjects.
- **Drag tasks in the calendar with a finger.** Hold a task for a moment, then drag it to another day.
- **Keyboard shortcuts in Classic and Slate,** the same as in Lapis: `Ctrl+N`, `Ctrl+F`, `Ctrl+1` to `Ctrl+4` and `Esc`.

### Changed

- Android syncs in the background about every 15 minutes instead of 30, as often as Android allows.

### Fixed

- A task you add at an hour in the calendar now gets your default reminder, like other tasks with a time.
- Lapis's keyboard shortcuts keep working after you click somewhere outside a text field.
- **Edits are no longer lost when your devices' clocks differ.** If one device's clock was behind, changing a task that another device had just changed could be dropped by the server, and the devices then showed different things. Update every device.
- **The server's nightly copy can be restored.** `npm run nightly` saves one as a file that **Settings → Backup → Import** reads, also for an encrypted account on a device that has its key. See [Backups](https://github.com/Krkr8/taskwise/blob/main/docs/self-hosting.md#backups).

### Security

- The server refuses more setup secrets after 5 wrong ones in 15 minutes, also while there is no account yet.
- Updated server packages with known security problems. None of them could be used against Taskwise as far as we know.

## [2.0.1] - 2026-12-11

A security fix for importing backups. Update every device.

### Security
- **Importing a backup can no longer change this device's own settings.** A backup file (or a record from the sync server) could set the sync server's address, so a tampered file could make the app send your sign-in to another server; it could also change this device's id. Now only the settings that are shared between devices come in: week start, lesson defaults, default reminder and default place radius. Anything else in the file is skipped and counted as skipped.
- A device-only setting stored that way by an earlier version is never sent to the server or written into a backup.

### Fixed
- An imported default place radius outside 30–500 m is kept within those limits.

## [2.0.0] - 2026-12-10

The Lists tab is simpler: your anime, series and films are cards you open straight away, with every episode listed. Lessons are now Semesters, and marking a class takes one tap from the Tasks tab.

### Added

- **Anime, series and films are cards** on the Lists tab. Tap **Add**, choose Anime, Series or Film and type its name. Chips at the top show All, Anime, Series, Films or Watch later.
- **Seasons and episodes from the start:** adding a series or an anime asks how many seasons it has and how many episodes are in each; a film asks how many parts it has. On the show's page, tap the counts to change them: the number of seasons, this season's episodes, or a film's parts.
- **Completed means watched:** setting a show's status to Completed ticks every episode of every season (a film: every part).
- **A film's parts** (for a film series like Dune) are listed on its page when there's more than one: tick and rate each, or **Mark all watched**.
- **Episodes on a show's page:** each season lists its episodes. Tick an episode and it and every earlier one are watched; rate an episode with the stars next to its number. The arrows switch seasons, and **Mark season watched** ticks the whole season. The page shows the average episode rating of the season and of the whole show.
- **Classes this week** in the Tasks tab, after Today: this week's classes, each with **Attended**, **Absent** and **Cancelled** buttons. A marked class stays in the section, marked, until the week is over.
- **Mark a class from the calendar:** tapping a class shows the same three buttons.
- **The web app goes back like an app:** the browser's back button, and the swipe from the screen's edge on an iPhone, close the page or window you're on instead of leaving Taskwise.

### Changed

- **Watch later lists** hold only names: what it is (anime, series or film), notes and a priority. **Pick for me** is inside each Watch later list. **Start watching** turns an entry into a card.
- Your anime, series and film lists from 1.9.0 and 1.10.0 aren't shown as lists any more; their shows are cards. Checklists show as Watch later lists. Nothing is deleted.
- **Lessons are now Semesters.** Subjects have no lectures, and adding a subject asks only for its name, credits and class times; its page then opens, where you can still turn on class reminders.
- The Lists tab has no stats.
- A semester's grades show their names ("Very good", not "veryGood"), each grade row has room for its labels, and the subject and class time windows no longer cut their texts.
- **Phones:** tapping a task that has subtasks shows only its subtasks (Settings → Tasks changes it).
- Today's classes moved from the Today strip to Classes this week. The setting is now **New episodes and exams in Today**.
- **Linux:** with **Start on login**, Taskwise stays in the tray instead of opening its window, as on Windows.
- **Photos:** the server can keep a poster for each list item (stored in S3 storage such as Cloudflare R2; [docs/photos.md](docs/photos.md)), but this version has no way to add one. A photo that is already there shows and can be removed.
- **Faster and smaller:** the Lists tab opens about five times faster with hundreds of titles, and typing in its search no longer stutters. The fonts take 2.6 MB instead of 4.4 MB in every download, and the web app downloads only the fonts of the design you use, so its first start on a phone is about 1.5 s quicker (details in [docs/performance.md](docs/performance.md)).
- **Update the server** if you run your own. It adds a small table by itself.
- **Update all your devices.** On 1.9.0 and 1.10.0, the new cards show inside lists named Series, Anime and Films.

## [1.10.0] - 2026-12-09

### Added

- **Lessons**, on the Lists tab: your semesters, subjects and classes. Each semester has its dates, a colour and its total credits ("24 / 30 credits").
- **Classes:** give a subject its weekly class times and every class of the semester is there. Mark each one **Attended**, **Absent** or **Cancelled** (a holiday); today's classes are at the top of Lessons, so it takes one tap. The subject shows "Absent 3 of 32 · 9%", and its bar warns you at 80% of your absence limit and again at the limit.
- **Lectures** with a status (Attended → Studied → Revised), links to slides or recordings, and notes, with a progress bar per subject.
- **Grades:** quizzes, midterms, finals and assignments, each with its own full mark. Each semester grades as **Custom**, **Bologna** (A to F) or **Semester** (a credit-weighted average, Excellent to Fail), and you can change the pass mark and the grades. **What do I need?** tells you how much of what's left you need to pass or to reach a grade. Averages per semester and across all semesters.
- **Exams and class reminders:** give an exam a date and time and a reminder (at the time, an hour or a day before). Classes can remind you at the start or up to an hour before. A cancelled class doesn't ring, and nothing rings after the semester ends.
- **Lesson defaults** (the button on the Lessons page): the grading new semesters start with, each system's pass mark and grades, and the absence limit and class reminder new subjects start with. They sync to all your devices; what you already made keeps its own.
- **The calendar shows your classes and exams**, with a filter: everything, tasks only, or one semester. Tapping one opens its subject.
- **Show lessons in Tasks** (Settings → Tasks, off by default): today's classes, new episodes and exams at the top of Today. They never become tasks.
- **Delete a season** of a series or an anime (its rating, notes and rated episodes). Your progress stays.

### Changed

- Lessons sync between your devices, are covered by encryption, and are part of the backup file.
- **Update all your devices to see Lessons on each of them.** Older versions keep syncing your tasks and lists and simply don't show Lessons.
- **Update the server too** if you run your own. There's no database change.

### Fixed

- A device you update now also gets what your other devices made while it ran the older version: lessons, and lists for a device that skipped 1.9.0. Its first sync after the update takes a little longer.
- Undo after deleting a list, an item or a semester now also comes back on your other devices when their clocks run a little ahead.

## [1.9.0] - 2026-12-09

### Added

- **A Lists tab** for what you watch and what you want to keep track of: Tasks · Calendar · Lists · Settings, in every design and the web app. Don't need it? Hide it on a device in **Settings → Tasks**.
- **Series and anime:** seasons and episodes, progress like "S2 · E5" with a **+1** button, a status (plan to watch, watching, completed, on hold, dropped), and half-star ratings for the show, each season and each episode. Add where you watch it, who recommended it, how often you rewatched it, notes, and mark favourites.
- **Films:** a rating, the date you watched it, rewatches, and a collection with its part number.
- **Watch later:** a priority, **Pick something for me**, and **Start watching**, which moves the item into one of your series, anime or films lists.
- **Your own lists** with check boxes, for books, games or shopping.
- **Continuing series:** set the day, time and repeat of new episodes, and turn on a reminder if you want one. It says "New episode: …" and when it comes out on every device, opens the show, and never shows in your tasks.
- **Stats and search:** episodes this month, hours watched and your average rating, and a search across all your lists.

### Changed

- Lists sync between your devices, are covered by encryption, and are part of the backup file. Each person has their own lists.
- **Update all your devices to see lists on each of them.** Older versions keep syncing your tasks and simply don't show lists.
- **Update the server too** if you run your own, so it keeps your lists. There's no database change this time. Until then, your lists stay on the device that made them.

### Fixed

- **Android: reminders added on another device are set while Taskwise is closed.** The background sync stopped before setting them, so they only arrived once you opened the app.

## [1.8.1] - 2026-12-09

### Fixed

- **Encryption: a server can't slip in tasks of its own.** Once your device has seen all your tasks encrypted, it ignores readable tasks the server sends, because only the server could have made them.
- **Encryption: turning it off works even if a task on the server was damaged.** The damaged copy is removed, and your device uploads its own.
- **Start over: a device that was off the whole time uploads its tasks again** when it next syncs, in case the server lost them.
- **Self-hosted servers no longer keep deleted text in the database file** (SQLite's `secure_delete`). An older file can be cleaned once with `sqlite3 taskwise.db VACUUM`.

### Changed

- **Update the server too** if you run your own: the first request after the update adds a column to its database. If you use encryption, update all your devices before you turn it off.

## [1.8.0] - 2026-12-09

### Added

- **Encryption, if you want it.** Lock your tasks with a key only you know, before they leave your device. Then nobody can read them on the server, not even the person who runs it. It's off until you turn it on in **Settings → Sync → Encryption**, for your own account. Save the recovery code: without the key, the code and any of your devices, nobody can bring your tasks back. Update all your devices first, because older versions stop syncing with an encrypted account. [What it protects and how it works](https://github.com/Krkr8/taskwise/blob/main/docs/encryption.md).
- **Drag a task to another day** in the calendar, with the mouse.

### Changed

- **Taskwise remembers how your list is sorted** and which sections you collapsed, on each device.
- **Update the server too** if you run your own: the first request after the update adds two columns to its database.

### Fixed

- On phones, the banner about a new version no longer leaves a gap above the app.

## [1.7.1] - 2026-12-09

### Fixed

- **Your changes reach your other devices within seconds again.** They were only sent once a minute, or every 5 minutes with Taskwise out of sight.
- **Windows: Done and Snooze on a reminder work.** They did nothing.
- **Windows: "Start on login" starts Taskwise in the tray.** It opened the window.
- **Windows: the snooze buttons' text fits,** and Taskwise in the tray asks the server less often, as on Linux.
- A reminder of a task without a due date no longer says "Due: Today".

## [1.7.0] - 2026-12-09

### Added

- **Location reminders on the iPhone.** A web app can't follow your location, so Apple's Shortcuts app does it: it tells Taskwise when you arrive at a saved place or leave it, and Taskwise reminds you. A step-by-step guide in the app, in English and Arabic, opens when you add a location reminder on an iPhone, and from **Settings → Location reminders**. It also shows when each shortcut last ran. You need notifications on in the Home Screen app. [The same guide to read](https://github.com/Krkr8/taskwise/blob/main/docs/iphone-location-reminders.md).

### Changed

- **Update the server too** if you run your own: the first request after the update adds two tables to its database. Your other devices send the reminders' texts, so update them as well.

## [1.6.0] - 2026-12-09

### Added

- **Invite friends to your server.** Everyone gets their own account with their own tasks. In **Settings → Sync → People** (only for the person who set the server up), choose **Invite someone** and send the link. Your friend opens it, picks a username and a password, and is in. Each link works once, for 7 days. A page for the people you invite: [docs/friends.md](https://github.com/Krkr8/taskwise/blob/main/docs/friends.md).
- **Manage accounts** on the same page: a password reset link for someone who forgot theirs, pause an account, or remove it (you can undo that for 30 days). It never shows anyone's tasks.
- **Passwords:** **Settings → Sync → Change password**, and **Forgot your password?** on the sign-in page.
- **Two people on one device:** when someone signs in where another person's tasks still are, Taskwise asks whether to remove them or add them to the new account. Before, they were uploaded without asking.
- **Server:** one command saves a copy of the whole database on your computer ([docs/self-hosting.md](https://github.com/Krkr8/taskwise/blob/main/docs/self-hosting.md#backups)).

### Changed

- **Update the server first** if you run your own: the first request after the update changes its database for accounts. Your tasks stay, and your devices stay signed in. Make a copy before. Older apps keep working with the new server.
- **Fewer requests to the server:** a sync is now one request instead of two, and while Taskwise is hidden it syncs every 5 minutes instead of every minute. Your own changes are still sent right away.
- The server's **setup secret** can now also set a new password for the owner, so keep it private.

### Removed

- **The iPhone app** isn't part of the releases any more. It had to be installed again every 7 days. On an iPhone, open [Taskwise in Safari](https://taskwise-web.vercel.app/app/) and add it to the Home Screen.

## [1.5.0] - 2026-12-04

### Added

- **A new task opens its details.** When you add a task from the quick-add field or the calendar, its details open right away, so you can set the date, reminders, subtasks and more. On a computer they open in the panel beside the list, on a phone as their own page. Don't want it? Turn off **Settings → Tasks → Open details of a new task** (each device has its own setting), and the quick-add field stays ready for the next task as before. In the calendar, with the setting off, a new task no longer opens in the side panel either.

## [1.4.0] - 2026-11-28

### Added

- **Reminders in the browser.** The web app can now show your reminders as notifications (Web Push), even while it is closed. Turn them on in **Settings → Notifications → Turn on notifications in this browser**. On an iPhone this works in the Home Screen app (iOS 16.4 or newer). Web notifications have no buttons and no snooze, and location reminders still don't fire in the browser. Your phones and computers plan the browser's reminders (the next 60 days, up to 500) and send the plan to your server, so **they need Taskwise 1.4.0 too** (one of them in the browser's time zone; the browser plans for itself while it's open). If the browser's subscription is lost, it subscribes again by itself the next time the web app opens. See [docs/web-app.md](docs/web-app.md).
- **Server: web reminders.** The sync server sends the notifications. It needs three new settings (VAPID keys: `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT`) and a **redeploy**; see [docs/self-hosting.md](docs/self-hosting.md#web-reminders). **Update the server first** (Vercel: **Sync fork → Update branch**; Docker or Node: get the new code and rebuild). Without them the server works as before and the web app says reminders aren't set up yet. Other apps need nothing.

## [1.3.0] - 2026-11-27

### Added

- **Taskwise in the browser.** The same app now runs in any modern browser, with nothing to install: sign in with your own server's address, and your tasks sync like on any other device (it shows up in Settings → Devices as, for example, "Safari on iPhone"). Brutal and Lapis are available there, in light and dark. After one visit it also starts without internet, and a bar offers **Reload** when there is a new version. On an iPhone, add it to the Home Screen first (the app shows how). Not on the web yet: reminders (planned), location reminders, Siri and shortcuts, background sync and in-app updates. See [docs/web-app.md](docs/web-app.md).
- **A home page** with the download links for every platform and the browser version, in English and Arabic.
- **Server: browser access (CORS).** The sync server now answers requests from browsers. **Redeploy your server** (or update it) before you connect the web app; the other apps don't need anything.

### Changed

- The device list knows a new kind of device, "web". Older apps show it as "other".

## [1.2.1] - 2026-11-27

### Fixed

- **Windows: updates now install.** Before, the update helper never ran (or, on PCs with PowerShell 7, couldn't unzip the update) and Taskwise restarted the old version. The helper now starts reliably, unzips with Windows' own zip support, checks that every file was copied, and writes its steps to the log (**Settings → About → View logs**). If something goes wrong, Taskwise stays open and says the install failed, or the old version starts again.
  - **Update from 1.1.0 or 1.2.0 by hand once**: download `taskwise-1.2.1-windows-x64.zip`, quit Taskwise, and unzip it over your Taskwise folder. Your tasks and settings are kept. Later versions install from the banner.

## [1.2.0] - 2026-11-18

### Added

- **Subtasks under their task.** Tap a task that has subtasks and they unfold right under it on a tree line, in the task list and in the calendar. Tick them there without opening the task. **Settings → Tasks → Tapping a task with subtasks** chooses what a tap does: open the details and show the subtasks (the default), show the subtasks only (an arrow on the row opens the details), or open the details only.
- **Skip a task.** The task details have a **Skip** button next to Done, for when a task isn't needed any more. A skipped task leaves the list and shows in Completed as "Skipped", not as done. Skipping a repeating task brings up the next one. **Undo** is offered right away.

### Changed

- **Repeating tasks don't wait for you any more.** If a repeating task isn't done by the time its next one is due, the missed one stays in **Overdue** and the next one appears on its own (today, or on its next date). Only the first missed one stays in Overdue, so a daily task left for a week doesn't pile up. When you use sync, Taskwise first fetches your other devices' changes, so a task you ticked on your phone isn't copied again on your computer.

## [1.1.0] - 2026-11-12

### Added

- **Siri on the iPhone** ([how to use it](https://github.com/Krkr8/taskwise/blob/main/docs/assistants.md)), in English and Arabic, without opening Taskwise:
  - "Add a task in Taskwise": Siri asks "What's the task?" and adds it.
  - "Add a task with a date in Taskwise": Siri also asks "When is it due?". Say a day ("tomorrow") for an all-day task, or a day and a time ("Friday at 5 pm").
  - "What's on my list in Taskwise": Siri reads the tasks due today and the overdue ones.
  - The commands are in the Shortcuts app too, so they can go on the Action Button or the home screen.
  - A task added by Siri reaches your other devices the next time Taskwise opens or syncs in the background.
- **Updates inside the app** ([how it works](https://github.com/Krkr8/taskwise/blob/main/docs/updates.md)). Taskwise checks for a new version about once a day and shows a banner with what's new. On **Windows and Linux** (AppImage or tar.gz), **Update and restart** downloads it, checks it, installs it and starts the new version. On **Android**, **Update now** hands it to Android's update screen. Your tasks and sign-in are kept. **Settings → About** has **Check for updates** and a switch to turn the daily check off.
  - Every release is signed: Taskwise installs only files listed in a release's `SHA256SUMS` with a valid signature from the Taskwise release key.
  - **iPhone:** iOS apps can't update themselves, so Taskwise only tells you and links to the release. Each release also has a SideStore source, so SideStore can update Taskwise on the phone once its sign-in works.
  - **This version is the last one to install by hand.**
- **Android:** long-press the Taskwise icon for **New task**, which opens Taskwise ready to type. **Share to Taskwise** from any app turns the shared text into a task: the first line (or the page title) is the title, and the rest goes into the notes.

### Changed

- The default reminder for a task's first due time is added in one place now, so every design and Siri behave the same.

## [1.0.0] - 2026-11-07

The first stable version, for every platform: Windows, Linux (AppImage and tar.gz), Android and iPhone. It includes everything from 0.6.1 and 0.7.0 (the Linux AppImage and the Android app), which were never published on their own.

### Fixed

- **The tray menu (Show Taskwise / Quit Taskwise) is back on Windows and Linux.** Right-click the tray icon to open it. The menu didn't open: the tray library shows it only when told which click opens it, and on Linux it didn't even offer the menu to the panel.

## [0.7.0] - 2026-11-07

### Added

- **Android app** (Android 8.0 or newer): `taskwise-<version>-android.apk` on the release page ([how to install](https://github.com/Krkr8/taskwise/blob/main/docs/install-android.md)). Everything the iPhone app does:
  - Time reminders that come on the minute with the app closed and after a restart, with Done and Snooze buttons.
  - **Location reminders** (Arrive / Leave), watched by Android even when Taskwise is closed. The same rules as on the iPhone (an outer area, then a precise check for up to 5 minutes), ported to Kotlin and checked with the same walk simulator. They need "Allow all the time" location access and Google Play services.
  - Sync in the background about every 30 minutes.
  - Backup and logs are saved with Android's "Save to" screen.
- Settings → Location reminders on Android: location access, the debug screen, and a hint about battery savers.

### Changed

- Location reminders made on a computer now say "Only reminds on phones (iPhone and Android)".
- The sync server accepts Android devices. **Deploy the server (push to `main`) before signing in on an Android phone.** Older apps show an Android device as "other".

### Fixed

- **Done** on a reminder at a set date and time now ticks the task off when that day isn't the task's due date (or the task has none). Before, it only opened the task. Repeating tasks still need the reminder of the current occurrence.

## [0.6.1] - 2026-11-07

### Added

- **Linux AppImage:** `taskwise-<version>-linux-x86_64.AppImage` is one file that runs on Debian 12+, Ubuntu 22.04+, Arch, Fedora and most other distributions. Make it executable and open it ([how](https://github.com/Krkr8/taskwise/blob/main/docs/install-linux.md#appimage-any-distribution)). The tar.gz with `install.sh` is still there.

### Changed

- The Linux builds are made on Ubuntu 22.04, so they also run on distributions older than the newest Ubuntu.

### Fixed

- "Start when I log in" works from the AppImage: it starts the AppImage file, not the temporary folder the AppImage runs from.

## [0.6.0] - 2026-11-07

### Added

- **Settings → Backup:** export all your data to a JSON file, and import one again. An import merges: newer changes on the device are kept, tasks deleted since the backup come back, and everything syncs to your other devices. On the iPhone the file is in the Files app → On My iPhone → Taskwise.
- **Settings → About:** the version, and a logs viewer (all lines or problems only, copy, save, clear). Logs never contain task titles, notes, places or passwords.
- Errors nobody expected are written to the log, and the app shows a short message instead of the raw error.
- A README with screenshots, [CONTRIBUTING.md](https://github.com/Krkr8/taskwise/blob/main/CONTRIBUTING.md), a [self-hosting guide](https://github.com/Krkr8/taskwise/blob/main/docs/self-hosting.md) for running the sync server with Docker or Node.js, and this changelog. Draft releases now take their notes from it.

### Changed

- Settings is centred on wide windows (it used to sit on the left half).
- The cloud button in the side bar syncs when you press it (it used to open Settings).
- Taskwise stays fast with 2,000 tasks: the task list builds only the rows on screen, and tabs are built when first opened ([numbers](https://github.com/Krkr8/taskwise/blob/main/docs/performance.md)).

### Fixed

- Long words in the phone's week view no longer break in the middle ("electric / ity"); the title shrinks a little instead.

## [0.5.0] - 2026-11-06

### Added

- Four designs, chosen separately on each device in Settings → Appearance → Design: **Classic** (the original), **Lapis**, **Slate & Indigo** and **Brutal**. Every design has a light and a dark look and works in English and Arabic.
- Desktop keyboard shortcuts in Lapis and Brutal: `Ctrl+N` new task, `Ctrl+F` search, `Esc` closes the open task.
- A new app icon.
- Screenshots of every screen of every design in `design/`, and [docs/architecture.md](https://github.com/Krkr8/taskwise/blob/main/docs/architecture.md), which explains how the code is organised.

### Changed

- **Brutal** is now the default design (cream paper, black outlines, hard shadows). Its dark mode is a warm charcoal.
- The screens moved into `app/lib/ui/shared/` and `app/lib/ui/designs/<name>/`. Your tasks and sign-in are kept.

## [0.4.1] - 2026-11-06

### Fixed

- iPhone location reminders: no more false "arrived" while sitting at home after one noisy indoor position.
- iPhone location reminders: "arrive" is no longer missed after lingering near the place for more than five minutes.
- iPhone location reminders: a wrong "you left" report from iOS is checked with precise positions before a reminder fires.
- Long place names in the reminder chip end with "…" instead of overflowing.

### Changed

- The iPhone's location decisions moved into one piece of code that is tested on Linux with a walk simulator (`tools/geofence_sim`) and Swift unit tests.

## [0.4.0] - 2026-11-05

### Added

- **Location reminders** (they fire on the iPhone only): pick a place on a map (OpenStreetMap, with address search) or a saved place, choose **Arrive** or **Leave**, and set a radius from 30 to 500 m. A reminder fires every time, at most once per 30 minutes.
- Saved places (Home, Work, …) in Settings. Moving a place moves its reminders.
- A default radius for location reminders (synced), a location permission explanation and banner in English and Arabic, and a location debug screen on the iPhone.
- iPhone background sync: iOS can now run a sync in the background and refresh your reminders.

## [0.3.2] - 2026-11-05

### Changed

- The Undo bar fades away after 5 seconds.

## [0.3.1] - 2026-11-03

### Added

- A **main device**: the first device to sign in manages the account's other devices (rename, remove, pass the role on). A lost main device can be replaced with the account password.
- Settings → Notifications → "Send a test notification".
- Reminders whose time has passed are marked in the task.

### Fixed

- Desktop lists can be dragged with the mouse and show scrollbars (Settings did not scroll on Windows).
- The tray menu's **Quit** always exits.
- iPhone: new reminders were not scheduled after a change.

## [0.3.0] - 2026-11-02

This version adds everything since 0.1.1 (there was no 0.2.0).

### Added

- **Sync across devices.** Sign in from Settings → Sync to a server that you host yourself ([guide](https://github.com/Krkr8/taskwise/blob/main/docs/server-setup-vercel.md)). Changes sync within a minute, work offline, and settings like the week start are shared. Settings → Sync → Devices lists your devices.
- **The sync server** (`server/`, TypeScript + Hono): one account, per-device tokens you can revoke, a daily clean-up and backup. It runs on Vercel with Turso, or as a Docker or Node.js server. The [API](https://github.com/Krkr8/taskwise/blob/main/docs/sync-api.md) is documented.
- **Calendar** with a week view and a month view on all platforms.
- **Repeating tasks:** daily, weekly on chosen days, monthly, yearly, every N days/weeks/months, with an end date or count. Completing one creates the next.
- **Time reminders:** at a set time or before the due time, several per task, with **Done** and **Snooze** on the notification. Choose which devices a task reminds on ("Notify on").
- On desktop, Taskwise stays in the tray so reminders keep firing, runs as a single window, and can start when you log in.

## [0.1.1] - 2026-10-30

### Fixed

- iPhone: the keyboard closes when you tap outside a text field or scroll the list.
- Selected options in Settings use the accent colour.

## [0.1.0] - 2026-10-21

The first release.

### Added

- Tasks with notes, due date and time, priority, categories and tags, and subtasks.
- Search, filters and sorting, quick add, and Undo for deletes.
- English and Arabic (right to left), light and dark themes, week start, and time format settings.
- Builds for Linux, Windows and iPhone (unsigned, installed with SideStore or iloader) made by GitHub Actions, with install guides.

[Unreleased]: https://github.com/Krkr8/taskwise/compare/v0.6.0...HEAD
[0.6.0]: https://github.com/Krkr8/taskwise/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/Krkr8/taskwise/compare/v0.4.1...v0.5.0
[0.4.1]: https://github.com/Krkr8/taskwise/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/Krkr8/taskwise/compare/v0.3.2...v0.4.0
[0.3.2]: https://github.com/Krkr8/taskwise/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/Krkr8/taskwise/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/Krkr8/taskwise/compare/v0.1.1...v0.3.0
[0.1.1]: https://github.com/Krkr8/taskwise/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/Krkr8/taskwise/releases/tag/v0.1.0
