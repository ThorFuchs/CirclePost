# CirclePost start page

This repository holds the [start page of CirclePost](https://thorfuchs.github.io/CirclePost/), the guided tour, the status page, and the frame that all CirclePost sites share. It contains no protocol text and no product code:

| Repository | Content |
|---|---|
| [CirclePost-Spec](https://github.com/ThorFuchs/CirclePost-Spec) | The protocol. Its text decides. |
| [CirclePost-SDK](https://github.com/ThorFuchs/CirclePost-SDK) | Swift, Kotlin and Rust |
| [CirclePost-Server](https://github.com/ThorFuchs/CirclePost-Server) | Delivery Service in Swift for local development |
| [CirclePost-Cloudflare](https://github.com/ThorFuchs/CirclePost-Cloudflare) | Example with Workers and Durable Objects |

CirclePost is in development. There is no supported release and no conformance or security claim.

## See the site on your computer

You need Python 3.12 and a commit to build from.

```bash
python3 build.py --out /tmp/circlepost/CirclePost
python3 frame/check.py /tmp/circlepost/CirclePost /CirclePost/
python3 -m http.server 8000 --directory /tmp/circlepost
```

Then open <http://localhost:8000/CirclePost/>. `frame/browser-check.cjs` tries the pages in Chromium and needs Playwright; its first lines show how to call it.

## Where things are

- `pages/`: the text of the pages.
- `frame/`: header, footer, colours and style. [How the other repositories use it](frame/README.md).
- `sources.json`: the commit of the specification that the pages link to.
- `Apps/CirclePostPlayground/`: a Mac app that runs the server and several people in one window, for trying CirclePost. A scaffold for now. [Read more](Apps/CirclePostPlayground/README.md).
- `recordings/tour.json`: what three terminals showed when a script ran the commands of the tour. Do not edit it by hand.

Licensed under the [Apache License 2.0](LICENSE).
