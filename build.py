#!/usr/bin/env python3
# SPDX-License-Identifier: Apache-2.0
"""Build the CirclePost start page.

    python3 build.py --out /tmp/circlepost-site [--fetch-status]

Needs only Python 3.12. The pages in pages/ hold the text; {{...}} is filled
from the frame, sources.json and the recording of the tour. With
--fetch-status the status page reads build-info.json of every published site.
"""
import argparse
import html
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import urllib.request

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "frame"))
import frame  # noqa: E402

H = html.escape
BASE = "/CirclePost/"
PAGES = {"index": "", "playground": "playground/", "tour": "tour/", "security": "security/", "status": "status/", "404": None}
SPEC = json.loads((ROOT / "sources.json").read_text())["specification"]
APP = ROOT / "Apps/CirclePostPlayground"
PLAYGROUND = json.loads((ROOT / "recordings/playground.json").read_text(encoding="utf-8"))
TOUR = json.loads((ROOT / "recordings/tour.json").read_text())
WHO = {"server": "Server", "anna": "Anna", "eva": "Eva"}


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, text=True).strip()


class Steps:
    """The recorded commands of each terminal. Every one has to be shown."""

    def __init__(self):
        self.of = {who: [s for s in TOUR["steps"] if s["terminal"] == who] for who in WHO}
        self.shown, self.panels = set(), 0

    def panel(self, who, steps, output=True):
        self.panels += 1
        name = f"commands-{self.panels}"
        commands = "\n".join(s["command"] for s in steps)
        parts = []
        for step in steps:
            parts.append(f'<span class="typed">$ {H(step["command"])}</span>')
            if output and step["output"]:
                parts.append(H(step["output"]))
        return (f'<div class="panel"><header><span class="who">{WHO[who]}</span>'
                f'<button class="copy" type="button" data-copy="{name}" hidden aria-label="Copy the commands of {WHO[who]}">Copy</button></header>'
                f'<pre tabindex="0" aria-label="Terminal of {WHO[who]}"><code>' + "\n".join(parts) + "</code></pre>"
                f'<pre id="{name}" hidden>{H(commands)}</pre></div>')

    def commands(self, who, start, end):
        start, end = int(start), int(end)
        steps = self.of[who][start:end]
        assert len(steps) == end - start, (who, start, end)
        self.shown.update((who, i) for i in range(start, end))
        # The log of the server stands at the end of the page.
        if steps[-1]["output"].startswith('{"kind"'):
            first = steps[-1]["output"].split("\n", 1)[0]
            steps = steps[:-1] + [{**steps[-1], "output": first}]
        return self.panel(who, steps)

    def log(self):
        lines = self.of["server"][-1]["output"].split("\n")[1:]
        rows = []
        for line in lines:
            entry = json.loads(line)
            assert entry["kind"] == "request"
            code = f' {H(entry["code"])}' if "code" in entry else ""
            rows.append(f'<tr><td>{H(entry["method"])}</td><td><code>{H(entry["target"])}</code></td><td>{entry["status"]}{code}</td></tr>')
        return ('<div class="table-scroll" tabindex="0" role="region" aria-label="Requests the server answered"><table class="facts-table"><thead><tr><th scope="col">Method</th><th scope="col">Address</th>'
                f'<th scope="col">Answer</th></tr></thead><tbody>{"".join(rows)}</tbody></table></div>')

    def check(self):
        everything = {(who, i) for who, steps in self.of.items() for i in range(len(steps))}
        assert self.shown == everything, f"not on the page: {everything - self.shown}"


def phone(x, y):
    x, y = int(x), int(y)
    return (f'<rect class="paper" x="{x - 18}" y="{y - 30}" width="36" height="60" rx="6"/>'
            f'<path d="M{x - 9} {y - 14}H{x + 5}M{x - 9} {y - 4}H{x + 9}M{x - 4} {y + 21}H{x + 4}"/>'
            f'<rect class="fill" x="{x - 10}" y="{y + 4}" width="20" height="9" rx="4.5"/>')


def picture(name, alt, root="../", lazy=True):
    """A picture of the app, in light and dark. The files lie next to the app."""
    light = APP / f"Docs/images/{name}-light.webp"
    assert light.is_file() and light.with_name(f"{name}-dark.webp").is_file(), name
    data = light.read_bytes()
    assert data[12:16] == b"VP8 "
    width, height = (int.from_bytes(data[i:i + 2], "little") & 0x3FFF for i in (26, 28))
    return (f'<figure class="shot"><picture><source media="(prefers-color-scheme: dark)" srcset="{root}images/{name}-dark.webp">'
            f'<img src="{root}images/{name}-light.webp" width="{width}" height="{height}" alt="{H(alt)}"{" loading=lazy" if lazy else ""}></picture></figure>')


def app_commands():
    """The commands to build the app, as its README has them."""
    commands = re.search(r"```bash\n(.*?)\n```", (APP / "README.md").read_text(encoding="utf-8"), re.S)[1]
    typed = "\n".join(f'<span class="typed">$ {H(line)}</span>' for line in commands.splitlines())
    return ('<div class="panel"><header><span>Terminal</span><button class="copy" type="button" data-copy="build-commands" hidden aria-label="Copy the commands">Copy</button></header>'
            f'<pre tabindex="0" aria-label="Commands to build the app"><code>{typed}</code></pre><pre id="build-commands" hidden>{H(commands)}</pre></div>')


# What a scenario is about. The steps below it come from the recording.
ABOUT = {
    "formCircle": "How three people become a Circle, and why the server refuses the first requests.",
    "chat": "One message from both sides: text for the members, bytes for the server.",
    "severalCircles": "One person in two Circles has two IDs.",
    "offlineAndBack": "What happens to messages while somebody has no connection.",
    "lostAnswer": "The server has the message, but its answer never arrives.",
    "sendAtTheSameTime": "Three people write at once, and still everybody reads the same order.",
    "restartServer": "The server stops and starts, and the chat goes on.",
    "messagesExpire": "The clock jumps ahead, and somebody was away too long.",
    "strangerAsks": "Somebody who is not a member tries to read a Circle.",
    "changeKey": "A member gets a new key and stays the same member.",
    "leaveCircle": "One person leaves, and the Circle closes for all.",
}


def scenarios():
    """Every recorded scenario as a tab, in the groups of the app. Without the
    script all are visible."""
    tours = PLAYGROUND["scenarios"]
    assert [t["id"] for t in tours] == list(ABOUT), "a scenario has no introduction in build.py"
    groups = {}
    for tour in tours:
        name = "scenario-" + re.sub(r"[A-Z]", lambda m: "-" + m[0].lower(), tour["id"])
        tabs, panels = groups.setdefault(tour["group"], ([], []))
        tabs.append(f'<a id="{name}-tab" href="#{name}">{H(tour["title"])}</a>')
        steps = []
        for step in tour["steps"]:
            item = f'<p>{H(step["sentence"])}</p>'
            if message := step.get("message"):
                item += (f'<dl class="sealed"><dt>{H(message["from"])} writes</dt><dd>{H(message["text"])}</dd>'
                         f'<dt>The server gets</dt><dd>{message["bytes"]} bytes: <code>… {H(message["end"])}</code></dd></dl>')
            # Most scenarios begin with a new Circle. The first one shows how that looks in the log.
            if step["requests"] and (steps or tour is tours[0]):
                item += '<p class="logged">In the log: ' + " · ".join(
                    f'{H(r["member"])}, {H(r["request"])} <code>{r["status"]}{" " + H(r["code"].removeprefix("circlepost.")) if "code" in r else ""}</code>'
                    + (f' × {r["times"]}' if r["times"] > 1 else "") for r in step["requests"]) + "</p>"
            steps.append(f"<li>{item}</li>")
        shot = picture(f"scenario-{tour['id']}", f"The app during the scenario “{tour['title']}”") if (APP / f"Docs/images/scenario-{tour['id']}-light.webp").is_file() else ""
        panels.append(f'<section id="{name}" class="card"><h4 style="margin-top:0">{H(tour["title"])}</h4><p class="section-lead">{H(ABOUT[tour["id"]])}</p><ol class="said">{"".join(steps)}</ol>{shot}</section>')
    return "\n".join(f'<h3 style="margin-top:44px">{H(group)}</h3>\n<div class="tabs" aria-label="{H(group)}">{"".join(tabs)}</div>\n' + "\n".join(panels)
                     for group, (tabs, panels) in groups.items())


def fetch(part):
    if not part["published"]:
        return None
    try:
        with urllib.request.urlopen(part["site"] + "build-info.json", timeout=20) as answer:
            info = json.loads(answer.read(100_000))
        assert re.fullmatch(r"[0-9a-f]{40}", info["commit"]) and isinstance(info["edition"], str)
        assert all(isinstance(x, str) for k in ("platforms", "open") for x in info[k])
        return info
    except Exception as error:  # the page says "unknown" for every reason
        print(f"warning: no state of {part['id']}: {error}", file=sys.stderr)
        return None


def status_table(ask):
    rows = []
    for part in frame.PARTS[1:]:
        info = fetch(part) if ask else None
        if info:
            commit = info["commit"]
            cells = [H(info["edition"]), f'<a href="{H(part["repository"])}/tree/{commit}"><code>{commit[:12]}</code></a>',
                     H(", ".join(info["platforms"]) or "–"), H("; ".join(info["open"]) or "–")]
        else:
            cells = ["unknown"] * 4
        rows.append(f'<tr><th scope="row"><a href="{H(frame.href(part["id"]))}">{H(part["title"])}</a></th>' + "".join(f"<td>{c}</td>" for c in cells) + "</tr>")
    return ('<table class="facts-table"><thead><tr><th scope="col">Part</th><th scope="col">Edition</th><th scope="col">Commit</th>'
            f'<th scope="col">Checked on</th><th scope="col">Open</th></tr></thead><tbody>{"".join(rows)}</tbody></table>')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--fetch-status", action="store_true")
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True)
    commit, steps = git("rev-parse", "HEAD"), Steps()
    minutes = max(1, round(TOUR.get("seconds", 0) / 60))

    def fill(match):
        field, _, rest = match[1].partition("|")
        values = rest.split("|") if rest else []
        kind, _, value = field.partition(":")
        match kind:
            case "phone": return phone(*values)
            case "part": return H(frame.href(value))
            case "spec": return H(f'{SPEC["repository"]}/blob/{SPEC["commit"]}/spec/{value}')
            case "edition": return H(SPEC["edition"])
            case "commands": return steps.commands(*values)
            case "log": return steps.log()
            case "status": return status_table(args.fetch_status)
            case "picture": return picture(value, *values, root=root, lazy=name != "index" and value != "window")
            case "scenarios": return scenarios()
            case "count": return ("no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve")[len(PLAYGROUND["scenarios"])]
            case "Count": return fill(re.match(r"\{\{(.+?)\}\}", "{{count}}")).capitalize()
            case "app-commands": return app_commands()
            case "app-platform": return H(PLAYGROUND["platform"])
            case "app-commit": return f'https://github.com/ThorFuchs/{value}/tree/{PLAYGROUND["commits"][value]}'
            case "platform": return H(TOUR["platform"])
            case "duration": return f"{minutes} minutes"
            case "recorded": return f'https://github.com/ThorFuchs/{value}/tree/{TOUR["commits"][value]}'
            case "base": return BASE
        raise ValueError(f"unknown field {match[0]}")

    for name, directory in PAGES.items():
        # A 404 page appears at any depth, so its addresses are absolute.
        root = BASE if directory is None else "../" if directory else "./"
        text = (ROOT / "pages" / f"{name}.html").read_text(encoding="utf-8")
        meta = dict(re.findall(r"<!-- (title|description): (.*?) -->\n", text))
        body = re.sub(r"\{\{(.+?)\}\}", fill, re.sub(r"<!-- (title|description): .*? -->\n", "", text))
        page = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
{frame.head("home", directory, html.unescape(meta["title"]), html.unescape(meta["description"]))}
<meta name="color-scheme" content="light dark">
<meta name="circlepost:commit" content="{commit}">
<link rel="icon" href="{root}icon.svg" type="image/svg+xml">
<link rel="stylesheet" href="{root}site.css">
<script src="{root}site.js" defer></script>
</head>
<body>
{frame.header(name if name in frame.HOME else "home", root)}
{frame.preview("home", commit)}
<main id="main">
{body}</main>
{frame.footer("home", commit)}
</body>
</html>
'''
        target = out / (f"{name}.html" if not directory else directory + "index.html")
        target.parent.mkdir(exist_ok=True)
        target.write_text(page, encoding="utf-8")
    steps.check()
    for name in ("site.css", "site.js", "icon.svg"):
        shutil.copy(ROOT / "frame" / name, out / name)
    shutil.copy(ROOT / "pages/social.png", out / "social.png")
    shutil.copy(ROOT / "recordings/tour.json", out / "tour/tour.json")
    shutil.copy(ROOT / "recordings/playground.json", out / "playground/recording.json")
    (out / "images").mkdir()
    for used in sorted(set(re.findall(r"images/([\w-]+\.webp)", "".join(p.read_text(encoding="utf-8") for p in out.rglob("*.html"))))):
        shutil.copy(APP / "Docs/images" / used, out / "images" / used)
    (out / "build-info.json").write_text(json.dumps({"part": "home", "commit": commit, "preview": True, "tour": TOUR["commits"],
                                                     "tourComplete": TOUR["complete"]}, indent=2) + "\n")
    (out / ".nojekyll").touch()
    print(f"built {len(PAGES)} pages in {out}")


if __name__ == "__main__":
    main()
