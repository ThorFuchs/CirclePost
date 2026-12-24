# Concept

## What it is for

Trying CirclePost takes a server, at least two clients and separate users today. The playground puts them into one Mac app. It shows how a Circle works and what a server learns about it.

Circle Monitor stays: it is for real devices that connect from outside. The playground is for showing.

## The window

- **Left:** Circles, people and scenarios.
- **Middle:** the chat windows of the chosen Circle, as a grid or as tabs. Each has a switch that takes this person offline.
- **Right:** the server, with its counters, its log and the chosen message as text and as the bytes sent.

The log leaves out the requests that only fetch, because they are most of it. A switch above it says how many there are and shows them. The menus can restart the server, change a key, leave a Circle and start over with nothing.

There are two to eight people. Their names are preset and can be changed. A person can be in several Circles.

## What the server knows

A switch changes between **Server only**, which shows what an operator would see, and **With names**, which adds what only this app knows.

| Information | The server knows | The app adds |
|---|---|---|
| Circle | A random ID, its state, the number of members | A name such as "Band" |
| Sender | The ID of the member in this Circle | Peter, Paul, Mary |
| Message | Encrypted bytes, size, time and order | The text |
| One person in two Circles | Two different IDs | That it is one person |
| Refused request | Status and error code | One sentence that explains it |

The server can see which requests belong to one Circle. It does not learn who the people are or what they write. The IDs do not link two Circles, but network addresses and times could. The app says so.

## Rules of the protocol that shape the app

- The members of a Circle are fixed. Another combination of people is a new Circle.
- When one person leaves, the Circle closes for everyone.

## Scenarios

Each runs step by step, explains every step in one sentence and leaves the app usable afterwards. A finished one gets a check mark and offers the next.

**How a Circle works**

| Scenario | What it shows |
|---|---|
| Form a Circle | Invitation, consent and activation, with the early requests that the server refuses |
| Chat | Text at the sender, encrypted bytes at the server, text at the others. A search through the files of the server finds neither a message nor a name. |
| Several Circles | One person has another ID in each Circle |

**When something goes wrong**

| Scenario | What it shows |
|---|---|
| Offline and back | Missed messages arrive. A message written offline stays "not sent" until it is sent again. |
| An answer gets lost | The connection breaks after the server stored a message. The same bytes go out again, and the message is there only once. |
| Send at the same time | The server decides one order, and everyone sees it. It refuses what comes too late, and the SDK tries again. |
| Restart the server | The chat goes on |
| Messages expire | The clock jumps past the retention time. Somebody who was away too long learns that messages are missing. |

**Who may do what**

| Scenario | What it shows |
|---|---|
| A stranger asks | Without a key of a member the server refuses, and it does not say whether the Circle exists |
| Change a key | A person gets a new key and goes on writing. The old key is refused. |
| Leave a Circle | The Circle closes for everyone |

## What was tried

On 24 December 2026 the first nine scenarios ran in one Linux process with the commits in `pins.json`, without a user interface and without changes to SDK or server. Forming and activating a Circle of eight took about 3.5 seconds, most of it waiting between polls.

Things to know when building:

- `ChatDevice.activate` directly after joining fails with `invalidOrigin("")`. Read `status` of the invited device first, as `PlaygroundCircle.invite` does (ThorFuchs/CirclePost-SDK#29).
- A message written offline is not sent again by itself, and `CircleChat` has no call for it. `PersonChat.sendAgain` uses the session below it (ThorFuchs/CirclePost-SDK#30).
- A person whose messages expired is blocked for good and does not see a later closure of the Circle.
- Server and people need the same clock. `MonitorModel.advanceClock` moves the server, and the `clock` closures of `ChatDevice` and `CirclePostClient` must follow.
- `MonitorModel` carries German error texts.
- After a jump of the clock no new Circle can be formed, because the SDK checks new keys against the clock of the computer (ThorFuchs/CirclePost-SDK#32). The scenario "Messages expire" therefore runs with a server and people of its own.

## Architecture

`PlaygroundKit` connects two existing parts: `CircleChatKit` of the SDK for each person and `CircleMonitorKit` of the server for starting, log and counters. They talk over HTTP on `127.0.0.1`. The scenarios live in `PlaygroundKit`, so tests run them without a window.
