# Google Tag Manager MCP Server (Self-Hosted)

A [Model Context Protocol](https://modelcontextprotocol.io/) server that gives Claude (and any MCP client) full access to the Google Tag Manager API. Run it locally -- your Google tokens never leave your machine.

Forked from [stape-io/google-tag-manager-mcp-server](https://github.com/stape-io/google-tag-manager-mcp-server) with local self-hosting support.

---

## What You Can Do

| Category | Operations |
|---|---|
| **Accounts** | List, get, update GTM accounts |
| **Containers** | Create, read, update, delete, combine, lookup by destination ID, get install snippet |
| **Workspaces** | Full CRUD, create versions, sync, quick preview, resolve conflicts |
| **Tags** | Create, read, update, delete, revert |
| **Triggers** | Create, read, update, delete, revert |
| **Variables** | Create, read, update, delete, revert |
| **Built-in Variables** | Enable, list, disable, revert |
| **Folders** | Organize tags/triggers into folders, move entities |
| **Templates** | Create and manage custom tag/trigger/variable templates |
| **Versions** | Get, publish, set latest, undelete container versions |
| **Environments** | Create preview/staging environments, reauthorize |
| **Destinations** | Link/unlink containers to GA4, Ads, etc. |
| **User Permissions** | Grant/revoke team access |
| **Server-Side GTM** | Clients, transformations, zones |
| **Google Tag (gtag)** | Configure GA4 tag settings |

20 tools, 100+ actions total.

---

## Prerequisites

- **Node.js 20+** (with npm)
- **Git**
- A **Google account** with access to Google Tag Manager
- An MCP client: **Claude Desktop**, **Claude Code**, or any MCP-compatible tool

---

## Quick Start

Clone the repo and run the install script:

```bash
git clone https://github.com/itayshmool/google-tag-manager-mcp-server.git
cd google-tag-manager-mcp-server
git checkout local-dev
./install.sh
```

The script handles everything: dependency installation, Google Cloud OAuth setup prompts, environment file creation, and verification.

If you prefer to set up manually, see [Manual Setup](#manual-setup) below.

---

## Manual Setup

### 1. Install dependencies

```bash
npm install
```

### 2. Set up Google Cloud OAuth

All steps happen in the [Google Cloud Console](https://console.cloud.google.com):

#### 2a. Create or select a project

Create a new project (e.g., "GTM MCP Local") or use an existing one.

#### 2b. Enable the Tag Manager API

Go to **APIs & Services > Library**, search for **Tag Manager API**, and click **Enable**.

#### 2c. Configure the OAuth consent screen

Go to **APIs & Services > OAuth consent screen**.

- User type: **Internal** (Google Workspace) or **External** (personal Gmail)
- App name: anything (e.g., "GTM MCP Local")
- Support/developer email: your email
- Add all Tag Manager scopes:
  ```
  https://www.googleapis.com/auth/tagmanager.manage.accounts
  https://www.googleapis.com/auth/tagmanager.edit.containers
  https://www.googleapis.com/auth/tagmanager.delete.containers
  https://www.googleapis.com/auth/tagmanager.edit.containerversions
  https://www.googleapis.com/auth/tagmanager.manage.users
  https://www.googleapis.com/auth/tagmanager.publish
  https://www.googleapis.com/auth/tagmanager.readonly
  ```
- If External: add yourself as a **test user**

#### 2d. Create OAuth credentials

Go to **APIs & Services > Credentials > Create Credentials > OAuth Client ID**.

- Application type: **Web application**
- Authorized redirect URI: `http://localhost:8788/callback`
- Copy the **Client ID** and **Client Secret**

### 3. Create the environment file

Create `.dev.vars` in the project root:

```
GOOGLE_CLIENT_ID=your-client-id.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=your-client-secret
COOKIE_ENCRYPTION_KEY=<run: openssl rand -hex 32>
WORKER_HOST=http://localhost:8788
```

Generate the cookie key:

```bash
openssl rand -hex 32
```

Optional -- restrict OAuth to a Google Workspace domain:

```
HOSTED_DOMAIN=yourdomain.com
```

### 4. Start the server

```bash
npm run dev
```

Verify:

```bash
curl http://localhost:8788/
```

### 5. Connect your MCP client

#### Claude Desktop

Edit `~/Library/Application Support/Claude/claude_desktop_config.json` (macOS) or `%APPDATA%\Claude\claude_desktop_config.json` (Windows):

```json
{
  "mcpServers": {
    "google-tag-manager": {
      "url": "http://localhost:8788/mcp"
    }
  }
}
```

Restart Claude Desktop.

#### Claude Code

Add to `~/.claude/settings.json`:

```json
{
  "mcpServers": {
    "google-tag-manager": {
      "url": "http://localhost:8788/mcp"
    }
  }
}
```

Or use a session hook to auto-start the server (see `start-mcp.sh`).

### 6. Authenticate

The first time you use a GTM tool, the MCP client opens your browser for Google OAuth. Sign in, grant Tag Manager access, and you're connected. Tokens persist until you restart `wrangler dev`.

---

## Project Structure

```
.
├── src/
│   ├── index.ts                 # MCP server entry point
│   ├── tools/                   # 20 MCP tool implementations
│   │   ├── tagActions.ts
│   │   ├── triggerActions.ts
│   │   ├── variableActions.ts
│   │   ├── containerActions.ts
│   │   ├── workspaceActions.ts
│   │   └── ...
│   ├── schemas/                 # Zod validation schemas
│   ├── utils/                   # Auth, API handler, helpers
│   ├── constants/               # Tool metadata
│   └── models/                  # TypeScript types
├── config/                      # Local OAuth keys (gitignored)
├── .dev.vars                    # Environment variables (gitignored)
├── wrangler.jsonc               # Cloudflare Workers config
├── start-mcp.sh                 # Background server launcher
├── install.sh                   # Automated setup script
├── SELF-HOST-GUIDE.md           # Detailed self-hosting walkthrough
└── package.json
```

---

## Scripts

| Command | Description |
|---|---|
| `npm run dev` | Start local dev server on port 8788 |
| `npm run build` | Compile TypeScript to `dist/` |
| `npm run lint` | Run ESLint |
| `npm run lint:fix` | Auto-fix lint issues |
| `./start-mcp.sh` | Start server in background (for hooks/automation) |
| `./install.sh` | Full interactive setup |

---

## Troubleshooting

### redirect_uri_mismatch

The redirect URI in Google Cloud Console must be exactly `http://localhost:8788/callback`. Check for trailing slashes or https vs http.

### Access blocked: app request is invalid

Your OAuth consent screen isn't configured, or you haven't added yourself as a test user (required for External apps in Testing mode).

### Token expired after restart

`wrangler dev` stores state in memory. Restarting clears tokens and you'll need to re-authenticate. This is expected.

### Port 8788 in use

Change the port in `wrangler.jsonc` under `"dev": { "port": XXXX }` and update:
- `WORKER_HOST` in `.dev.vars`
- Redirect URI in Google Cloud Console
- MCP client config URL

### MCP server name too long

Some clients (e.g., Cursor AI) have a 60-character limit for server name + tool name. Keep the server name short (e.g., `gtm`).

### Clearing MCP auth cache

```bash
rm -rf ~/.mcp-auth
```

Then restart your MCP client.

---

## Security

- Runs entirely on localhost -- nothing exposed to the internet
- Tokens never leave your machine
- OAuth credentials stored in `.dev.vars` and `config/` (both gitignored)
- No data is sent to stape.io or any third party
- No GTM data is modified unless you explicitly request it
- Fingerprint-based concurrency control prevents accidental overwrites

---

## License

Apache-2.0. See [LICENSE](LICENSE).

Original project by [stape-io](https://github.com/stape-io/google-tag-manager-mcp-server).
