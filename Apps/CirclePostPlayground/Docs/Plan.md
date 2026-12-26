# Plan

One pull request per step, in this order.

| Step | Result | State |
|---|---|---|
| 0 | Package, pinned sources, wiring test, start window | Done |
| 1 | Core without a window | Done |
| 2 | Chat windows and server view | Done |
| 3 | Scenarios | Done |
| 4 | Download | Open, needs decisions of the owner |

## 1. Core

`PlaygroundKit` starts the server, holds two to eight people, forms any number of Circles, sends and fetches, and maps the IDs of the server to names. Each person has a network switch. The encrypted bytes of each append are recorded at the sender.

Done when tests on Linux cover Circles of 2 and 8, one person in several Circles, offline and back, and the mapping of every log line to a name or to "unknown".

## 2. Chat windows and server view

Grid and tabs, a new Circle from chosen people, writing as each person, the log with "Server only" and "With names", and a chosen message as text and as bytes.

Done when a person can form a Circle of four, chat and follow each message into the log on a Mac, by mouse and by keyboard, in English and German, light and dark.

## 3. Scenarios

The scenarios of the [concept](Concept.md), step by step with one sentence each, with clock and server restart.

Done when each scenario runs from the window and as a test on Linux.

## 4. Download

A signed and notarized app as a GitHub release, linked from the start page. Before that:

- done: the app takes the SDK and the server as packages by version, and a Mac needs neither Rust nor a script;
- done: `Scripts/build-app.sh --download` makes the ZIP, for Apple silicon and Intel;
- open: the owner signs, notarizes and publishes it, see [Releasing](Releasing.md).

Done when the downloaded app starts on a Mac without Xcode, Rust or any other setup.
