// Every test runs the real server and the real SDK over HTTP on 127.0.0.1.
import CircleChatKit
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import PlaygroundKit

/// Starts a playground, runs `body` and removes everything again.
@MainActor
func withPlayground(people: Int, _ body: (Playground) async throws -> Void) async throws {
    let playground = Playground()
    try await playground.start(people: people)
    do { try await body(playground) } catch {
        try? await playground.stop()
        throw error
    }
    let directory = try #require(playground.server.settings.directory)
    try await playground.stop()
    #expect(!FileManager.default.fileExists(atPath: URL(fileURLWithPath: directory).deletingLastPathComponent().path))
}

@MainActor
extension Playground {
    /// The log arrives a moment after the answers. Waits until it is quiet.
    func settledLog() async throws -> [LogLine] {
        var count = -1
        while count != server.log.totalRequests {
            count = server.log.totalRequests
            try await Task.sleep(for: .milliseconds(200))
        }
        return log
    }
}

@MainActor
private func texts(_ circle: PlaygroundCircle, _ person: Person) throws -> [String] {
    try #require(circle.chat(of: person)).messages.map(\.text)
}

@Suite(.timeLimit(.minutes(2))) @MainActor
struct PlaygroundTests {
    @Test(arguments: [2, 8])
    func everybodyInACircleReadsEveryMessage(size: Int) async throws {
        try await withPlayground(people: size) { playground in
            let circle = try await playground.formCircle(name: "Band", members: playground.people)
            #expect(circle.stage == .active)
            #expect(Set(playground.people.compactMap { circle.memberID(of: $0) }).count == size)

            for person in playground.people { try await playground.send("Hello from \(person.name)", as: person, in: circle) }
            let expected = playground.people.map { "Hello from \($0.name)" }
            for person in playground.people {
                #expect(try texts(circle, person) == expected)
                let chat = try #require(circle.chat(of: person))
                #expect(chat.problem == nil)
                #expect(chat.messages.allSatisfy { $0.delivery == .stored })
                // Every sender is somebody the app can name.
                #expect(chat.messages.map { circle.person(memberID: $0.sender ?? "")?.name } == playground.people.map(\.name))
            }
            await playground.server.refresh()
            #expect(playground.server.overview?.circles.first?.headSequence == UInt64(size))

            // Every line that carries an ID leads to the Circle and a person.
            let log = try await playground.settledLog()
            #expect(!log.isEmpty)
            for line in log {
                #expect(line.circle.known === circle)
                #expect((line.entry.event.memberID == nil) == (line.person.id == nil))
                #expect((line.person.id == nil) == (line.person.known == nil))
                // Only a refused request leaves the sender open.
                if line.person.known == nil { #expect(line.entry.event.status == 401) }
            }

            // Each stored append leads back to the text and to the bytes.
            let stored = log.filter { $0.entry.event.operation == "append" && $0.entry.event.status == 201 }
            #expect(stored.count == size)
            let counters = playground.counters
            #expect(counters.circles == 1 && counters.stored == size && counters.requests == log.count)
            #expect(counters.bytes == stored.compactMap(\.payloadBytes).reduce(0, +))
            for (line, person) in zip(stored.reversed(), playground.people) {
                #expect(playground.line(storing: try #require(line.sequence), in: try #require(circle.circleID))?.id == line.id)
                let trace = try #require(playground.trace(line))
                #expect(trace.sender === person)
                #expect(trace.text == "Hello from \(person.name)")
                #expect(trace.bytes.count == line.entry.event.payloadBytes)
                #expect(trace.bytes.range(of: Data(trace.text.utf8)) == nil)
            }
        }
    }

    @Test func theServerHasNeitherNamesNorText() async throws {
        try await withPlayground(people: 3) { playground in
            try playground.rename(playground.people[0], to: "Wilhelmina")
            let circle = try await playground.formCircle(name: "Secret rehearsal", members: playground.people)
            try await playground.send("Meet at the old lighthouse", as: playground.people[0], in: circle)

            let directory = URL(fileURLWithPath: try #require(playground.server.settings.directory))
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let stored = try files.map { try Data(contentsOf: $0) }.reduce(Data(), +)
            // The search would find what the server does have.
            #expect(stored.range(of: Data(try #require(circle.circleID).utf8)) != nil)
            for secret in ["Wilhelmina", "Secret rehearsal", "lighthouse"] {
                #expect(stored.range(of: Data(secret.utf8)) == nil)
            }
        }
    }

    @Test func onePersonHasAnotherIDInEachCircle() async throws {
        try await withPlayground(people: 3) { playground in
            let (peter, paul, mary) = (playground.people[0], playground.people[1], playground.people[2])
            let first = try await playground.formCircle(members: [peter, paul])
            let same = try await playground.formCircle(members: [peter, paul])
            let all = try await playground.formCircle(members: [mary, peter, paul])
            #expect(playground.circles.map(\.name) == ["Peter, Paul", "Peter, Paul 2", "Mary, Peter, Paul"])
            #expect(playground.circles(of: peter).count == 3)
            #expect(playground.circles(of: mary).count == 1)
            #expect(Set([first, same, all].compactMap { $0.memberID(of: peter) }).count == 3)

            try await playground.send("one", as: peter, in: first)
            try await playground.send("two", as: peter, in: same)
            try await playground.send("three", as: peter, in: all)
            #expect(try texts(first, paul) == ["one"])
            #expect(try texts(same, paul) == ["two"])
            #expect(try texts(all, mary) == ["three"])

            let appends = try await playground.settledLog().filter { $0.entry.event.operation == "append" }
            #expect(appends.allSatisfy { $0.person.known === peter })
            #expect(Set(appends.compactMap(\.person.id)).count == 3)

            // A new name shows up in lines that were there before.
            try playground.rename(peter, to: "Petra")
            #expect(playground.log.contains { $0.person.known?.name == "Petra" })
            #expect(throws: PlaygroundError.nameTaken("paul")) { try playground.rename(peter, to: "paul") }

            // Somebody in a Circle cannot be taken away.
            await #expect(throws: PlaygroundError.stillInCircle(person: "Mary", circle: "Mary, Peter, Paul")) {
                try await playground.setPeople(count: 2)
            }
            #expect(playground.people.count == 3)
        }
    }

    @Test func circlesFormedAtTheSameTimeDoNotMix() async throws {
        try await withPlayground(people: 4) { playground in
            let people = playground.people
            async let left = playground.formCircle(name: "Left", members: [people[0], people[1], people[2]])
            async let right = playground.formCircle(name: "Right", members: [people[2], people[3], people[0]])
            for circle in try await [left, right] {
                #expect(circle.stage == .active)
                try await playground.send(circle.name, as: circle.members[2], in: circle)
                #expect(try texts(circle, circle.members[0]) == [circle.name])
            }
        }
    }

    @Test func offlineAndBack() async throws {
        try await withPlayground(people: 3) { playground in
            let (peter, paul, mary) = (playground.people[0], playground.people[1], playground.people[2])
            let circle = try await playground.formCircle(members: playground.people)
            let pauls = try #require(circle.chat(of: paul))

            await playground.setOnline(false, for: paul)
            let before = try await playground.settledLog().filter { $0.person.known === paul }.count
            try await playground.send("Where is Paul?", as: peter, in: circle)
            try await playground.send("On my way", as: paul, in: circle)
            #expect(pauls.messages.map(\.text) == ["On my way"])
            #expect(pauls.messages.map(\.delivery) == [.notSent])
            #expect(pauls.problem?.english == "Offline. Nothing was sent or fetched.")
            #expect(try texts(circle, mary) == ["Where is Paul?"])
            // Nothing of what Paul did reached the server.
            #expect(try await playground.settledLog().filter { $0.person.known === paul }.count == before)

            await #expect(throws: PlaygroundError.offline(["Paul"])) { try await playground.formCircle(members: [peter, paul]) }
            #expect(playground.circles.count == 1)

            // Back online he gets what he missed; his own message waits.
            await playground.setOnline(true, for: paul)
            #expect(pauls.problem == nil)
            #expect(pauls.messages.map(\.text) == ["Where is Paul?", "On my way"])
            #expect(pauls.messages.map(\.delivery) == [.stored, .notSent])
            #expect(try texts(circle, mary) == ["Where is Paul?"])

            // Sent again it is still one message.
            let waiting = try #require(pauls.messages.last)
            try await playground.sendAgain(waiting.id, as: paul, in: circle)
            #expect(pauls.messages.map(\.delivery) == [.stored, .stored])
            for person in playground.people { #expect(try texts(circle, person) == ["Where is Paul?", "On my way"]) }

            // A stored message is not sent twice.
            try await playground.sendAgain(waiting.id, as: paul, in: circle)
            #expect(try texts(circle, mary).count == 2)
        }
    }

    @Test func aMissingAnswerIsSettledLater() async throws {
        try await withPlayground(people: 2) { playground in
            let (peter, paul) = (playground.people[0], playground.people[1])
            let circle = try await playground.formCircle(members: [peter, paul])
            let peters = try #require(circle.chat(of: peter))
            peter.network.dropNextAppendAnswer()
            try await playground.send("Did it arrive?", as: peter, in: circle)
            #expect(peters.messages.map(\.delivery) == [.sending])
            await playground.setOnline(true, for: peter)
            #expect(peters.messages.map(\.delivery) == [.stored])
            #expect(try texts(circle, paul) == ["Did it arrive?"])
            // Both appends are in the log, and both lead to the message.
            let appends = try await playground.settledLog().filter { $0.entry.event.operation == "append" }
            #expect(appends.allSatisfy { playground.trace($0)?.text == "Did it arrive?" })
        }
    }

    @Test func anInterruptedActivationGoesOn() async throws {
        try await withPlayground(people: 2) { playground in
            playground.patience = .milliseconds(1)
            await #expect(throws: PlaygroundError.activationTookTooLong) { try await playground.formCircle(members: playground.people) }
            let circle = try #require(playground.circles.first)
            #expect(circle.stage == .interrupted(PlaygroundError.activationTookTooLong.phrase))
            await #expect(throws: PlaygroundError.circleNotActive) { try await playground.send("Too early", as: playground.people[0], in: circle) }

            playground.patience = .seconds(60)
            try await playground.resumeForming(circle)
            try await playground.send("Now", as: playground.people[0], in: circle)
            #expect(try texts(circle, playground.people[1]) == ["Now"])
        }
    }

    @Test func aCircleNeedsTwoDifferentPeople() async throws {
        try await withPlayground(people: 2) { playground in
            let peter = playground.people[0]
            for members in [[], [peter], [peter, peter]] {
                await #expect(throws: PlaygroundError.circleSize) { try await playground.formCircle(members: members) }
            }
            #expect(playground.circles.isEmpty)
        }
    }

    @Test func aStrangerInTheLogStaysUnknown() async throws {
        try await withPlayground(people: 2) { playground in
            let circle = try await playground.formCircle(members: playground.people)
            // Another client asks for a Circle that nobody here knows.
            let listen = try #require(playground.server.phase.session?.listen)
            let stranger = "AAAAAAAAAAAAAAAAAAAAAA"
            _ = try await URLSession.shared.data(from: try #require(URL(string: "\(listen)/v1/circles/\(stranger)/head")))
            _ = try await URLSession.shared.data(from: try #require(URL(string: "\(listen)/v1/capabilities")))
            let log = try await playground.settledLog()
            let request = try #require(log.first { $0.entry.event.circleID == stranger })
            guard case .unknown(stranger) = request.circle, case .none = request.person else { Issue.record("\(request)"); return }
            #expect(log.contains { $0.entry.event.operation == "discovery" && $0.circle.id == nil })
            #expect(circle.circleID != stranger)
        }
    }

    @Test func quickClicksAddEveryPersonOnce() async throws {
        try await withPlayground(people: 2) { playground in
            // The same count each time, because nothing says which begins first.
            async let first: Void = playground.setPeople(count: 5)
            async let second: Void = playground.setPeople(count: 5)
            async let third: Void = playground.setPeople(count: 5)
            _ = try await (first, second, third)
            #expect(playground.people.map(\.id) == Array(0..<5))
            #expect(playground.people.map(\.name) == Array(Roster.defaultNames.prefix(5)))
        }
    }

    @Test func aRefusedTextIsReported() async throws {
        try await withPlayground(people: 2) { playground in
            let circle = try await playground.formCircle(members: playground.people)
            let (peter, tooLong) = (playground.people[0], String(repeating: "a", count: 5000))
            #expect(try await playground.send("Fits", as: peter, in: circle))
            #expect(try await !playground.send(tooLong, as: peter, in: circle))
            await playground.setOnline(false, for: peter)
            #expect(try await playground.send("Offline", as: peter, in: circle))
        }
    }

    @Test func anEmptyMessageSaysWhy() async throws {
        try await withPlayground(people: 2) { playground in
            let circle = try await playground.formCircle(members: playground.people)
            let chat = try #require(circle.chat(of: playground.people[0]))
            try await playground.send("", as: chat.person, in: circle)
            #expect(chat.problem?.german == "Die Nachricht ist leer.")
            #expect(chat.messages.isEmpty)
        }
    }
}
