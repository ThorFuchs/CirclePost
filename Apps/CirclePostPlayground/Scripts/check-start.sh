#!/usr/bin/env bash
# Starts the app and waits for its local server: Scripts/check-start.sh APP
# The server starts with the window, so this covers both. Quits the app again.
set -euo pipefail
program="$(cd "$1" && pwd)/Contents/MacOS/CirclePostPlayground"
sw_vers
uname -m
open -n "$1"
pid=""
trap '[ -z "$pid" ] || kill "$pid"' EXIT
for _ in $(seq 60); do
  sleep 1
  pid="$(pgrep -f "$program" | head -1 || true)"
  if [ -n "$pid" ] && lsof -nP -a -p "$pid" -iTCP@127.0.0.1 -sTCP:LISTEN; then
    echo "The app runs and its server listens."
    exit 0
  fi
done
echo "No server after a minute." >&2
ls -t ~/Library/Logs/DiagnosticReports/CirclePostPlayground* 2>/dev/null | head -1 | xargs -I{} head -c 4000 {} >&2
exit 1
