#!/usr/bin/env bash
# Starts the app and waits for its local server: Scripts/check-start.sh APP
# The server starts with the window, so this covers both. Quits the app again.
set -euo pipefail
# macOS may run a download from another path, so compare processes, not paths.
running() { pgrep -f '/Contents/MacOS/CirclePostPlayground$' | sort || true; }
before="$(running)"
sw_vers
uname -m
open -n "$1"
pid=""
trap '[ -z "$pid" ] || kill "$pid"' EXIT
for _ in $(seq 60); do
  sleep 1
  pid="$(comm -13 <(echo "$before") <(running) | head -1)"
  if [ -n "$pid" ] && lsof -nP -a -p "$pid" -iTCP@127.0.0.1 -sTCP:LISTEN; then
    echo "The app runs and its server listens."
    exit 0
  fi
done
echo "No server after a minute." >&2
ls -t ~/Library/Logs/DiagnosticReports/CirclePostPlayground* 2>/dev/null | head -1 | xargs -I{} head -c 4000 {} >&2
exit 1
