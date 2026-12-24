import CircleChatKit
import Foundation
import Synchronization

/// Carries the invitations and the envelopes of a formation from one person to
/// the others inside the app. This replaces a camera and a radio link, and
/// nothing else: the SDK makes and checks every envelope, and none of them
/// passes the server.
@MainActor
final class HandOver {
    /// One formation at a time, so that each delivers its own envelopes.
    let turn = Turn()
    private let queue = Queue()

    private final class Queue: Sendable {
        private let waiting = Mutex<[(from: Int, envelope: Data)]>([])
        func put(_ envelopes: [Data], from person: Int) { waiting.withLock { $0 += envelopes.map { (person, $0) } } }
        func next() -> (from: Int, envelope: Data)? { waiting.withLock { $0.isEmpty ? nil : $0.removeFirst() } }
        func clear() { waiting.withLock { $0 = [] } }
    }

    func connect(_ person: Person) async {
        let id = person.id
        await person.device.hub.connect { [queue] in queue.put($0, from: id) }
    }

    /// Forgets what a failed formation left behind.
    func clear() { queue.clear() }

    /// Delivers until nothing waits any more. An envelope does not say for
    /// whom it is, so everybody else gets it and the SDK tells whose it was.
    func deliver(among members: [Person]) async throws {
        while let (sender, envelope) = queue.next() {
            var arrived = false
            for member in members where member.id != sender {
                switch await member.device.hub.receive(envelope) {
                case .accepted, .duplicate, .deferred: arrived = true
                case .notForThisDevice: continue
                case let .rejected(reason): throw PlaygroundError.handOverFailed(person: member.name, reason: reason)
                case .conflict, .code: throw PlaygroundError.handOverFailed(person: member.name, reason: "unexpected envelope")
                }
                if arrived { break }
            }
            if !arrived {
                let name = members.first { $0.id == sender }?.name ?? "?"
                throw PlaygroundError.handOverFailed(person: name, reason: "no recipient")
            }
        }
    }
}

/// Lets one caller at a time through, in the order of asking.
@MainActor
final class Turn {
    private var isTaken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func run<T>(_ work: @MainActor () async throws -> T) async rethrows -> T {
        if isTaken { await withCheckedContinuation { waiting.append($0) } } else { isTaken = true }
        defer { if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() } }
        return try await work()
    }
}
