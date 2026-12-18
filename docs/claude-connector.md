# The Claude connector

With the connector, Claude can look at your Taskwise tasks and, if you allow it, change them: "what's due this week?", "add the dentist on Tuesday at 3 with a reminder an hour before", "move everything overdue to tomorrow". It's part of the sync server, and it's off until the person who runs the server [turns it on](#turn-it-on-for-the-person-who-runs-the-server).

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

To change that choice later, disconnect and connect again.

**If Claude says it can't register with the server:** in the connector's advanced settings, enter `taskwise-claude` as the OAuth client ID and leave the secret empty.

## What Claude can do

| | |
|---|---|
| See | Open, done and skipped tasks with their notes, dates, repeats, subtasks, categories, tags and reminders (for a reminder at a place: that there is one, not where) |
| Change | Add and edit tasks, subtasks, tags, time reminders and repeats; complete, skip and reopen; delete and restore; add categories |
| Not reach | Lists, Semesters, photos, places, your devices, your settings and other people's accounts |

Good to know:

- **Deleted tasks** can be brought back for 90 days: ask Claude to restore the task.
- **Reminders ring from your devices**, not from the server. A reminder Claude adds works once Taskwise on a device has synced. One that is due in a few minutes can be late or missed, above all on an iPhone.
- **"Today"** is in the time zone of the device you used last.
- Claude makes at most 300 calls in 10 minutes per account.

## Privacy

- What Claude reads (titles, notes, dates, categories, tags) is sent to Anthropic, which runs Claude. Without a connection, nothing is.
- **An [encrypted](encryption.md) account can't be connected.** The server can't read its tasks, so Claude can't either. Never give Claude your encryption key or recovery code.
- Text inside a task can come from someone else, such as a copied message, and could try to tell Claude what to do. Look at what Claude asks to change before you allow it, or connect it as **Read only**.

## Disconnect Claude

Open `https://tasks.example.com/oauth/disconnect` and sign in. This ends every connection between Claude and your account at once; your tasks and devices stay as they are. Changing your Taskwise password does the same.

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

### If something goes wrong

- **Claude can't connect:** `curl -i -X POST https://tasks.example.com/mcp` must answer `401` with a `WWW-Authenticate` header. A `404` means the connector is off (check `MCP_PUBLIC_URL`). A redirect means the address isn't public.
- **"Claude is not open to this account yet":** the account isn't in `MCP_ACCOUNTS`.
- **Claude asks to sign in again:** the password changed, the account was removed, the connection was ended on the disconnect page, or it wasn't used for 90 days. A paused account's connection works again once the account does.

### Try it on your own computer

```bash
cd server && npm ci
DATABASE_URL=file:/tmp/taskwise-test.db SETUP_SECRET=local-test MCP_PUBLIC_URL=http://localhost:8787 npm run dev
```

Create an account ([self-hosting.md](self-hosting.md#4-create-your-account)), then connect Claude Code to `http://localhost:8787/mcp`. claude.ai can't reach your computer.

How it's built: [architecture.md](architecture.md#claude-connector-m24).
