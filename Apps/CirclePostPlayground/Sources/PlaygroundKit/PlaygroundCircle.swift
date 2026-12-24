import CircleChatKit
import CirclePost
import Foundation
import Observation

/// One Circle of the playground. Its name exists only here; the server knows
/// the random IDs.
@MainActor @Observable
public final class PlaygroundCircle: Identifiable {
    public enum Stage: Equatable, Sendable {
        /// Invitations go from hand to hand; the server knows nothing yet.
        case inviting
        /// Everybody confirms the Circle at the server.
        case activating
        case active
        /// Activation did not finish; `Playground.resumeForming` goes on.
        case interrupted(Phrase)
    }

    /// A type of its own: people have plain numbers, and the sidebar shows both
    /// in one list, where equal IDs would be one selection.
    public struct ID: Hashable, Sendable { let number: Int }

    public nonisolated let id: ID
    public internal(set) var name: String
    /// Fixed for the life of the Circle. The first one invited the others.
    public let members: [Person]
    public private(set) var stage = Stage.inviting
    /// Chosen by the inviting person's SDK.
    public private(set) var formationID: String?
    /// Assigned by the server.
    public private(set) var circleID: String?
    /// One per member once the Circle is active, in the order of `members`.
    public private(set) var chats: [PersonChat] = []
    /// The people behind the member IDs, as their own SDKs report them.
    private var people: [String: Person] = [:]

    init(id: Int, name: String, members: [Person]) {
        self.id = ID(number: id)
        self.name = name
        self.members = members
    }

    /// Who has this member ID in this Circle.
    public func person(memberID: String) -> Person? { people[memberID] }
    /// Whether somebody here has seen that the Circle is closed.
    public var isClosed: Bool { chats.contains { $0.state?.closed == true } }
    public func memberID(of person: Person) -> String? { people.first { $0.value === person }?.key }
    public func chat(of person: Person) -> PersonChat? { chats.first { $0.person === person } }

    // MARK: Forming, step by step

    private var creator: Person { members[0] }

    /// The first member starts the Circle on their own device.
    func create(origin: String) async throws {
        let record = try await creator.device.createCircle(
            ownLabel: creator.name, otherLabels: members.dropFirst().map(\.name), deliveryOrigin: origin)
        formationID = record.formationID
        people[record.memberID] = creator
    }

    /// Hands one invitation over and lets the invited person agree.
    func invite(_ person: Person, over handOver: HandOver) async throws {
        guard let formationID, let index = members.firstIndex(where: { $0 === person }), index > 0 else {
            throw PlaygroundError.circleNotActive
        }
        // The slots of the others stand in the order of `otherLabels`.
        let slots = try await creator.device.status(formationID).slots.filter { !$0.own }
        let invitation = try await creator.device.hub.pairingQR(formationID: formationID, slotID: slots[index - 1].slotId)
        let (record, answer) = try await person.device.scanInvitation(invitation)
        people[record.memberID] = person
        try await creator.device.hub.scanResponse(formationID: formationID, qrText: answer)
        try await handOver.deliver(among: members)
        // Reading the status stores the origin in the record of the invited
        // person (ThorFuchs/CirclePost-SDK#29).
        _ = try await person.device.status(formationID)
        try await person.device.hub.consent(formationID: formationID)
        try await handOver.deliver(among: members)
    }

    /// Everybody has agreed: the group keys are made and handed over.
    func finalize(over handOver: HandOver) async throws {
        guard let formationID else { throw PlaygroundError.circleNotActive }
        try await creator.device.hub.finalize(formationID: formationID)
        try await handOver.deliver(among: members)
        stage = .activating
    }

    /// The invited people ask once, before the inviting person has created the
    /// Circle at the server. The server refuses them, and their SDKs ask again
    /// later.
    func confirmTooEarly() async throws {
        guard let formationID else { throw PlaygroundError.circleNotActive }
        for member in members.dropFirst() { _ = try await member.device.activate(formationID, maxWait: 0) }
    }

    /// Everybody confirms the Circle at the server and waits for the others.
    func activate(within patience: Duration) async throws {
        guard let formationID else { throw PlaygroundError.circleNotActive }
        stage = .activating
        do {
            let devices = members.map(\.device)
            try await withThrowingTaskGroup(of: Bool.self) { group in
                for device in devices {
                    group.addTask {
                        if case let .stopped(reason) = try await device.activateUntilSettled(formationID, poll: 1) {
                            throw PlaygroundError.formationStopped(reason)
                        }
                        return true
                    }
                }
                group.addTask {
                    try await Task.sleep(for: patience)
                    return false
                }
                defer { group.cancelAll() }
                for _ in devices where try await group.next() == false { throw PlaygroundError.activationTookTooLong }
            }
            var chats: [PersonChat] = []
            for member in members { chats.append(PersonChat(person: member, chat: try await member.device.chat(formationID))) }
            circleID = chats[0].circleID
            self.chats = chats
            stage = .active
        } catch {
            // The server may have assigned the ID already; the log shows it.
            circleID = try? await creator.device.status(formationID).circleId
            stage = .interrupted(.explaining(error))
            throw error
        }
    }
}
