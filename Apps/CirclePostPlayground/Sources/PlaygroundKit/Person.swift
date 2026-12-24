import CircleChatKit
import CirclePost
import Foundation
import Observation

/// One person of the playground, with keys, a database and a network of their
/// own, as on a device of their own.
@MainActor @Observable
public final class Person: Identifiable {
    public nonisolated let id: Int
    /// A label on this computer. The server never receives it.
    public internal(set) var name: String
    public private(set) var isOnline = true
    public nonisolated let device: ChatDevice
    public nonisolated let network: PersonNetwork
    private nonisolated let clock: SharedClock
    private nonisolated let keys = InMemoryAuthorizationKeyStore()

    init(id: Int, name: String, directory: URL, network: PersonNetwork, clock: SharedClock) throws {
        self.id = id
        self.name = name
        self.network = network
        self.clock = clock
        device = try ChatDevice(
            directory: directory, keys: keys,
            makeClient: { CirclePostClient(origin: try DeliveryOrigin($0), transport: network, clock: { clock.now }) },
            clock: { UInt64(clock.now) })
    }

    /// Asks the server what it offers, as any client may.
    func capabilities(of origin: String) async throws -> Capabilities {
        try await CirclePostClient(origin: try DeliveryOrigin(origin), transport: network, clock: { [clock] in clock.now }).capabilities()
    }

    /// The key that signs the requests of this person in this Circle.
    func key(in circle: PlaygroundCircle) throws -> AuthorizationKey? {
        guard let formationID = circle.formationID else { return nil }
        return try keys.load(formationID: try FormationID(formationID), slot: .active)
    }

    func setOnline(_ online: Bool) {
        network.isOnline = online
        isOnline = online
    }
}
