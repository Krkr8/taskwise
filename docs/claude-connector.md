# The Claude connector

With the connector, Claude can look at your Taskwise tasks and, if you allow it, change them: "what's due this week?", "add the dentist on Tuesday at 3 with a reminder an hour before", "move everything overdue to tomorrow". If you tick a box for it, your lists and semesters too: "I watched Dark up to season 2, episode 5", "what do I need in the maths final to pass?". It's part of the sync server, and it's off until the person who runs the server [turns it on](#turn-it-on-for-the-person-who-runs-the-server).

Besides Claude, a [local AI bot](#connect-a-local-ai-bot) on your own computer can connect.

In the examples, `https://tasks.example.com` stands for your server's address.

## Connect Claude

**claude.ai (web, desktop and phone apps):** on the web, open **Settings → Connectors → Add custom connector**, enter `https://tasks.example.com/mcp`, and choose **Connect**.

**Claude Code:**

```bash
claude mcp add --transport http taskwise https://tasks.example.com/mcp
claude mcp login taskwise
```

A Taskwise page opens. Check that it's your server's address, choose what Claude may do, and sign in with your Taskwise username and password. Claude never sees the password.

- **Read only:** Claude sees your tasks and can change nothing.
- **Read and change:** Claude can also add, edit, complete, delete and restore tasks.
- **Lists and semesters too:** tick this if Claude may also use your series, anime, films and Watch later lists, and your semesters with classes, attendance and grades. It reads them, and changes them if you chose *Read and change*.

To change your choice later, disconnect and connect again. **A connection from before this box only has your tasks,** until you do that.

**If Claude says it can't register with the server:** in the connector's advanced settings, enter `taskwise-claude` as the OAuth client ID and leave the secret empty.

## What Claude can do

| | |
|---|---|
| See | Open, done and skipped tasks with their notes, dates, repeats, subtasks, categories, tags and reminders (for a reminder at a place: that there is one, not where) |
| See, with *Lists and semesters too* | Series, anime and films with their status, progress, seasons, episode ratings, notes and when new episodes come; Watch later lists; semesters with subjects, class times, attendance, exams, grades, averages and what is still needed |
| Change | Add and edit tasks, subtasks, tags, time reminders and repeats; complete, skip and reopen; delete and restore; add categories |
| Change, with *Lists and semesters too* | Add, edit, delete and restore semesters, subjects, exams and grades; mark classes as attended, absent or cancelled; set class and exam reminders. Add, edit, delete and restore series, anime, films and Watch later entries and lists; mark episodes as watched; rate seasons and episodes; set a schedule for new episodes with a reminder; start something from Watch later |
| Not reach | Photos, lectures from before 2.0, colours, the lesson defaults, places, your devices, your settings and other people's accounts |

Good to know:

- **Deleted tasks** can be brought back for 90 days: ask Claude to restore the task. The same goes for what it deletes from your lists and semesters, except for a season it takes off a series.
- **Reminders:** a browser (also the iPhone's Home Screen app) with [notifications on](web-app.md#reminders-in-the-browser) rings for the tasks Claude adds or changes by itself, and for new episodes, classes and exams. The Windows, Linux and Android apps ring once Taskwise on them has synced, so there a reminder that is due in a few minutes can be late or missed.
- **"Today"** is in the time zone of the device you used last.
- At most 300 calls in 10 minutes per account. Claude and the local AI share them.

## Connect a local AI bot

This is for a bot that runs on your own computer, with its AI model there too. Start the sign-in **in the bot**. A Taskwise page opens in your browser: check that it's your server's address and that it says **Local AI**, choose **Read only** or **Read and change**, and sign in. Everything under [What Claude can do](#what-claude-can-do) holds for the bot too.

**Nothing can prove that the program asking is really your bot:** a program on your computer can't keep a secret. Sign in only if you just started it yourself.

### For whoever writes the program

| | |
|---|---|
| Sign-in | OAuth authorization code with PKCE (S256), public client, no secret, in the normal browser |
| `client_id` | `taskwise-local-ai` |
| `redirect_uri` | `http://127.0.0.1:<port>/callback`, any port, but not `localhost`. The same one, port included, for the code exchange. |
| `scope` | `tasks:read tasks:write`, or only `tasks:read`. For the lists add `lists:read lists:write`, and for the semesters `semesters:read semesters:write`: the page then offers a box for what you ask for. |
| `resource` | `https://tasks.example.com/mcp`, to `/oauth/authorize` and to `/oauth/token` |
| Addresses | `/oauth/authorize` and `/oauth/token` (form-encoded), as listed in `/.well-known/oauth-authorization-server` |

Every request to `/mcp` is one JSON-RPC message. There are no sessions, so `initialize` isn't needed:

```http
POST /mcp HTTP/1.1
Host: tasks.example.com
Authorization: Bearer twa_…
Content-Type: application/json
Accept: application/json, text/event-stream
MCP-Protocol-Version: 2025-11-25

{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_tasks","arguments":{"due":"today","limit":20}}}
```

```http
HTTP/1.1 200 OK
Content-Type: application/json
Cache-Control: no-store

{"result":{"content":[{"type":"text","text":"{\"today\":\"2026-10-31\",\"time_zone\":\"Asia/Baghdad\",\"total\":1,\"tasks\":[{\"id\":\"3f0c8a52-6d1e-4b7a-9c55-0a1b2c3d4e5f\",\"title\":\"Call the dentist\",\"status\":\"open\",\"due_date\":\"2026-10-31\",\"due_time\":\"09:30\",\"priority\":\"high\",\"category\":{\"id\":\"home\",\"name\":\"Home\"}}]}"}]},"jsonrpc":"2.0","id":1}
```

- **`Accept` must name both types**, or the answer is 406. Answers are always plain JSON all the same. The tool's own answer is JSON inside `text`, and fields without a value are left out.
- **Check `state` and `iss`** when the browser comes back; `iss` is exactly the server's address. Cancel comes back as `error=access_denied`. An account that may not connect gets a message page and nothing comes back, so stop waiting after a while.
- **Read `scope` in the token answer:** the person may have chosen Read only. `tools/list` then has 4 tools instead of 14. The scopes for lists and semesters are in it only if they ticked the box; the lists add 3 tools that read and 6 that change, the semesters 3 and 9.
- **Listen on `127.0.0.1` only, and only while signing in**, with the port for yourself alone (on Windows `SO_EXCLUSIVEADDRUSE`).
- **Refresh one at a time, and save the new refresh token before using the new access token.** Access tokens last 1 hour, refresh tokens 90 days. A replaced refresh token works for 60 more seconds; using it later ends the connection.
- **Keep tokens in the system's secret store** (on Windows Credential Manager or DPAPI), never in a plain file or a log.
- **Errors:** 401: refresh once, then sign in again. 429: wait for `Retry-After`. A failed tool call is a JSON-RPC `error`, or a `result` with `isError: true`.
- **Don't repeat a change by yourself after a timeout:** it may have been saved, and `create_task` would add the task twice.
- **Ask the person before every tool without `readOnlyHint: true`**, in code and not in the prompt. A task's text can come from someone else.

## Privacy

- What Claude reads (titles, notes, dates, categories, tags; with *Lists and semesters too* also the titles, progress, ratings and notes in your lists, and your subjects, class times, attendance and grades) is sent to Anthropic, which runs Claude. Without a connection, nothing is.
- What a local AI bot reads goes to the program on your computer, where its AI model runs. Taskwise can't check what the program does with it.
- **An [encrypted](encryption.md) account can't be connected.** The server can't read its tasks, so no assistant can either. Never give Claude or a bot your encryption key or recovery code.
- Text inside a task can come from someone else, such as a copied message, and could try to tell Claude or the bot what to do. Look at what they ask to change before you allow it, or connect them as **Read only**.

## Disconnect Claude or the local AI

**In the app:** **Settings → Sync → Connected assistants** shows every connection, what it may do and when it was last used. **Disconnect** ends that one.

**Without the app:** open `https://tasks.example.com/oauth/disconnect`, choose **Claude**, **Local AI** or **Both**, and sign in. This ends every connection of that assistant with your account.

Both work at once, and your tasks and devices stay as they are. Changing your Taskwise password ends them all.

---

## Turn it on (for the person who runs the server)

Two environment variables ([`.env.example`](../server/.env.example)):

| Name | What it is |
|---|---|
| `MCP_PUBLIC_URL` | The server's own address: `https://`, no path, for example `https://tasks.example.com`. Unset (or not usable), the connector is off and its addresses don't exist. It must be exactly the address people type into Claude, without `/mcp`. |
| `MCP_ACCOUNTS` | The account ids that may connect, separated by commas. `1` is the owner. **Unset means everyone.** |

No new secret is needed. Set them, then redeploy (or restart) the server. To turn it off, remove `MCP_PUBLIC_URL` and redeploy: syncing isn't touched.

If the server's address changes, change `MCP_PUBLIC_URL` too. Everyone then has to connect again.

### On Vercel

- Claude reaches only a **public** address. The project's production domain is public. Branch and per-deployment addresses ask for a Vercel login, so Claude can't connect to them.
- **Don't set Deployment Protection to "All Deployments".** That also locks out the apps.

### Rolling out an update that changes the database

The server upgrades its tables on the first request, and **a preview deployment uses the production database** unless it has its own. The version with the connector adds three tables (migration 12) and changes none of the old ones. Still, do these in order:

1. **Back up**, and note the row counts it prints. `~/taskwise-server.env` holds `DATABASE_URL` and `DATABASE_AUTH_TOKEN`:
   ```bash
   cd server && npm ci
   (set -a; . ~/taskwise-server.env; set +a; npm run backup)
   ```
2. **Try the upgrade on the copy.** Put the path that step 1 printed into `backup`:
   ```bash
   backup=~/.local/share/taskwise-backups/taskwise-….db
   try=$(mktemp -d) && cp "$backup" "$try/copy.db"
   npm run build
   DATABASE_URL="file:$try/copy.db" PORT=8799 node dist/node.js &
   sleep 3; curl -s http://localhost:8799/api/v1/health; kill %1
   DATABASE_URL="file:$try/copy.db" BACKUP_DIR="$try" npm run backup
   ```
   The counts must be those of step 1, with two differences: `schema_migrations` goes from 11 to 12, and `oauth_grants`, `oauth_codes` and `oauth_tokens` are new, with 0. Then delete the folder (`rm -r "$try"`); it holds everyone's tasks.
3. **Optional: test a preview first.** Before pushing the branch, give it its own database: a second Turso database, and `DATABASE_URL`, `DATABASE_AUTH_TOKEN`, `SETUP_SECRET` and `MCP_PUBLIC_URL` (the branch's address) as Preview variables **for that branch only**. For Claude to reach it, add a Deployment Protection Exception for the branch's domain, and remove it afterwards.
4. **Deploy to production without `MCP_PUBLIC_URL`.** Check `/api/v1/health`, sync two devices, and compare the counts again. The connector is still off.
5. **Turn it on for yourself:** set `MCP_PUBLIC_URL` and `MCP_ACCOUNTS=1`, redeploy, and connect Claude, first as **Read only**, then with changes.
6. **Open it to others** after some days: add their account ids, or remove `MCP_ACCOUNTS`.

**Going back:** removing `MCP_PUBLIC_URL` is enough. An older version of the server also runs on the upgraded database, so the deployment can be rolled back without undoing the migration.

**Taking the local AI out again:** disconnect it on the disconnect page **first**, then go back to a server without it. The list of programs is checked when signing in and refreshing, not on every call, so an access token would otherwise work for up to an hour more.

### If something goes wrong

- **Claude can't connect:** `curl -i -X POST https://tasks.example.com/mcp` must answer `401` with a `WWW-Authenticate` header. A `404` means the connector is off (check `MCP_PUBLIC_URL`). A redirect means the address isn't public.
- **"Claude (or the local AI) is not open to this account yet":** the account isn't in `MCP_ACCOUNTS`.
- **Claude or the local AI asks to sign in again:** the password changed, the account was removed, the connection was ended on the disconnect page, or it wasn't used for 90 days. A paused account's connection works again once the account does.

### Try it on your own computer

```bash
cd server && npm ci
DATABASE_URL=file:/tmp/taskwise-test.db SETUP_SECRET=local-test MCP_PUBLIC_URL=http://localhost:8787 npm run dev
```

Create an account ([self-hosting.md](self-hosting.md#4-create-your-account)), then connect Claude Code to `http://localhost:8787/mcp`. claude.ai can't reach your computer.

How it's built: [architecture.md](architecture.md#claude-connector-m24).
