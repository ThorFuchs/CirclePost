# SPDX-License-Identifier: Apache-2.0
"""Tests of frame/run-guides.py and frame/guides.py in a throwaway repository."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

FRAME = Path(__file__).resolve().parent.parent / "frame"
GUIDE = """<!-- description: A short guide. -->
# First guide

See [the second](second.md#a-part) and [the config](site.json).

```bash
echo "id $RANDOM"; echo ready > ~/file
```

```text
id …
```

<!-- run: background until "up" -->
```bash
echo up; while true; do sleep 1; cat ~/file; done
```

```text
up
```

<!-- run: not here, a thing, because it needs a Mac -->
```bash
exit 7
```

<!-- run: stop -->
```text
…
```
"""
CONFIG = {"part": "server", "base": "/CirclePost-Server/", "edition": "x", "title": "T", "eyebrow": "E", "lead": "L", "open": ["o"], "openShort": ["o"],
          "actions": [{"title": "Go", "address": "guides/first/"}], "groups": [{"title": "Guides", "pages": ["first.md", "second.md"]}]}


class Guides(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name) / "repository"
        self.root.mkdir()
        self.site = Path(directory.name) / "site"
        self.runs = Path(directory.name) / "runs.json"
        self.write(GUIDE)
        (self.root / "second.md").write_text("<!-- description: Another. -->\n# Second\n\nText.\n\n## A part\n")
        (self.root / "site.json").write_text(json.dumps(CONFIG))
        for command in (["init", "-q"], ["add", "."], ["-c", "user.name=t", "-c", "user.email=t@example.org", "commit", "-qm", "t"]):
            subprocess.run(["git", *command], cwd=self.root, check=True)

    def write(self, text):
        (self.root / "first.md").write_text(text)

    def tool(self, name, *arguments):
        return subprocess.run([sys.executable, str(FRAME / name), *map(str, arguments)], cwd=self.root, capture_output=True, text=True)

    def test_runs_and_builds(self):
        result = self.tool("run-guides.py", "--out", self.runs, "first.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(json.loads(self.runs.read_text())["guides"]["first.md"], {"ran": 2, "notRun": ["a thing, because it needs a Mac"]})
        result = self.tool("guides.py", "site.json", "--out", self.site, "--runs", self.runs)
        self.assertEqual(result.returncode, 0, result.stderr)
        page = (self.site / "guides/first/index.html").read_text()
        self.assertIn('href="../../guides/second/#a-part"', page)
        self.assertRegex(page, r'CirclePost-Server/blob/[0-9a-f]{40}/site\.json')
        self.assertNotIn("run: ", page.replace("Not run: ", ""))
        result = self.tool("check.py", self.site, "/CirclePost-Server/")
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_tested_code_in_tabs(self):
        (self.root / "Tests.swift").write_text("func test() {\n    // guide: go\n    if x {\n        go()\n    }\n    // guide: end\n}\n")
        code = "if x {\n    go()\n}\n"
        page = f"<!-- tabs -->\n\n### Swift\n\n<!-- from: Tests.swift#go -->\n```swift\n{code}```\n\n### Rust\n\nLater.\n\n<!-- end tabs -->\n"
        self.write("<!-- description: D. -->\n# First guide\n\nText.\n\n" + page)
        result = self.tool("guides.py", "site.json", "--out", self.site)
        self.assertEqual(result.returncode, 0, result.stderr)
        html = (self.site / "guides/first/index.html").read_text()
        self.assertIn('<a id="tab-swift" href="#swift">Swift</a><a id="tab-rust" href="#rust">Rust</a>', html)
        self.assertIn('<section id="rust"><h3>Rust</h3>\n<p>Later.</p>', html)
        self.assertNotIn("&lt;!--", html)
        for changed in (page.replace("go()", "stop()"), page.replace("<!-- from: Tests.swift#go -->\n", "")):
            self.write("<!-- description: D. -->\n# First guide\n\nText.\n\n" + changed)
            self.assertNotEqual(self.tool("guides.py", "site.json", "--out", self.site / "again").returncode, 0)

    def test_one_page(self):
        config = {k: v for k, v in CONFIG.items() if k != "groups"} | {"single": "second.md"}
        (self.root / "site.json").write_text(json.dumps(config))
        self.assertEqual(self.tool("guides.py", "site.json", "--out", self.site).returncode, 0)
        self.assertIn("<h1>Second</h1>", (self.site / "index.html").read_text())
        self.assertFalse((self.site / "guides").exists())
        self.assertEqual(self.tool("check.py", self.site, "/CirclePost-Server/").returncode, 0)

    def fails(self, text, message):
        self.write(text)
        result = self.tool("run-guides.py", "first.md")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(message, result.stdout)

    def test_other_output_fails(self):
        self.fails("```bash\necho one\n```\n\n```text\ntwo\n```\n", "expected:\ntwo")

    def test_exit_code_fails(self):
        self.fails("```bash\nfalse\n```\n", "exit code 1")

    def test_background_that_ends_fails(self):
        self.fails('<!-- run: background until "up" -->\n```bash\necho no\n```\n', "did not print 'up'")

    def test_missing_file_fails(self):
        self.write("<!-- description: D. -->\n# First\n\n[gone](gone.md)\n")
        self.assertIn("gone.md does not exist", self.tool("guides.py", "site.json", "--out", self.site).stderr)


if __name__ == "__main__":
    unittest.main()
