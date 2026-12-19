# Encryption

With encryption on, your tasks are locked on your device before they go to the server. Nobody can read them there, not even the person who runs it. It's optional, and each person decides for their own account. (بالعربية: [في الأسفل](#التشفير).)

## Turn it on

First update Taskwise on **all your devices** to 1.8.0 or newer. Older versions stop syncing once encryption is on.

1. Open **Settings → Sync → Encryption** and choose **Turn on encryption**.
2. Choose an **encryption key**: at least 12 characters, and not your password. Four random words are a good key. Enter your Taskwise password too.
3. Taskwise shows your **recovery code**. Write it down or save it in a password manager. Taskwise won't show it again.
4. Type the last 4 characters of the code, so that Taskwise knows you saved it. That's it.

On each of your other devices, Taskwise then asks for your encryption key, **once**. The recovery code works too. Until then you can keep using Taskwise there; only syncing waits.

## Forgot the key?

- **One of your devices is still unlocked:** open **Settings → Sync → Encryption → Change the encryption key** there.
- **You have the recovery code:** type it instead of the key. Then change the key.
- **Neither:** choose **Forgot it? → Start over** on a locked device. This deletes the unreadable tasks on the server and turns encryption off. The tasks on that device are uploaded again, and so are those on your other devices when they next sync (since 1.8.1, even on a device that was switched off the whole time). Tasks that aren't on any of your devices are lost.

A password link from the person who runs the server lets you sign in again, but it **never** opens your tasks. If you lose the key, the recovery code and all your devices, your tasks are gone for good.

## Turn it off

**Settings → Sync → Encryption → Turn off encryption** makes the tasks readable on the server again. Your other devices ask you before they sync without encryption.

## What it protects

| | Can the person who runs the server see it? |
|---|---|
| Titles, notes, subtasks, dates, places, categories, tags | No |
| Your lists: their names, what's in them, ratings, notes, who recommended something, what you watched when (1.9.0) | No |
| Your lessons: semesters, subjects, class times and rooms, which classes you missed, lectures and their links, grades and exam dates (1.10.0) | No |
| The photos of your list items and their thumbnails (2.0.0) | No |
| The text of your reminders | No |
| Your username, your devices' names, when they sync | Yes |
| How many tasks you have, and when you change them | Yes |
| How many photos you have, and their sizes (photo and thumbnail) | Yes |
| When your browser should remind you, and which place a location reminder on an iPhone belongs to (not its name) | Yes |

It also keeps Claude out: the [Claude connector](claude-connector.md) can't be connected to an encrypted account. If Claude is connected already, it can't read or change anything from the moment encryption is turned on, until it is turned off again. The same goes for a local AI bot.

And what it can't do:

- **In a browser you trust the website.** Whoever runs the website could change it so that it steals keys. If you don't trust them that far, use the Windows, Linux or Android app.
- **It doesn't lock your device.** Whoever can use your unlocked phone or computer can read your tasks.
- **Old copies stay readable.** Turning it on deletes the server's own nightly copies of your tasks. Copies that the person who runs the server saved elsewhere before that, and the database's own history, still hold them.

---

<div dir="rtl">

# التشفير

عند تشغيل التشفير تُقفل مهامك وقوائمك على جهازك قبل إرسالها إلى الخادم، فلا يستطيع أحد قراءتها هناك، ولا حتى من يدير الخادم. التشفير اختياري.

1. حدّث Taskwise على **كل أجهزتك** إلى الإصدار 1.8.0 أو أحدث.
2. افتح **الإعدادات ← المزامنة ← التشفير**، واختر **تشغيل التشفير**.
3. اختر **مفتاح تشفير** من 12 حرفًا على الأقل، يختلف عن كلمة مرورك.
4. احفظ **رمز الاسترداد** في مكان آمن، فلن يظهر مرة أخرى.

ثم أدخل مفتاح التشفير مرة واحدة على كل جهاز من أجهزتك.

**هل نسيت المفتاح؟** غيّره من جهاز مفتوح، أو استخدم رمز الاسترداد. إذا فقدت المفتاح والرمز وكل أجهزتك، فقدت مهامك نهائيًا ولا يستطيع أحد استعادتها.

</div>

---

## How it works

For people who read code. The app's side is `app/lib/encryption/vault.dart` and `app/lib/sync/`, the server's side `server/src/sync/encryption.ts`, and the API is in [sync-api.md](sync-api.md#encryption).

- **The data key:** 256 random bits, made on the device that turns encryption on, kept in each unlocked device's keychain (in a browser: its storage). Signing out deletes it.
- **Sealing:** AES-256-GCM with a random 96-bit nonce. A sealed record shows only `id`, `updatedAt`, `deleted`, `updatedByDevice` and `taskId`. All of those but `updatedByDevice`, plus the record's type and the key id, are authenticated, so the server can't put one record's contents into another or change its date.
- **The wrapped keys:** the server stores the data key twice, encrypted with the encryption key (Argon2id, 46 MiB, 1 pass, a 16-byte salt) and with the recovery code (24 random characters, 120 bits, HKDF-SHA256). The Argon2id settings are fixed in the app, so a server can't weaken them. Changing the key wraps the same data key again.
- **The key id** names the data key and isn't secret. Every sync sends it, and the server refuses a different one. That stops old apps and locked devices alike, and they keep their unsent changes.
- **No silent downgrade:** a device that has seen its account encrypted never sends readable tasks because the server says encryption is off. It stops and asks.
- **Web reminders:** the apps seal the texts with a key derived from the data key (HKDF), and the browser's service worker opens them. It never holds the data key itself.
- **Interrupted half-way?** Any unlocked device that syncs sees that some records aren't sealed yet, and carries on.
- **Made-up records (1.8.1):** once a device has seen the whole account sealed, it refuses readable records: only the server could have made them. While encryption is being turned off, each record made readable carries its sealed form (`encCopy`) as proof, and devices open that instead of trusting the readable text. The server removes the proofs once encryption is off.
- **A record that doesn't open** (changed on the server, or damaged) is skipped while syncing. Turning encryption off removes it from the server, and the device that turns it off uploads its own copy once it's off.
- **Starting over** is counted on the server. A device that sees the count go up uploads everything it has, in case the server lost it.
- **The server's database:** a self-hosted server (a `file:` database) tells SQLite to overwrite what it deletes (`secure_delete`), so the readable form of a sealed task doesn't stay in the file. Turso keeps its own history for restores (see your plan), and backups made before encryption was turned on stay readable.
- **Not covered:** a malicious server can withhold changes, or hand out an older version of a record it already had to a device that doesn't have a newer one. A device that hasn't yet seen the account fully sealed (one just unlocked while some records aren't) takes readable records as they come, and so does everyone once encryption is off. A device that has never been unlocked believes the server when it says encryption is off.
