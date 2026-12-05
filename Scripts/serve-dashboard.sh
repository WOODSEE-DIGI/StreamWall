#!/bin/zsh
# Run the dashboard standalone in Chrome on the BenQ240 portrait display.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DASHBOARD="$ROOT/Resources/Dashboard"
PORT="${STREAMWALL_PORT:-8765}"

if [[ ! -f "$DASHBOARD/index.html" ]]; then
  echo "Dashboard not found at $DASHBOARD" >&2
  exit 1
fi

echo "StreamWall dashboard: http://127.0.0.1:$PORT"
echo "Press Ctrl+C to stop the server."

open -a "Google Chrome" "http://127.0.0.1:$PORT/index.html"

cd "$DASHBOARD"
exec python3 -m http.server "$PORT" --bind 127.0.0.1
