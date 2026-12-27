# Location reminders on an iPhone

Taskwise on an iPhone is a web app, and a web app can't follow your location. Your iPhone can: Apple's **Shortcuts** app tells Taskwise when you arrive at a place or leave it, and Taskwise sends you that place's reminders.

You set this up once for each place. It takes about 5 minutes. (بالعربية: الدليل نفسه داخل التطبيق، من الإعدادات ← تذكيرات المكان.)

**Taskwise has this guide built in, and it makes your link:** open Taskwise from your Home Screen and go to **Settings → Location reminders → Location reminders on iPhone**. It also opens the first time you add a location reminder there.

## You need

- Taskwise on your Home Screen, signed in, with notifications on (**Settings → Notifications**).
- A server with Taskwise 1.7.0 or later.
- A **saved place** (**Settings → Saved places**). A spot you picked on the map for one task doesn't work until you save it as a place.

## The steps

1. In Taskwise's guide, choose the place and **Arrive** or **Leave**. Tap **Make my link**, then **Copy link**.
2. Make the shortcut:
   1. Open Apple's **Shortcuts** app and tap **+**.
   2. Search for **Get Contents of URL** and tap it.
   3. Tap **URL** in it and paste your link.
   4. Tap the play button **▶** to try it. If your iPhone asks, tap **Allow**.
3. Make it run by itself (iOS 27):
   1. In the same shortcut, tap **Automation** and choose **Arrive** (or **Leave**). If you closed it, tap **Edit** first.
   2. Choose where the place is. A circle of 100 m or more works best.
   3. Tap the arrow next to it and turn off **Confirm Before Run**.
   4. Tap **ⓘ**, then **Privacy**, and turn on **Allow Running When Locked**. Then tap **Done**.
4. Go back to Taskwise's guide. It shows when the shortcut last ran.

**On iOS 26 or older,** step 3 is different: in Shortcuts, tap **Automation**, then **+**. Choose **Arrive** or **Leave** and the place, choose **Run Immediately**, tap **Next**, and pick the shortcut you made.

## If it doesn't work

- **The guide says "Not run yet" after you arrived.** On your iPhone, open **Settings → Privacy & Security → Location Services → Shortcuts** and allow your location. The iPhone also needs internet at that moment.
- **It ran, but nothing came.** Check that an open task has a reminder for this place, that the task notifies this iPhone, and that Focus is off. After a reminder, Taskwise stays quiet for 30 minutes.
- **It reminds you every time, although you chose "Only once" or "Certain hours".** Your server applies these two, and on an encrypted account it can't read them. An older Taskwise app on another device may also have dropped them: update it, then save the reminder again.
- **You get an extra notification that the shortcut ran.** It comes from iOS. That's normal.
- **You signed out of Taskwise.** That ends your links. Sign in, make a new link for each place, and paste it into the shortcut.

## Privacy

- The link holds a random secret. Whoever has it can set off these reminders on your iPhone, and nothing else. To end a link, make a new one for the same place, or sign out.
- The server learns that the link was opened, and when. The place's position isn't part of it. (Saved places are stored on your server like the rest of your Taskwise data.)
