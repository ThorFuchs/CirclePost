import CirclePost
import Foundation
import Synchronization

/// One append as its sender handed it to the network: the encrypted bytes,
/// and what the server answered.
public struct SentAppend: Sendable, Equatable {
    public let circleID: String
    public let payload: Data
    /// `nil` when no answer arrived.
    public let status: Int?
    /// The place in the log of the Circle, from the receipt of the server.
    public let sequence: UInt64?
}

/// The network of one person: the SDK's own transport to the local server,
/// with a switch in front of it and a record of every append behind it. It
/// changes nothing in a request or an answer.
public final class PersonNetwork: CirclePostTransport {
    static let offlineReason = "playground: offline"
    /// Most appends kept, the newest ones.
    static let capacity = 5000

    private struct State {
        var isOnline = true
        var appends: [SentAppend] = []
        var dropsNextAppendAnswer = false
    }

    private let server: any CirclePostTransport
    private let state = Mutex(State())

    init(server: any CirclePostTransport) { self.server = server }

    /// While offline, a request fails before it leaves. One that is already on
    /// its way is still answered.
    public var isOnline: Bool {
        get { state.withLock { $0.isOnline } }
        set { state.withLock { $0.isOnline = newValue } }
    }

    /// Oldest first.
    public var appends: [SentAppend] { state.withLock { $0.appends } }

    public func send(_ request: SignedRequest, responseLimit: Int) async throws -> HTTPResponse {
        guard isOnline else { throw TransportError.network(Self.offlineReason) }
        guard let circleID = Self.appendCircle(request), let payload = request.body else {
            return try await server.send(request, responseLimit: responseLimit)
        }
        do {
            let response = try await server.send(request, responseLimit: responseLimit)
            if loseAnswer() { throw TransportError.network("the answer was lost") }
            record(SentAppend(circleID: circleID, payload: payload, status: response.status, sequence: Self.sequence(response)))
            return response
        } catch {
            record(SentAppend(circleID: circleID, payload: payload, status: nil, sequence: nil))
            throw error
        }
    }

    /// The connection breaks after the next append has left: the server gets
    /// it, the sender no answer.
    func dropNextAppendAnswer() { state.withLock { $0.dropsNextAppendAnswer = true } }

    private func loseAnswer() -> Bool {
        state.withLock { defer { $0.dropsNextAppendAnswer = false }; return $0.dropsNextAppendAnswer }
    }

    private func record(_ append: SentAppend) {
        state.withLock {
            $0.appends.append(append)
            if $0.appends.count > Self.capacity { $0.appends.removeFirst() }
        }
    }

    /// The CircleID of `POST /v1/circles/{circleID}/messages`, else `nil`.
    private static func appendCircle(_ request: SignedRequest) -> String? {
        guard request.method == "POST", let path = URLComponents(string: request.targetURI)?.path else { return nil }
        let parts = path.split(separator: "/")
        guard parts.count == 4, parts[0] == "v1", parts[1] == "circles", parts[3] == "messages" else { return nil }
        return String(parts[2])
    }

    private static func sequence(_ response: HTTPResponse) -> UInt64? {
        guard response.status == 200 || response.status == 201,
              let receipt = try? JSONDecoder().decode([String: Lenient].self, from: response.body) else { return nil }
        return receipt["sequence"]?.text.flatMap { UInt64($0) }
    }

    /// The receipt has one member that is not a string; it is not needed here.
    private struct Lenient: Decodable {
        let text: String?
        init(from decoder: any Decoder) throws { text = try? decoder.singleValueContainer().decode(String.self) }
    }
}
