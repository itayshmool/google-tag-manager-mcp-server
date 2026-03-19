#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# Google Tag Manager MCP Server -- Interactive Installer
#
# Handles: dependency install, Google OAuth config, .dev.vars creation,
#          server verification, and MCP client config guidance.
# ─────────────────────────────────────────────────────────────────────────────

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PORT=8788
DEV_VARS="$PROJECT_DIR/.dev.vars"

# ─── Helpers ──────────────────────────────────────────────────────────────────

info()    { echo -e "${CYAN}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[OK]${NC}   $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $*"; }
error()   { echo -e "${RED}[ERR]${NC}  $*"; }

check_command() {
  if ! command -v "$1" &>/dev/null; then
    error "$1 is required but not installed."
    echo "  Install it and re-run this script."
    exit 1
  fi
}

prompt_value() {
  local var_name="$1" prompt_text="$2" default="${3:-}"
  local value
  if [[ -n "$default" ]]; then
    read -rp "$(echo -e "${BOLD}$prompt_text${NC} [$default]: ")" value
    value="${value:-$default}"
  else
    while [[ -z "${value:-}" ]]; do
      read -rp "$(echo -e "${BOLD}$prompt_text${NC}: ")" value
      if [[ -z "$value" ]]; then
        warn "This field is required."
      fi
    done
  fi
  eval "$var_name='$value'"
}

# ─── Banner ───────────────────────────────────────────────────────────────────

echo ""
echo -e "${BOLD}================================================${NC}"
echo -e "${BOLD}  Google Tag Manager MCP Server -- Setup${NC}"
echo -e "${BOLD}================================================${NC}"
echo ""

# ─── Step 1: Check prerequisites ─────────────────────────────────────────────

echo -e "${BOLD}Step 1/6: Checking prerequisites${NC}"
echo "────────────────────────────────"

check_command node
check_command npm
check_command curl
check_command openssl

NODE_VERSION=$(node -v | sed 's/v//' | cut -d. -f1)
if (( NODE_VERSION < 20 )); then
  error "Node.js 20+ required. Found: $(node -v)"
  exit 1
fi
success "Node.js $(node -v)"
success "npm $(npm -v)"
echo ""

# ─── Step 2: Install dependencies ────────────────────────────────────────────

echo -e "${BOLD}Step 2/6: Installing dependencies${NC}"
echo "─────────────────────────────────"

cd "$PROJECT_DIR"

if [[ -d node_modules ]] && [[ -f node_modules/.package-lock.json ]]; then
  info "node_modules exists. Running npm install to sync..."
fi

npm install
success "Dependencies installed"
echo ""

# ─── Step 3: Google Cloud OAuth setup ────────────────────────────────────────

echo -e "${BOLD}Step 3/6: Google Cloud OAuth configuration${NC}"
echo "────────────────────────────────────────────"

if [[ -f "$DEV_VARS" ]]; then
  warn ".dev.vars already exists."
  read -rp "$(echo -e "  Overwrite? (y/N): ")" overwrite
  if [[ "$overwrite" != "y" && "$overwrite" != "Y" ]]; then
    info "Keeping existing .dev.vars"
    SKIP_OAUTH=true
  fi
fi

if [[ "${SKIP_OAUTH:-}" != "true" ]]; then
  echo ""
  echo "You need OAuth credentials from Google Cloud Console."
  echo "If you haven't set these up yet, follow these steps:"
  echo ""
  echo "  1. Go to https://console.cloud.google.com"
  echo "  2. Create or select a project"
  echo "  3. Enable the Tag Manager API:"
  echo "     APIs & Services > Library > search 'Tag Manager API' > Enable"
  echo "  4. Configure OAuth consent screen:"
  echo "     APIs & Services > OAuth consent screen"
  echo "     - User type: Internal (Workspace) or External (personal Gmail)"
  echo "     - Add all tagmanager.* scopes"
  echo "     - If External: add yourself as a test user"
  echo "  5. Create OAuth credentials:"
  echo "     APIs & Services > Credentials > Create > OAuth Client ID"
  echo "     - Type: Web application"
  echo "     - Redirect URI: http://localhost:${PORT}/callback"
  echo "     - Copy the Client ID and Client Secret"
  echo ""

  read -rp "$(echo -e "${BOLD}Press Enter when you have your Client ID and Secret ready...${NC}")" _

  echo ""
  prompt_value GOOGLE_CLIENT_ID "Google OAuth Client ID"
  prompt_value GOOGLE_CLIENT_SECRET "Google OAuth Client Secret"

  info "Generating cookie encryption key..."
  COOKIE_KEY=$(openssl rand -hex 32)
  success "Cookie key generated"

  prompt_value WORKER_HOST "Worker host URL" "http://localhost:${PORT}"

  echo ""
  read -rp "$(echo -e "${BOLD}Restrict to a Google Workspace domain? (leave blank to skip):${NC} ")" HOSTED_DOMAIN

  # Write .dev.vars
  cat > "$DEV_VARS" <<VARS
GOOGLE_CLIENT_ID=${GOOGLE_CLIENT_ID}
GOOGLE_CLIENT_SECRET=${GOOGLE_CLIENT_SECRET}
COOKIE_ENCRYPTION_KEY=${COOKIE_KEY}
WORKER_HOST=${WORKER_HOST}
VARS

  if [[ -n "$HOSTED_DOMAIN" ]]; then
    echo "HOSTED_DOMAIN=${HOSTED_DOMAIN}" >> "$DEV_VARS"
  fi

  success ".dev.vars created"
fi
echo ""

# ─── Step 4: Verify .gitignore ───────────────────────────────────────────────

echo -e "${BOLD}Step 4/6: Verifying .gitignore${NC}"
echo "───────────────────────────────"

GITIGNORE="$PROJECT_DIR/.gitignore"

for pattern in ".dev.vars" "config/"; do
  if grep -qF "$pattern" "$GITIGNORE" 2>/dev/null; then
    success "$pattern is gitignored"
  else
    echo "$pattern" >> "$GITIGNORE"
    success "Added $pattern to .gitignore"
  fi
done
echo ""

# ─── Step 5: Start server and verify ─────────────────────────────────────────

echo -e "${BOLD}Step 5/6: Starting server for verification${NC}"
echo "─────────────────────────────────────────────"

# Kill any existing instance on the port
if curl -s -o /dev/null "http://localhost:$PORT/" 2>/dev/null; then
  info "Server already running on port $PORT"
  SERVER_RUNNING=true
else
  info "Starting wrangler dev on port $PORT..."
  npx wrangler dev --port "$PORT" > /tmp/gtm-mcp-install.log 2>&1 &
  SERVER_PID=$!
  echo "$SERVER_PID" > /tmp/gtm-mcp-server.pid

  SERVER_RUNNING=false
  for i in $(seq 1 30); do
    if curl -s -o /dev/null "http://localhost:$PORT/" 2>/dev/null; then
      SERVER_RUNNING=true
      break
    fi
    sleep 0.5
  done

  if [[ "$SERVER_RUNNING" == "true" ]]; then
    success "Server started (PID: $SERVER_PID)"
  else
    error "Server failed to start. Check /tmp/gtm-mcp-install.log"
    echo ""
    echo "Last 20 lines of log:"
    tail -20 /tmp/gtm-mcp-install.log 2>/dev/null || true
    echo ""
    warn "You can try starting manually: npm run dev"
  fi
fi

if [[ "$SERVER_RUNNING" == "true" ]]; then
  # Verify endpoints
  if curl -s -o /dev/null -w "%{http_code}" "http://localhost:$PORT/" | grep -q "200"; then
    success "Landing page responds (HTTP 200)"
  else
    warn "Landing page returned non-200 status"
  fi
fi

echo ""

# Stop the test server
if [[ -n "${SERVER_PID:-}" ]]; then
  kill "$SERVER_PID" 2>/dev/null || true
  wait "$SERVER_PID" 2>/dev/null || true
  info "Test server stopped"
fi
echo ""

# ─── Step 6: MCP client configuration ────────────────────────────────────────

echo -e "${BOLD}Step 6/6: MCP client configuration${NC}"
echo "─────────────────────────────────────"

echo ""
echo "Add this to your MCP client config:"
echo ""
echo -e "${CYAN}Claude Desktop${NC} (~/.config/Claude/claude_desktop_config.json on Linux,"
echo "  ~/Library/Application Support/Claude/claude_desktop_config.json on macOS):"
echo ""
echo '  {'
echo '    "mcpServers": {'
echo '      "google-tag-manager": {'
echo "        \"url\": \"http://localhost:${PORT}/mcp\""
echo '      }'
echo '    }'
echo '  }'
echo ""
echo -e "${CYAN}Claude Code${NC} (~/.claude/settings.json):"
echo ""
echo '  {'
echo '    "mcpServers": {'
echo '      "google-tag-manager": {'
echo "        \"url\": \"http://localhost:${PORT}/mcp\""
echo '      }'
echo '    }'
echo '  }'
echo ""

# ─── Summary ──────────────────────────────────────────────────────────────────

echo -e "${BOLD}================================================${NC}"
echo -e "${GREEN}${BOLD}  Setup complete${NC}"
echo -e "${BOLD}================================================${NC}"
echo ""
echo "  Start the server:   npm run dev"
echo "  Background start:   ./start-mcp.sh"
echo "  Server URL:         http://localhost:${PORT}"
echo "  MCP endpoint:       http://localhost:${PORT}/mcp"
echo ""
echo "  On first use, your browser will open for Google OAuth."
echo "  Sign in and grant Tag Manager access to complete setup."
echo ""
