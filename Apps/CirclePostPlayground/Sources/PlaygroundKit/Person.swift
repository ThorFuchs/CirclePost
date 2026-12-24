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

    init(id: Int, name: String, directory: URL, network: PersonNetwork) throws {
        self.id = id
        self.name = name
        self.network = network
        device = try ChatDevice(
            directory: directory, keys: InMemoryAuthorizationKeyStore(),
            makeClient: { CirclePostClient(origin: try DeliveryOrigin($0), transport: network) })
    }

    func setOnline(_ online: Bool) {
        network.isOnline = online
        isOnline = online
    }
}
