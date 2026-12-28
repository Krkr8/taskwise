# Updates inside the app

From version 1.1.0 on, Taskwise updates itself on Windows, Linux and Android. The web app is always the newest version.

## What you see

- About 15 seconds after Taskwise starts, and then about once a day while it runs, Taskwise asks GitHub for the newest **published** release. Drafts and pre-releases are ignored.
- If it's newer, a banner says **Taskwise 1.2.0 is available**. **See what's new** shows the release notes and the button for your device. **Later** hides the banner until Taskwise restarts.
- **Settings → About** has **Check for updates** (checks now) and **Check for updates automatically** (on by default, per device).

| Device | What the button does |
|---|---|
| Windows (the setup program or the portable zip) | **Update and restart**: downloads the zip to `%TEMP%`, checks it and starts a hidden helper (a PowerShell script, `app/lib/update/windows_update.dart`). Taskwise quits; the helper waits for it, unzips the update, copies the new files over the folder (adding and replacing, never deleting) and starts Taskwise again. If the setup program installed Taskwise, the helper also writes the new version into Windows' list of installed apps. It writes each step to `%TEMP%\taskwise-update.log`, which the next start moves into Taskwise's own log. If copying fails, the old version starts again. Updates work from 1.2.1 on; 1.1.0 and 1.2.0 have to be updated by hand once. |
| Linux AppImage | **Update and restart**: downloads the new AppImage next to the old one, checks it, replaces the file (same name and place) and starts it. |
| Linux tar.gz (installed with `install.sh`) | **Update and restart**: downloads the tar.gz, checks it, swaps `~/.local/share/taskwise` for the new version and starts it. |
| Android | **Update now**: downloads the APK, checks it and hands it to Android. The first time, Android asks to **Allow from this source** for Taskwise; then it shows **Do you want to update this app?**. Taskwise closes after updating; open it again. |
| iPhone app (up to 1.5.0) | It isn't released any more. It still shows the notice; [use the web app instead](web-app.md#on-an-iphone-add-it-to-the-home-screen). |
| Run from the source (`flutter run`), or an unknown install | A notice and **Open download page**. |

Tasks, settings and the sync sign-in are stored apart from the program (in the app's data folder), so an update keeps them.

**If an update didn't install** (Taskwise came back as the old version): **Settings → About → View logs** shows the update helper's steps, as lines starting with `Update helper:` under `update`. A line with `FAILED` says which step went wrong, for example `Taskwise was still running after 60 s` or a robocopy exit code of 8 or more (a file couldn't be copied).

## Why it's safe

Every release has two extra files, made by the release workflow:
- `SHA256SUMS`: the SHA-256 fingerprint of every file in the release.
- `SHA256SUMS.sig`: an **Ed25519 signature** of `SHA256SUMS`, made with the Taskwise release key.

The app has the public half of that key built in (`app/lib/update/update_key.dart`). Before installing, it:
1. downloads `SHA256SUMS` and the signature, and refuses both unless the signature matches the built-in key;
2. downloads the update file and checks its SHA-256 against the signed list;
3. deletes the file and installs nothing if either check fails ("The download didn't pass the safety check").

So a changed file, or a release someone else made, is never installed, even if the download address were tampered with. Android also checks that the APK is signed with the same key as the installed app.

## The release key (maintainer)

- **Private key:** `~/.config/taskwise/update-signing-key.pem` on the maintainer's machine, and the GitHub secret **`UPDATE_SIGNING_KEY`** (repository → Settings → Secrets and variables → Actions). Never commit it or paste it anywhere else. To set the secret from the file:
  ```bash
  gh secret set UPDATE_SIGNING_KEY --repo Krkr8/taskwise < ~/.config/taskwise/update-signing-key.pem
  ```
- **Public key:** `app/lib/update/update_key.dart`.
- **Signing:** the release workflow runs `tool/sign_release.sh dist`. It writes `SHA256SUMS` and `SHA256SUMS.sig`, then checks the signature against the public key in the app, so a release signed with the wrong key fails the workflow instead of failing on people's devices.
- **Back the key up** (in a password manager, for example). If it is lost, apps already installed can't take updates signed with a new key: put the new public key in `update_key.dart`, release, and install that version by hand once on every device.
- **If it leaks:** make a new key (`openssl genpkey -algorithm ed25519 -out ~/.config/taskwise/update-signing-key.pem`), replace the secret and the public key (`openssl pkey -in <key> -pubout -outform DER | tail -c 32 | base64`), release, and install that version by hand everywhere.

## Testing an update without a real release

- **Unit tests:** `app/test/update/` (checking, signatures, tampered files, the Linux installers on real files, the restart helper, the openssl/Dart signature format, the Windows helper's script, start command and log).
- **Windows, for real:** CI's `windows-updater` job (`.github/workflows/ci.yml`) installs 1.1.0 on a Windows runner, runs the helper from `windows_update.dart` the way the app starts it, and checks that every file is then the 1.2.0 one and the helper's log says `updated`.
- **The setup program, for real:** CI's `windows-build` job runs `tool/test_windows_installer.ps1` with the app it just built: setup over the released 2.0.1 zip while it runs, an update by the helper, an older setup (refused), uninstalling, and a fresh install. The setup program is kept with the run for 7 days as `windows-setup`, to try by hand.
- **Against a local fake release** (what was done for M12 on the Android emulator):
  1. Build the app with `--dart-define=TASKWISE_UPDATE_URL=http://10.0.2.2:8765/latest` (the emulator's address for the laptop; on the laptop itself use `127.0.0.1`). Debug builds on Android allow plain HTTP for this; release builds don't.
  2. Build a "newer" one with `--build-name=1.2.0 --build-number=<higher>` and put it in a folder `download/`.
  3. `UPDATE_SIGNING_KEY="$(cat ~/.config/taskwise/update-signing-key.pem)" tool/sign_release.sh download`, then write a `latest` file in the GitHub release JSON shape (`tag_name`, `body`, `assets` with `name` and `browser_download_url`).
  4. `python3 -m http.server 8765` in the folder above `download/`, start the old build, and wait 15 seconds for the banner.
- A build can trust a different key with `--dart-define=TASKWISE_UPDATE_KEY=<base64 public key>` (for forks).
