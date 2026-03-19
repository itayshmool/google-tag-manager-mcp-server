#!/bin/bash
# Start GTM MCP server (wrangler dev) in the background if not already running.
# Usage: source this script or run it before starting Claude Code.

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PORT=8788

# Check if already running
if curl -s -o /dev/null "http://localhost:$PORT/" 2>/dev/null; then
  echo "GTM MCP server already running on port $PORT"
  exit 0
fi

cd "$PROJECT_DIR"
npx wrangler dev --port "$PORT" > /tmp/gtm-mcp-server.log 2>&1 &
echo $! > /tmp/gtm-mcp-server.pid

# Wait for ready
for i in $(seq 1 30); do
  if curl -s -o /dev/null "http://localhost:$PORT/" 2>/dev/null; then
    echo "GTM MCP server started on port $PORT (PID: $(cat /tmp/gtm-mcp-server.pid))"
    exit 0
  fi
  sleep 0.5
done

echo "Failed to start. Check /tmp/gtm-mcp-server.log" >&2
exit 1
