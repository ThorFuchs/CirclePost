# CirclePost Playground

A Mac app to try CirclePost without installing anything else. One window runs the local server and two to eight people with their own keys and databases. You form Circles, write in several chat windows and see next to them what the server receives.

**[Download version 0.1.0](https://github.com/ThorFuchs/CirclePost/releases/tag/playground-0.1.0)** for macOS 15 or later, on Apple silicon or Intel. You can form Circles, chat as each person, follow a message into the server log and run eleven guided scenarios. The [plan](Docs/Plan.md) says how it was built, the [concept](Docs/Concept.md) says why.

Development preview for local use. It makes no conformance or security claim.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Docs/images/window-dark.webp">
  <img src="Docs/images/window-light.webp" alt="The app: four chat windows in a grid, one person offline, and on the right the server log with names and one message as text and as bytes">
</picture>

## Build

You need a Mac with macOS 15 and Swift 6.4, which comes with Xcode 27.

```bash
git clone https://github.com/ThorFuchs/CirclePost.git
cd CirclePost/Apps/CirclePostPlayground
swift test
swift run CirclePostPlayground
```

`Scripts/build-app.sh` builds a double-clickable app into `build/`. It is signed for this Mac only and not for passing on.

On an exFAT volume add `--scratch-path` on the system volume to the `swift` commands.

`PlaygroundKit` and its tests also run on Linux. The Rust core of the SDK is published for Apple systems only, so run `Scripts/linux-sdk.sh` there first. It needs Rust.

## Where things are

| Path | Content |
|---|---|
| `Sources/PlaygroundKit` | Everything without a user interface: people, hand-over of invitations, names for IDs, scenarios |
| `Sources/CirclePostPlayground` | The SwiftUI app |
| `Tests/PlaygroundKitTests` | Tests with the real server and the real SDK |
| `Scripts/record-scenarios.sh` | Records what the scenarios say, for the [tour on the website](https://thorfuchs.github.io/CirclePost/playground/) |
| `Scripts/release-app.sh` | Makes the signed download, see [Releasing](Docs/Releasing.md) |
| `Dependencies/` | The SDK for Linux, fetched and built by the script, never committed |
