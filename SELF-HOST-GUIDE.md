# Self-Hosting GTM MCP Server Locally

Run the stape.io Google Tag Manager MCP server on your own machine. No cloud infrastructure needed — your Google tokens never leave localhost.

---

## Prerequisites

- Node.js 20+
- A Google account with access to Google Tag Manager
- Claude Desktop (or any MCP client)

---

## Phase 1: Branch Setup

Work in the existing clone. Create a branch to isolate your local config from upstream.

```bash
cd google-tag-manager-mcp-server
git checkout -b local-dev
```

---

## Phase 2: Configure Wrangler for Local Dev

Edit `wrangler.jsonc` — remove the stape.io custom domain route:

**Delete this block:**
```jsonc
"routes": [
  {
    "pattern": "gtm-mcp.stape.ai",
    "custom_domain": true
  }
],
```

Everything else stays as-is. Wrangler simulates KV and Durable Objects locally in-memory.

---

## Phase 3: Google Cloud OAuth Setup

This is the longest phase. All steps are in the Google Cloud Console.

### 3.1 Create or Select a Project

1. Go to https://console.cloud.google.com
2. Create a new project (e.g., "GTM MCP Local") or select an existing one

### 3.2 Enable the Tag Manager API

1. Go to **APIs & Services > Library**
2. Search for **"Tag Manager API"**
3. Click **Enable**

### 3.3 Configure OAuth Consent Screen

1. Go to **APIs & Services > OAuth consent screen**
2. Select user type:
   - **Internal** if you have Google Workspace (simpler, no review needed)
   - **External** if using a personal Gmail account
3. Fill in required fields:
   - App name: anything (e.g., "GTM MCP Local")
   - User support email: your email
   - Developer contact email: your email
4. Add scopes — click **Add or Remove Scopes** and add:
   ```
   https://www.googleapis.com/auth/tagmanager.manage.accounts
   https://www.googleapis.com/auth/tagmanager.edit.containers
   https://www.googleapis.com/auth/tagmanager.delete.containers
   https://www.googleapis.com/auth/tagmanager.edit.containerversions
   https://www.googleapis.com/auth/tagmanager.manage.users
   https://www.googleapis.com/auth/tagmanager.publish
   https://www.googleapis.com/auth/tagmanager.readonly
   ```
5. If External: add yourself as a **test user** (required while app status is "Testing")
6. Save

### 3.4 Create OAuth Credentials

1. Go to **APIs & Services > Credentials**
2. Click **Create Credentials > OAuth Client ID**
3. Application type: **Web application**
4. Name: anything (e.g., "GTM MCP Local")
5. Authorized redirect URIs — add exactly:
   ```
   http://localhost:8788/callback
   ```
6. Click **Create**
7. Copy the **Client ID** and **Client Secret** — you'll need them next

---

## Phase 4: Create Local Environment File

Create `.dev.vars` in the project root (this file is already in `.gitignore`):

```
GOOGLE_CLIENT_ID=your-client-id-here.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=your-client-secret-here
COOKIE_ENCRYPTION_KEY=generate-a-random-string-see-below
WORKER_HOST=http://localhost:8788
```

Generate the cookie encryption key:

```bash
openssl rand -hex 32
```

Paste the output as the `COOKIE_ENCRYPTION_KEY` value.

### Optional

```
HOSTED_DOMAIN=yourdomain.com
```

Only set this if you want to restrict OAuth to a specific Google Workspace domain.

---

## Phase 5: Install and Run

```bash
npm install
npm run dev
```

The server starts on `http://localhost:8788`. You should see:

```
⎔ Starting local server...
[wrangler:inf] Ready on http://localhost:8788
```

### Verify it's running

```bash
curl http://localhost:8788/
```

Should return HTML for the landing page.

---

## Phase 6: Connect Claude Desktop

Edit the Claude Desktop config file:

```bash
# macOS
open ~/Library/Application\ Support/Claude/claude_desktop_config.json
```

Add the MCP server:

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

---

## Phase 7: First-Run OAuth Flow

The first time Claude uses a GTM tool:

1. Claude Desktop opens your browser to `localhost:8788/authorize`
2. You see an approval dialog — click **Approve**
3. Browser redirects to Google's OAuth consent screen
4. Sign in and grant access to Tag Manager
5. Google redirects back to `localhost:8788/callback`
6. Token exchange completes automatically
7. Claude now has access to your GTM account

Tokens are stored locally in wrangler's in-memory/local storage. They persist across requests but reset when you restart `wrangler dev`.

---

## Verification Checklist

- [ ] `curl http://localhost:8788/` returns HTML
- [ ] Browser at `http://localhost:8788/` shows the GTM MCP landing page
- [ ] Claude Desktop shows `google-tag-manager` in the MCP server list (hammer icon)
- [ ] Asking Claude "list my GTM accounts" triggers OAuth and returns results

---

## Troubleshooting

### "redirect_uri_mismatch" from Google

The redirect URI in Google Cloud Console must be exactly `http://localhost:8788/callback`. Check for trailing slashes or `https` vs `http`.

### "Access blocked: This app's request is invalid"

Your OAuth consent screen may not be configured, or you haven't added yourself as a test user (required for External apps in Testing mode).

### Token expired after restart

`wrangler dev` stores state in memory by default. Restarting the server clears tokens. You'll need to re-authenticate. This is expected for local dev.

### Port 8788 already in use

Change the port in `wrangler.jsonc` under `"dev": { "port": XXXX }` and update:
- `WORKER_HOST` in `.dev.vars`
- Redirect URI in Google Cloud Console
- Claude Desktop config URL

---

## What This Does NOT Do

- Does not expose anything to the internet — everything runs on localhost
- Does not send tokens to stape.io or any third party
- Does not require a Cloudflare account or paid plan
- Does not modify any GTM data unless you explicitly ask Claude to

---

## Files Changed (from upstream)

| File | Change |
|------|--------|
| `wrangler.jsonc` | Removed `routes` block (stape.io custom domain) |
| `.dev.vars` | Created (gitignored) — contains your OAuth credentials |
