# Contributing

Thank you for your interest. CirclePost is a pre-release that one person maintains in spare time, so an answer can take a while. Everyone here follows the [Code of Conduct](CODE_OF_CONDUCT.md).

## Where to say what

- **A weakness in security:** never in a public issue. [SECURITY.md](SECURITY.md) says how to report it privately.
- **A bug or an idea:** open an issue. Search for an existing one first.
- **Something about the protocol:** it is decided in [CirclePost-Spec](https://github.com/ThorFuchs/CirclePost-Spec), not here. A gap or a contradiction in the text is an issue there.
- **A larger change:** open an issue before you write it, so that nobody works for nothing. A small fix can be a pull request right away.

## Check your change

**Website** (`pages/`, `frame/`, `build.py`). You need Python 3.12 and a commit to build from. [The README](README.md#see-the-site-on-your-computer) says how to see the result.

```bash
python3 frame/frame.py
python3 build.py --out /tmp/circlepost/CirclePost
python3 frame/check.py /tmp/circlepost/CirclePost /CirclePost/
```

Then run `frame/browser-check.cjs`, and look at the pages at 375 px and on a desktop, in light and dark. The frame is changed only here; [frame/README.md](frame/README.md) says how it reaches the other sites.

**Playground** (`Apps/CirclePostPlayground`). You need a Mac with Xcode 27. Run `swift test` in that directory. [Its README](Apps/CirclePostPlayground/README.md) says more. If a scenario changes, record it again with `Scripts/record-scenarios.sh`.

## Pull requests

- One change for each pull request, against `main`. Say why, and link the issue.
- Say which checks you did not run. CI runs them all.
- Add a line under "Unreleased" in the [changelog](CHANGELOG.md) if somebody who uses this would notice the change.
- Write English in short sentences. Do not claim conformance, security or readiness for production.
- Do not write commands or output on the pages by hand. They come from `recordings/`.

Your contribution is under the [Apache License 2.0](LICENSE), like the rest (section 5 of the licence). There is no other agreement to sign.
