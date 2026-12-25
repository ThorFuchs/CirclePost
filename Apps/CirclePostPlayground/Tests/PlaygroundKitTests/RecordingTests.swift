import Foundation
import Testing
@testable import PlaygroundKit

/// Writes what every scenario says and what the server logs meanwhile. The
/// start page of CirclePost shows it as the tour of this app, so that nobody
/// types it by hand. Scripts/record-scenarios.sh runs it.
private let output = ProcessInfo.processInfo.environment["CIRCLEPOST_RECORDING"]

@Suite(.serialized, .timeLimit(.minutes(5)), .enabled(if: output != nil)) @MainActor
struct RecordingTests {
    private struct Recording: Encodable {
        var scenarios: [Tour] = []
    }

    private struct Tour: Encodable {
        let id: String
        let group: String
        let title: String
        var steps: [Step] = []
    }

    private struct Step: Encodable {
        let sentence: String
        var message: Message?
        var requests: [Request] = []
    }

    /// The message that the app follows into the log.
    private struct Message: Encodable, Equatable {
        let from: String
        let text: String
        let bytes: Int
        /// The last bytes that the server received. The first ones are the
        /// open frame of the message, which is the same within a Circle.
        let end: String
    }

    /// Equal requests of one step count together.
    private struct Request: Encodable {
        let member: String
        let request: String
        let status: Int
        let code: String?
        var times = 1
    }

    @Test func recordsEveryScenario() async throws {
        var recording = Recording()
        for scenario in Scenario.allCases {
            try await withPlayground(people: 3) { playground in
                playground.language = .english
                let run = try await playground.prepare(scenario)
                var tour = Tour(id: scenario.rawValue, group: scenario.group.title.english, title: scenario.title.english)
                var seen = Set<Int>(), followed: Message?
                for _ in 1...run.count {
                    await run.next()
                    try #require(run.problem == nil)
                    var step = Step(sentence: try #require(run.sentence).english)
                    for line in try await run.playground.settledLog().reversed() where seen.insert(line.id).inserted {
                        // The app asks for new messages all the time.
                        if line.entry.event.operation == "fetch", !line.isRefused { continue }
                        let request = Request(member: line.person.known?.name ?? "Unknown", request: line.operation.english, status: line.status, code: line.code)
                        if let same = step.requests.firstIndex(where: {
                            $0.member == request.member && $0.request == request.request && $0.status == request.status && $0.code == request.code
                        }) { step.requests[same].times += 1 } else { step.requests.append(request) }
                    }
                    if let message = run.message, let line = run.playground.line(storing: message.sequence, in: message.circleID),
                       let trace = run.playground.trace(line) {
                        let new = Message(from: trace.sender.name, text: trace.text, bytes: trace.bytes.count,
                                          end: trace.bytes.suffix(16).map { String(format: "%02x", $0) }.joined(separator: " "))
                        if new != followed { step.message = new }
                        followed = new
                    }
                    tour.steps.append(step)
                }
                recording.scenarios.append(tour)
                try await run.end()
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(recording).write(to: URL(fileURLWithPath: try #require(output)))
    }
}
