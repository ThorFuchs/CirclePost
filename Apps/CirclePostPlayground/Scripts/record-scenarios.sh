#!/usr/bin/env bash
# Runs all scenarios with the real server and the real SDK and records what
# they say: Scripts/record-scenarios.sh FILE
# The start page shows recordings/playground.json at the root of this
# repository. Record it again after a change of the scenarios. On
# Linux, run bootstrap.sh first.
set -euo pipefail
file="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
cd "$(dirname "$0")/.."
raw="$(mktemp)"
trap 'rm -f "$raw"' EXIT
CIRCLEPOST_RECORDING="$raw" swift test --filter RecordingTests
python3 - "$raw" "$file" <<'PYTHON'
import json, platform, re, sys
raw, file = sys.argv[1:]
system = {"Darwin": "macOS"}.get(platform.system(), platform.system())
versions = dict(re.findall(r'^let (sdk|server): Version = "(.+)"$', open("Package.swift").read(), re.M))
recording = {"versions": {"CirclePost-SDK": versions["sdk"], "CirclePost-Server": versions["server"]}, "platform": f"{system} {platform.machine()}", **json.load(open(raw))}
with open(file, "w", encoding="utf-8") as out:
    out.write(json.dumps(recording, indent=2, ensure_ascii=False) + "\n")
print(f"recorded {len(recording['scenarios'])} scenarios in {file}")
PYTHON
