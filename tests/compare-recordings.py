#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Does the website still show the scenarios of the app?

    python3 tests/compare-recordings.py recordings/playground.json NEW

Fails if scenarios, steps or sentences changed since the recording. IDs,
numbers and the order of simultaneous messages differ in every run. When three
people write at once, even the sentence depends on who was faster.
"""
import json
import sys

BY_CHANCE = {"sendAtTheSameTime"}


def words(sentence):
    return sorted(w for w in sentence.split() if not any(c.isdigit() for c in w) and "…" not in w)


def shape(file):
    with open(file, encoding="utf-8") as recording:
        return [(t["id"], t["group"], t["title"], [t["id"] in BY_CHANCE or words(s["sentence"]) for s in t["steps"]]) for t in json.load(recording)["scenarios"]]


old, new = map(shape, sys.argv[1:3])
if old != new:
    changed = [b for b in new if b not in old] or [a for a in old if a not in new] or new
    sys.exit(f"The recording is out of date ({', '.join(t[2] for t in changed)}). Run Scripts/record-scenarios.sh of the app and commit recordings/playground.json.")
print(f"PASS recording: {len(new)} scenarios")
