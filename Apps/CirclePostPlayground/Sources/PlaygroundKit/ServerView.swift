import CircleMonitorKit
import Foundation

/// An ID in a log line of the server and what the app knows about it.
public enum Named<Known> {
    /// The server did not learn an ID from this request.
    case none
    /// Nobody in the app has this ID.
    case unknown(id: String)
    case known(id: String, Known)

    public var id: String? {
        switch self {
        case .none: nil
        case let .unknown(id), let .known(id, _): id
        }
    }

    public var known: Known? { if case let .known(_, value) = self { value } else { nil } }
}

/// One line of the server's log. `entry` is all the server knows; `circle` and
/// `person` are added by the app.
public struct LogLine: Identifiable {
    public let entry: ActivityEntry
    public let circle: Named<PlaygroundCircle>
    public let person: Named<Person>
    public var id: Int { entry.id }

    public var time: Date { Date(timeIntervalSince1970: TimeInterval(entry.event.time)) }
    public var operation: Phrase { .operation(entry.event.operation) }
    public var status: Int { entry.event.status }
    public var isRefused: Bool { entry.isDenied }
    /// Somebody confirmed a Circle before it was created. That happens with
    /// every new Circle and is no problem: they ask again.
    public var isTooEarly: Bool { entry.event.operation == "activate" && code?.hasSuffix("authentication_failed") == true }
    /// Somebody fetched, and the server answered. Most lines are like that, and
    /// they change nothing.
    public var isRoutine: Bool { entry.event.operation == "fetch" && !isRefused }
    /// The place of a message in the log of its Circle.
    public var sequence: UInt64? { entry.event.sequence }
    public var payloadBytes: Int? { entry.event.payloadBytes }
    /// The error code of the protocol.
    public var code: String? { entry.event.problemCode }
    public var explanation: Phrase { .outcome(status: status, code: code, operation: entry.event.operation) }
}

/// One stored message from both sides.
public struct MessageTrace {
    public let sender: Person
    /// What the sender wrote. The server never had it.
    public let text: String
    /// What the sender's SDK sent to the server.
    public let bytes: Data
}

extension Playground {
    /// The server's log, newest first, with the names of the app.
    public var log: [LogLine] { server.log.entries().map(line) }

    public func line(_ entry: ActivityEntry) -> LogLine {
        let event = entry.event
        // Before the server has assigned a CircleID, a request names the
        // formation it belongs to.
        let circle: Named<PlaygroundCircle> = if let id = event.circleID ?? event.formationID {
            circles.first { $0.circleID == id || $0.formationID == (event.formationID ?? id) }.map { .known(id: id, $0) } ?? .unknown(id: id)
        } else { .none }
        // A member ID counts only inside its Circle.
        let person: Named<Person> = if let id = event.memberID {
            circle.known?.person(memberID: id).map { .known(id: id, $0) } ?? .unknown(id: id)
        } else { .none }
        return LogLine(entry: entry, circle: circle, person: person)
    }

    /// Follows a stored append in the log back to its sender.
    public func trace(_ line: LogLine) -> MessageTrace? {
        guard line.entry.event.operation == "append", let sequence = line.sequence,
              let circle = line.circle.known, let person = line.person.known,
              let sent = person.network.appends.last(where: { $0.circleID == circle.circleID && $0.sequence == sequence }),
              let message = circle.chat(of: person)?.messages.first(where: { $0.own && $0.sequence == sequence })
        else { return nil }
        return MessageTrace(sender: person, text: message.text, bytes: sent.payload)
    }
}
