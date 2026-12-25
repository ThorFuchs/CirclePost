# CirclePost Playground

A Mac app to try CirclePost without installing anything else. One window runs the local server and two to eight people with their own keys and databases. You form Circles, write in several chat windows and see next to them what the server receives.

**Status: usable from source.** You can form Circles, chat as each person, follow a message into the server log and run eleven guided scenarios. A download does not exist yet. The [plan](Docs/Plan.md) says what comes next, the [concept](Docs/Concept.md) says why.

Development preview for local use. It makes no conformance or security claim.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/images/window-dark.webp">
  <img src="Docs/images/window-light.webp" alt="The app: four chat windows in a grid, one person offline, and on the right the server log with names and one message as text and as bytes">
</picture>

## Build

You need Swift 6.4 and Rust. The app itself needs macOS 15; `PlaygroundKit` and its tests also run on Linux.

```bash
git clone https://github.com/ThorFuchs/CirclePost.git
cd CirclePost/Apps/CirclePostPlayground
Scripts/bootstrap.sh
swift test
swift run CirclePostPlayground
```

`Scripts/build-app.sh` builds a double-clickable app into `build/`. It is signed for this Mac only and not for passing on.

`bootstrap.sh` fetches CirclePost-SDK and CirclePost-Server at the commits in [pins.json](pins.json) and builds the Rust core of the SDK. Run it again after changing a commit. On an exFAT volume add `--scratch-path` on the system volume to the `swift` commands.

## Where things are

| Path | Content |
|---|---|
| `Sources/PlaygroundKit` | Everything without a user interface: people, hand-over of invitations, names for IDs, scenarios |
| `Sources/CirclePostPlayground` | The SwiftUI app |
| `Tests/PlaygroundKitTests` | Tests with the real server and the real SDK |
| `Scripts/record-scenarios.sh` | Records what the scenarios say, for the [tour on the website](https://thorfuchs.github.io/CirclePost/playground/) |
| `Dependencies/` | Fetched and built by the script, never committed |
