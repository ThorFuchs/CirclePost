<h1 align="center"><img src="frame/icon.svg" width="96" alt=""><br>CirclePost</h1>

<p align="center"><strong>Encrypted group messages for two to eight people, without accounts.</strong><br>
<a href="https://thorfuchs.github.io/CirclePost/">Website</a> · <a href="https://thorfuchs.github.io/CirclePost/playground/">Playground</a> · <a href="https://thorfuchs.github.io/CirclePost/tour/">Ten-minute tour</a> · <a href="https://thorfuchs.github.io/CirclePost/security/">What the server sees</a> · <a href="https://thorfuchs.github.io/CirclePost/status/">Status</a></p>

[![Site](https://github.com/ThorFuchs/CirclePost/actions/workflows/site.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/CirclePost/actions/workflows/site.yml)
[![Playground](https://github.com/ThorFuchs/CirclePost/actions/workflows/playground.yml/badge.svg?branch=main)](https://github.com/ThorFuchs/CirclePost/actions/workflows/playground.yml)
[![License: Apache 2.0](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

Members of a Circle meet by scanning a QR code or typing a short code. Their devices encrypt every message with MLS ([RFC 9420](https://www.rfc-editor.org/rfc/rfc9420)). The server keeps the messages in order for a limited time and is designed so that it cannot read them.

CirclePost is in development. There is no supported release and no conformance or security claim.

## CirclePost Playground

<a href="https://thorfuchs.github.io/CirclePost/playground/">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Apps/CirclePostPlayground/Docs/images/window-dark.webp">
  <img src="Apps/CirclePostPlayground/Docs/images/window-light.webp" alt="The app: four chat windows, one person offline, and next to them the log of the server">
</picture>
</a>

A Mac app that runs the server and several people in one window. You write as each of them and see next to the chats what the server receives. Guided scenarios show one property at a time. [Walk through them on the website](https://thorfuchs.github.io/CirclePost/playground/#scenarios) or [download the app](https://github.com/ThorFuchs/CirclePost/releases/tag/playground-0.1.0) for macOS 15 or later. It is a development preview.

## The parts of CirclePost

| Repository | Content | Website |
|---|---|---|
| [CirclePost-Spec](https://github.com/ThorFuchs/CirclePost-Spec) | The protocol. Its text decides. | [Protocol](https://thorfuchs.github.io/CirclePost-Spec/) |
| [CirclePost-SDK](https://github.com/ThorFuchs/CirclePost-SDK) | The client side for Swift, Kotlin and Rust, with demo chats | [SDK](https://thorfuchs.github.io/CirclePost-SDK/) |
| [CirclePost-Server](https://github.com/ThorFuchs/CirclePost-Server) | A self-hosted server in Swift, and Circle Monitor | [Server](https://thorfuchs.github.io/CirclePost-Server/) |
| [CirclePost-Cloudflare](https://github.com/ThorFuchs/CirclePost-Cloudflare) | A server on Cloudflare Workers and Durable Objects, with a setup page | [Cloudflare](https://thorfuchs.github.io/CirclePost-Cloudflare/) |
| **CirclePost** (this repository) | The start page, the Playground, and the frame that all sites share | [Start page](https://thorfuchs.github.io/CirclePost/) |

## In this repository

- `Apps/CirclePostPlayground/`: [the Mac app](Apps/CirclePostPlayground/README.md).
- `pages/`: the text of the start page.
- `frame/`: header, footer, colours and style. [How the other repositories use it](frame/README.md).
- `recordings/`: what the tour and the scenarios showed when a script ran them. Do not edit these files by hand. `Apps/CirclePostPlayground/Scripts/record-scenarios.sh recordings/playground.json` records the scenarios.
- `sources.json`: the commit of the specification that the pages link to.

### See the site on your computer

You need Python 3.12 and a commit to build from.

```bash
python3 build.py --out /tmp/circlepost/CirclePost
python3 frame/check.py /tmp/circlepost/CirclePost /CirclePost/
python3 -m http.server 8000 --directory /tmp/circlepost
```

Then open <http://localhost:8000/CirclePost/>. `frame/browser-check.cjs` tries the pages in Chromium and needs Playwright; its first lines show how to call it.

## Contribute

[CONTRIBUTING.md](CONTRIBUTING.md) says how to report something and which checks a change needs, the [changelog](CHANGELOG.md) what has changed. Weaknesses in security are [reported privately](SECURITY.md).

## License

[Apache License 2.0](LICENSE)
