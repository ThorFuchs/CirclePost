import Foundation
import Testing
@testable import PlaygroundKit

@Suite(.timeLimit(.minutes(2))) @MainActor
struct ScenarioTests {
    /// Every scenario runs to its end, checks its own outcome and leaves an
    /// app in which people can form a Circle and chat.
    @Test(arguments: Scenario.allCases)
    func runsToTheEnd(scenario: Scenario) async throws {
        try await withPlayground(people: 2) { playground in
            playground.language = .german
            try playground.rename(playground.people[0], to: "Petra")
            let run = try await playground.prepare(scenario)
            for step in 1...run.count {
                await run.next()
                #expect(run.problem == nil, "step \(step) of \(scenario)")
                try #require(run.done == step)
                #expect(run.sentence?.german.isEmpty == false)
                // The message to follow is in the log.
                if let message = run.message {
                    _ = try await run.playground.settledLog()
                    let line = try #require(run.playground.line(storing: message.sequence, in: message.circleID))
                    #expect(run.playground.trace(line) != nil)
                }
                if let request = run.request {
                    _ = try await run.playground.settledLog()
                    let line = try #require(run.playground.line(of: request), "step \(step) of \(scenario)")
                    // Only the confirmation before the Circle exists is no problem.
                    #expect(line.isTooEarly == (request.isRefused && request.operation == "activate"))
                }
            }
            #expect(run.isFinished)
            #expect(run.circle?.members.first?.name == "Petra")
            try await check(scenario, run, run.playground)
            try await run.end()

            #expect(playground.people.filter { !$0.isOnline }.isEmpty)
            #expect(playground.clockOffset == 0)
            if playground.people.count < 3 { try await playground.setPeople(count: 3) }
            let circle = try await playground.formCircle(name: "After", members: playground.people)
            try await playground.send("Still works", as: playground.people[2], in: circle)
            #expect(circle.chat(of: playground.people[0])?.lines.map(\.text) == ["Still works"])
        }
    }

    /// What the server's log must show beyond the checks inside a scenario.
    private func check(_ scenario: Scenario, _ run: ScenarioRun, _ playground: Playground) async throws {
        let log = try await playground.settledLog()
        let operations = log.compactMap(\.entry.event.operation)
        switch scenario {
        case .formCircle:
            #expect(log.filter { $0.status == 401 && $0.entry.event.operation == "activate" }.count >= 2)
        case .chat:
            #expect(run.sentence?.english.contains("finds no message") == true)
        case .lostAnswer:
            #expect(log.filter { $0.entry.event.operation == "append" }.map(\.status) == [200, 201])
        case .sendAtTheSameTime:
            #expect(log.filter { $0.status == 201 && $0.entry.event.operation == "append" }.count == 3)
        case .strangerAsks:
            let refused = log.filter(\.isRefused).prefix(3)
            #expect(Set(refused.map { "\($0.status) \($0.code ?? "")" }).count == 1)
            #expect(refused.first?.circle.known == nil)
            #expect(refused.dropFirst().allSatisfy { $0.circle.known === run.circle })
        case .changeKey:
            #expect(operations.contains("rotation-register") && operations.contains("rotation-confirm"))
            #expect(log.filter { $0.entry.event.operation == "fetch" && $0.isRefused }.count == 1)
        case .leaveCircle:
            #expect(operations.filter { $0 == "leave" }.count == 1)
            #expect(playground.circles.first?.isClosed == true)
        case .messagesExpire:
            #expect(log.contains { $0.code?.hasSuffix("cursor_expired") == true })
            let mary = try #require(run.circle?.chat(of: playground.people[2]))
            #expect(mary.notice?.english.contains("away too long") == true)
            #expect(playground.clockOffset > 86_400)
            await #expect(throws: PlaygroundError.clockIsAhead) { try await playground.formCircle(members: playground.people) }
        default: break
        }
    }

    /// The person at the screen may use the app at any time.
    @Test(arguments: Scenario.allCases.filter { $0 != .formCircle })
    func writingMeanwhileDoesNotDisturb(scenario: Scenario) async throws {
        try await withPlayground(people: 3) { playground in
            let run = try await playground.prepare(scenario)
            for step in 1...run.count {
                await run.next()
                #expect(run.problem == nil, "step \(step) of \(scenario)")
                try #require(run.done == step)
                if let circle = run.circle, !circle.isClosed {
                    for person in circle.members { try await run.playground.send("From \(person.name)", as: person, in: circle) }
                }
            }
            try await run.end()
        }
    }

    @Test func aSecondRunGetsAnotherName() async throws {
        try await withPlayground(people: 3) { playground in
            for _ in 1...2 {
                let run = try await playground.prepare(.chat)
                await run.next()
                try await run.end()
            }
            #expect(playground.circles.map(\.name) == ["Band", "Band 2"])
        }
    }

    @Test func everyScenarioIsInOneGroup() {
        #expect(Scenario.Group.allCases.flatMap(\.scenarios) == Scenario.allCases)
        #expect(sequence(first: .formCircle, next: \Scenario.next).map(\.self) == Scenario.allCases)
    }

    @Test func endingEarlyCleansUp() async throws {
        try await withPlayground(people: 3) { playground in
            let forming = try await playground.prepare(.formCircle)
            await forming.next()
            await forming.next()
            #expect(playground.circles.count == 1)
            try await forming.end()
            #expect(playground.circles.isEmpty)

            let offline = try await playground.prepare(.offlineAndBack)
            await offline.next()
            await offline.next()
            #expect(!playground.people[2].isOnline)
            try await offline.end()
            #expect(playground.people[2].isOnline)
            #expect(playground.circles.first?.chat(of: playground.people[2])?.lines.count == 1)
        }
    }

    @Test func aFailedStepCanBeRepeated() async throws {
        try await withPlayground(people: 3) { playground in
            let run = try await playground.prepare(.chat)
            await run.next()
            await playground.setOnline(false, for: playground.people[0])
            await run.next()
            #expect(run.done == 1)
            #expect(run.problem != nil)
            // The next try switches everybody on again.
            await run.next()
            #expect(playground.people[0].isOnline)
            while run.problem == nil, !run.isFinished { await run.next() }
            #expect(run.isFinished)
            #expect(run.problem == nil)
            // The message that failed first was sent again, not doubled.
            #expect(run.circle?.chat(of: playground.people[0])?.lines.count == 2)
        }
    }
}
