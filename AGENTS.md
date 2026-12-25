# Working on the CirclePost start page

- The protocol is decided in CirclePost-Spec. Pages here sum it up in plain words and link every statement to the text. If the two differ, change the page.
- Do not claim conformance, security, certification or readiness for production. Every page keeps the note "Development preview" with its commit until there is a stable release.
- Do not write commands or output by hand. They come from `recordings/tour.json`, which `scripts/tour.py` in CirclePost-SDK records, and from `recordings/playground.json`, which `Scripts/record-scenarios.sh` of the Playground records.
- Change the frame only here, run `python3 frame/frame.py --write`, then renew the copies in the other repositories.
- Before a pull request, run `frame/frame.py`, `build.py`, `frame/check.py` and `frame/browser-check.cjs`, and look at the pages at 375 px and on a desktop, in light and dark.
- Write English in short sentences. Do not name private projects.
- `Apps/CirclePostPlayground` has [its own rules](Apps/CirclePostPlayground/AGENTS.md). The rules for the pages do not apply there.
