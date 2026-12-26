# Host your own Taskwise sync server

Taskwise works without a server. A sync server keeps your devices in step: a task you add on the laptop shows up on the phone. The server is yours: your data stays in your own database. You can [invite other people](#invite-people); everyone has their own account and tasks.

There are two ways to run it. Pick one.

| | A. Vercel + Turso | B. Docker or Node.js |
|---|---|---|
| Cost | Free | Free, if you already have a machine that is always on |
| You look after | Nothing | The machine, updates, HTTPS and backups |
| Best for | Most people | People who already run their own server |
| Time | About 20 minutes | About 20 minutes |

In both cases the app finds the server through one address (for example `https://taskwise.example.com`). You type it in the app under **Settings → Sync → Connect to your server**.

Everything below uses placeholders like `PASTE-SETUP-SECRET`. **Never share your real secrets, and never put them in a file in the repository.**

## What the server needs

The server reads these settings from environment variables:

| Name | Required | What it is |
|---|---|---|
| `DATABASE_URL` | Yes | Where the data is kept. `libsql://<db>-<org>.turso.io` for Turso, or `file:/path/to/taskwise.db` for a file on your machine. |
| `DATABASE_AUTH_TOKEN` | Only for Turso | The Turso token. Leave it out for a local file. |
| `SETUP_SECRET` | Yes | A long random secret you type when you create your account. Without it, anyone who finds the address could claim the account first. It also sets a new password for your account if you forget it, so keep it, and keep it private. |
| `CRON_SECRET` | Yes, for the daily job | A long random secret that lets only you (or Vercel) run the daily clean-up and backup. |
| `MAX_ACCOUNTS` | No | How many accounts the server may have, yours included. Default `20`. |
| `RESEND_API_KEY`, `INVITE_REQUESTS_TO` | No | Lets people without an account ask you for an invite by email. See [below](#let-people-ask-for-an-invite). |
| `PHOTOS_S3_…` | No | Photo storage for list items (2.0.0). See [photos.md](photos.md). |
| `MCP_PUBLIC_URL`, `MCP_ACCOUNTS` | No | The connector for Claude and a local AI bot. See [claude-connector.md](claude-connector.md). |
| `PORT` | No | The port of the plain Node server. Default `8787`. Not used on Vercel. |

The server creates its tables by itself on the first request.

Make the two secrets like this, and keep them in a password manager:

```bash
echo "SETUP_SECRET=$(openssl rand -base64 32)"
echo "CRON_SECRET=$(openssl rand -hex 32)"
```

---

## A. Vercel + Turso (free, nothing to maintain)

Vercel runs the server code and Turso keeps the data. Both have a free plan that is plenty for one person (checked on 2026-10-31: about 45,000 requests a month with three devices, against a limit of 1,000,000; each more person with two devices adds about 30,000).

In short:

1. Make the two secrets (above).
2. On [turso.tech](https://turso.tech), create a database called `taskwise` close to you. Copy its URL (`DATABASE_URL`) and make a token for it (`DATABASE_AUTH_TOKEN`).
3. On [vercel.com](https://vercel.com), import your copy (fork) of the repository. Set **Root Directory** to `server` and add the four environment variables.
4. Deploy, then set the Vercel function region close to your Turso database.
5. Check `https://<your-app>.vercel.app/api/v1/health`.

Every click and command is in **[server-setup-vercel.md](server-setup-vercel.md)**. It also explains how to create your account, change secrets later and look at the backups. Vercel runs the daily job for you (`server/vercel.json`). The same file rewrites `/api/v1/...` to the server code, because the queue function for web reminders lives in the `api/` folder.

---

## B. Docker or plain Node.js on your own machine

Use this if you have a computer or a small VPS that is always on.

You need either Docker (or Podman) or Node.js 24, a way to reach the machine from your devices, and a domain name for HTTPS (see "HTTPS" below).

### 1. Put the secrets in a file

Make a file outside the repository, readable only by you:

```bash
printf 'SETUP_SECRET=%s\nCRON_SECRET=%s\n' "$(openssl rand -base64 32)" "$(openssl rand -hex 32)" > ~/taskwise-server.env
chmod 600 ~/taskwise-server.env
```

Open the file once to copy the two values into your password manager. The examples below use this file.

### 2a. With Docker (or Podman)

From the repository root:

```bash
docker build -t taskwise-server server
docker run -d --name taskwise --restart unless-stopped \
  -p 127.0.0.1:8787:8787 \
  -v taskwise-data:/data \
  --env-file ~/taskwise-server.env \
  taskwise-server
curl http://localhost:8787/api/v1/health
```

You should see `{"status":"ok","apiVersion":1,...}`.

- The data is a SQLite file in the `taskwise-data` volume (`/data/taskwise.db`). The image sets `DATABASE_URL` for you.
- `-p 127.0.0.1:8787:8787` makes the server reachable only from the machine itself. The reverse proxy (below) is the only way in from outside. Use `-p 8787:8787` only if you really want direct access.
- To use Turso instead of the file, add `DATABASE_URL=libsql://...` and `DATABASE_AUTH_TOKEN=...` to the env file. The volume is then not needed.
- With Podman, use `podman` instead of `docker`.

### 2b. With plain Node.js

You need Node.js 24 (see [dev-setup-fedora.md](dev-setup-fedora.md), step 3). From the repository root:

```bash
cd server
npm ci
npm run build
echo 'DATABASE_URL=file:/var/lib/taskwise/taskwise.db' >> ~/taskwise-server.env
node --env-file="$HOME/taskwise-server.env" dist/node.js
```

Make the folder for the database first (`sudo mkdir -p /var/lib/taskwise && sudo chown "$USER" /var/lib/taskwise`), or pick another path. `npm start` also works (it runs `node dist/node.js`), but it does not read an env file, so set the variables in your shell first.

To keep it running after you log out, use a service manager. A minimal systemd unit, saved as `/etc/systemd/system/taskwise.service` (change `youruser` and the paths):

```ini
[Unit]
Description=Taskwise sync server
After=network.target

[Service]
User=youruser
WorkingDirectory=/home/youruser/taskwise/server
ExecStart=/usr/bin/node --env-file=/home/youruser/taskwise-server.env dist/node.js
Restart=on-failure

[Install]
WantedBy=multi-user.target
```

Then `sudo systemctl daemon-reload && sudo systemctl enable --now taskwise`. Check `node` is at `/usr/bin/node` with `which node`, and fix the path if it isn't.

### 3. HTTPS

The app sends your password and a login token to the server, so the server must be reached over **HTTPS**. The Taskwise server speaks plain HTTP, so put a **reverse proxy** in front of it. [Caddy](https://caddyserver.com) is the easiest, because it gets and renews a free certificate by itself. You need a domain name that points to your machine (here `taskwise.example.com`), and ports 80 and 443 open. A `Caddyfile`:

```
taskwise.example.com {
    reverse_proxy 127.0.0.1:8787
}
```

Start Caddy (`sudo systemctl enable --now caddy`) and check:

```bash
curl https://taskwise.example.com/api/v1/health
```

Any other proxy (nginx, Traefik) works too. It must pass the real client address in an `X-Forwarded-For` header. Caddy does this by default.

**Why the proxy matters for security.** The login rate limit counts failed attempts per username and per client address, and it reads the address from `X-Forwarded-For`. Anyone who reaches the server directly can put any value in that header, so the per-address limit only works when a proxy you control sets it. Only the per-username limit is reliable without one. So: let the proxy be the only way in (that is why the Docker example listens on `127.0.0.1`), and keep the account password long.

### 4. Create your account

You do this once. Choose a username and a password of at least 10 characters. In the app: **Settings → Sync → Connect to your server → Is it a new server of yours? Create its account**. Or from a terminal:

```bash
curl -X POST https://taskwise.example.com/api/v1/auth/setup \
  -H 'Content-Type: application/json' \
  -d '{"setupSecret": "PASTE-SETUP-SECRET", "username": "me", "password": "PASTE-A-LONG-PASSWORD"}'
```

The reply `{"username":"me"}` means it worked. A second try says the account already exists. Keep `SETUP_SECRET` safe: **whoever has it can set your password**, and you need it if you forget yours (**Forgot your password? → It's my server** on the sign-in page).

### 5. The daily job

Once a day the server deletes old deleted records (older than 90 days), deletes old login attempts and links, deletes accounts you removed 30 days ago, and saves a copy of everyone's data (it keeps the last 7). On Vercel this runs by itself. On your own machine you have to call it. Add a line to your crontab (`crontab -e`), with your real cron secret:

```
0 3 * * * curl -fsS -H "Authorization: Bearer PASTE-CRON-SECRET" http://localhost:8787/api/v1/cron/daily
```

The server runs fine without it, but its database grows slowly and the nightly copy is not made.

### Backups

You have several safety nets. Use more than one.

- **Your devices.** Every device keeps a full copy of your data, because Taskwise is local-first. If the server is lost, sign in to a new server from a device and the data is uploaded again.
- **The nightly copy.** The daily job (above) saves everyone's records in the `backups` table of the same database, and keeps the last 7 of each account. To bring something back from one, use Node.js 24 with your `DATABASE_URL` and `DATABASE_AUTH_TOKEN` (or `DATABASE_URL=file:/path/to/taskwise.db`), here in a file called `taskwise-server.env`:
  ```bash
  cd server
  npm ci
  (set -a; . ~/taskwise-server.env; set +a; npm run nightly)        # lists the copies, each with a number
  (set -a; . ~/taskwise-server.env; set +a; npm run nightly -- 12)  # saves copy 12 as a file
  ```
  Then open that file in the app, signed in to the same account, with **Settings → Backup → Import**. It works like any import: what was deleted since comes back, and what you changed since stays as it is now. The file holds the person's tasks, so delete it afterwards. A copy of an [encrypted](encryption.md) account can't be read, but it can be imported on a device that has the account's key.
- **A copy of the database.** This is the one that survives losing the machine. For the Docker setup, stop the server for a moment, copy the files, and start it again:
  ```bash
  docker stop taskwise
  docker run --rm -v taskwise-data:/data -v "$PWD":/backup alpine sh -c 'cp /data/taskwise.db* /backup/'
  docker start taskwise
  ```
  On Fedora (and other systems with SELinux), write `-v "$PWD":/backup:Z` instead, or the copy is refused with "Permission denied".

  For plain Node, stop the service and copy `taskwise.db` (and any `taskwise.db-wal` and `taskwise.db-shm` next to it). Store the copy somewhere else, such as another machine.
- **A copy on your computer.** For a Vercel server (or any other), this saves the whole database as one file in `~/.local/share/taskwise-backups`, and keeps the newest 14. You need Node.js 24 and your `DATABASE_URL` and `DATABASE_AUTH_TOKEN`, here in a file called `taskwise-server.env`:
  ```bash
  cd server
  npm ci
  (set -a; . ~/taskwise-server.env; set +a; npm run backup)
  ```
  The file holds everyone's tasks (those of people who use [encryption](encryption.md) can't be read), so keep it private.

  Since 1.8.1 a server on a `file:` database overwrites what it deletes (SQLite's `secure_delete`). A file from an older server may still hold old bytes in its free space; `sqlite3 taskwise.db VACUUM` (with the server stopped) rewrites it without them. To use it, run a server on it with `DATABASE_URL=file:/path/to/the-file.db`, and sign in there.
- **JSON export.** Settings → Backup in the app exports all your data to a JSON file, and imports it again.

### Update the server

```bash
cd taskwise
git pull
docker build -t taskwise-server server
docker stop taskwise && docker rm taskwise
# then run the "docker run" command from step 2a again
```

The data stays in the `taskwise-data` volume. For plain Node, run `git pull`, `npm ci` and `npm run build` in `server/`, then restart the service. The server upgrades its database tables by itself.

---

## Connect the app

On each device: **Settings → Sync → Connect to your server**. Enter the address (for example `https://taskwise.example.com` or `https://<your-app>.vercel.app`), your username and password, and a name for the device. The first device to connect becomes the **main device**, which can rename and remove the others. Tasks that are already on the device are uploaded and merged.

For the next devices you don't need the address or the password: on a connected one, choose **Settings → Sync → Devices → Add a device**, scan the code with the new device, and say yes on the first one.

## Invite people

Friends and family can have their own accounts on your server. Everyone's tasks are separate. In the app, as the person who set the server up:

1. Open **Settings → Sync → People** and choose **Invite someone**.
2. **Copy link**, and send it to that one person. It works once, within 7 days. They open it and choose a username and a password; [this page is for them](friends.md).

On the same page:
- **Password reset link**, for someone who forgot their password. Send it to them only: whoever opens it can choose the password.
- **Pause** stops an account without deleting anything.
- **Remove** signs the person out. Their tasks are deleted from the server 30 days later, and until then **Undo** brings the account back.

People need a Taskwise that knows invites: the web app, or the apps from 1.6.0 on. All accounts share your server's free plan ([what it allows](server-setup-vercel.md)), and you decide how many there can be with `MAX_ACCOUNTS`.

As the owner of the database you could read what's in it, so people who use your server have to trust you.

### Let people ask for an invite

The app's sign-in page has **Ask for an invite**: someone types your server's address, their name and their email address, and you get an email. To invite them, reply to it with an invite link. If you don't know them, do nothing.

It's off until you set it up. The server sends the emails with [Resend](https://resend.com), whose free plan is far more than this needs (100 emails a day when checked on 2026-12-26).

1. Make a free Resend account **with the email address that should get the requests**. Without a domain of your own, Resend delivers only to that address.
2. There, open **API Keys → Create API Key**, and choose **Sending access**. Copy the key: Resend shows it once.
3. Set these environment variables:

   | Name | What it is |
   |---|---|
   | `RESEND_API_KEY` | The key from step 2. Keep it secret. |
   | `INVITE_REQUESTS_TO` | The address from step 1. The app and the server never show it to anyone. |
   | `INVITE_REQUESTS_FROM` | Only if you added your own domain in Resend: the sender, for example `Taskwise <invites@example.com>`. |

   **On Vercel (A):** in the server project under **Settings → Environment Variables**, then redeploy. **With Docker or Node (B):** in the env file, then restart.
4. Try it: sign-in page → **Ask for an invite**, with any name and your own address. Look in the spam folder too.

The name and address go through Resend to your mailbox, and the server doesn't keep them. Nobody can flood you: it takes 3 requests an hour from one internet address and 20 a day in total.

## The web app

The Taskwise web app talks to your server from the browser. Nothing to set up: the server allows browser requests (CORS) by itself. A server older than 1.3.0 doesn't, so update it before connecting the web app:

- **On Vercel (A):** open your fork on GitHub and click **Sync fork → Update branch**. Vercel redeploys the server by itself; check `https://<your-app>.vercel.app/api/v1/health` after a minute.
- **With Docker or Node (B):** follow [Update the server](#update-the-server).

## Web reminders

The web app can show reminders as notifications (Web Push). This needs a server from 1.4.0 on and three more settings, called VAPID keys. Without them the server works as before and the web app says it isn't set up for reminders yet.

**Update the server first:**

- **On Vercel (A):** open your fork on GitHub and click **Sync fork → Update branch**. Vercel redeploys the server by itself.
- **With Docker or Node (B):** get the new code and rebuild the image (or the Node build), as in [Update the server](#update-the-server). The server adds its new tables by itself.

The phones and computers that plan the browser's reminders need Taskwise 1.4.0 or newer too.

1. Make the keys (once, on any computer with Node.js):

   ```bash
   npx web-push@4.0.0 generate-vapid-keys
   ```

2. Set these three environment variables:

   | Name | What it is |
   |---|---|
   | `VAPID_PUBLIC_KEY` | The public key from step 1. |
   | `VAPID_PRIVATE_KEY` | The private key from step 1. Keep it secret. |
   | `VAPID_SUBJECT` | `mailto:` followed by your email address, or your site's `https://` address. Push services use it to reach you if something is wrong. |

3. **On Vercel (A):** put them in the server project under **Settings → Environment Variables**, then redeploy. Reminders are queued with Vercel Queues (the `taskwise-push` topic), which needs no further setup.
   **With Docker or Node (B):** pass the same three variables (`--env-file` or `-e`). The server checks for due reminders every 30 seconds by itself; there is nothing else to run.

Keep the keys: if you change them, every browser's subscription stops working. A browser that had notifications on subscribes again with the new key by itself the next time the web app opens.

## Photos

Since 2.0.0 people can add a photo to a list item. The photos go to S3 storage (Cloudflare R2, or any S3 service), not to the database. Without it, everything else works and the apps don't offer photos. Update the server first (as above; it adds a small table by itself), then follow [photos.md](photos.md).

## Claude

Claude can read and change the tasks of people who connect it, if you turn that on. It's off until you set `MCP_PUBLIC_URL`. A local AI bot on your own computer can connect the same way. Setup, rollout and what it means for privacy: [claude-connector.md](claude-connector.md).

## If something goes wrong

- **`/api/v1/health` shows `"status":"error"`:** the server can't reach its database. Check `DATABASE_URL` (and `DATABASE_AUTH_TOKEN` for Turso). Docker: `docker logs taskwise`. Node: the terminal or `journalctl -u taskwise`. Vercel: the **Logs** tab.
- **The app says it can't connect:** open the address in a browser followed by `/api/v1/health`. If that works there but not in the app, check you typed `https://` and have no space or slash at the end.
- **"The account already exists":** setup works only once. Sign in instead.
- **Changing a secret:** change it in the env file (or in Vercel's settings) and restart the server (or redeploy).

The API itself is described in [sync-api.md](sync-api.md).
