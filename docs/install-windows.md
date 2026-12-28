# Install Taskwise on Windows 11

The setup program installs Taskwise for you alone. You don't need admin rights. There's also a [portable zip](#the-portable-zip) if you'd rather not run a setup program.

## Install

1. **Download.** Open **[Releases](https://github.com/Krkr8/taskwise/releases/latest)** and download `taskwise-<version>-windows-x64-setup.exe`. If the browser says the file isn't commonly downloaded, choose to keep it.
2. **Open it.** If **"Windows protected your PC"** (SmartScreen) appears, click **More info → Run anyway**. Windows shows this because Taskwise isn't code-signed.
3. **Follow the setup.** It's in English or Arabic, like your Windows. Tick **Create a desktop shortcut** if you want one, then click **Next**. It installs right away.
4. Leave **Launch Taskwise** ticked and click **Finish**. Later you find Taskwise in the Start menu.

**You already use the zip?** Run the setup program over it. Your tasks, your settings and your sign-in stay. If Taskwise is open or in the tray, setup closes it first. If you had extracted the zip into another folder than `%LOCALAPPDATA%\Programs\Taskwise`, delete that folder afterwards: both copies would open the same tasks.

## Update

Taskwise updates itself. When a new version is out, a banner says so; tap **See what's new → Update and restart**. Taskwise downloads it, checks it's a genuine release, replaces its files and starts again. **Settings → About → Check for updates** checks right away. ([How it works](updates.md).)

You can also run the setup program of a newer version. The setup program of an older version refuses to replace a newer Taskwise.

## Uninstall

Windows **Settings → Apps → Installed apps → Taskwise → Uninstall**. It asks whether to delete your tasks and settings on this PC too. **No** keeps them for the next time you install Taskwise. If you don't sync with a server, **Yes** deletes your only copy.

## The portable zip

1. Download `taskwise-<version>-windows-x64.zip` from **[Releases](https://github.com/Krkr8/taskwise/releases/latest)**.
2. **Unblock the zip** (this avoids a security prompt for every file). Right-click the zip → **Properties** → tick **Unblock** at the bottom → **OK**.
3. Right-click the zip → **Extract All…** → enter `%LOCALAPPDATA%\Programs` and click **Extract**. You now have `%LOCALAPPDATA%\Programs\Taskwise\taskwise.exe`. Any other folder works too, if you can write to it.
4. Double-click `taskwise.exe`. For a shortcut, right-click it → **Show more options** → **Pin to Start**, or **Send to → Desktop (create shortcut)**.

It updates itself like the installed one. To update by hand instead (or from versions before 1.2.1, whose updater doesn't work), quit Taskwise (right-click its tray icon → **Quit Taskwise**), then extract the new zip into the same folder and choose **Replace the files in the destination**. Your tasks stay.

To remove it, turn off **Start when I log in** in Taskwise's settings, quit it, and delete its folder and any shortcuts. To erase your tasks too, delete the data folder below.

## Where things are

| What | Where |
|---|---|
| The app | `%LOCALAPPDATA%\Programs\Taskwise\` |
| **Your tasks** (database) | `%APPDATA%\io.github.krkr8\Taskwise\` (built from the app's company and product names; paste the path into the File Explorer address bar to open it) |

## Troubleshooting

- **Windows blocks Taskwise and offers no "Run anyway":** that's **Smart App Control**, which some new PCs have on. It blocks apps that aren't code-signed, the setup program and the zip alike. [Taskwise in the browser](web-app.md) works there.
- **"VCRUNTIME140.dll was not found":** shouldn't happen, because Taskwise comes with the Visual C++ runtime files. If it does, install the "Microsoft Visual C++ Redistributable (x64)" from Microsoft's website.
- **Nothing happens on double-click (zip):** make sure you extracted the zip and aren't running the exe from inside it.
