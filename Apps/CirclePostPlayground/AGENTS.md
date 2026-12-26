# Working on CirclePost Playground

Read [Docs/Concept.md](Docs/Concept.md) and [Docs/Plan.md](Docs/Plan.md) first. Build one step of the plan per pull request, in order.

- **The server stays blind.** Never give it names or plaintext, and never change it to reveal more. Names come from the people in the app. Encrypted bytes are recorded where a person sends them.
- **Nothing is faked.** Every number, log line and message comes from the running server and SDK. Only the hand-over of invitations stays inside the app instead of using a camera.
- Protocol, SDK and server are changed in their own repositories. Here, only the two commits in `Package.swift` move. Afterwards run `Scripts/record-scenarios.sh`, and commit `Package.resolved` as a Mac writes it: Linux leaves out the SDK. `Dependencies/` is never edited or committed.
- `PlaygroundKit` imports neither SwiftUI nor AppKit, and its tests pass on Linux.
- Show an error in plain words where it happened. Never swallow one.
- Listen on the loopback interface only. Data lives in a temporary directory and starts empty.
- Keep the note "Development preview" visible. Do not claim conformance, security or readiness for production.
- Code, comments and pull requests are in English. The interface is in English and German.
- Before a pull request, run `swift test`. For changes to the app, run it on a Mac, check the changed flow by hand and add pictures in light and dark. Say what was not run.
