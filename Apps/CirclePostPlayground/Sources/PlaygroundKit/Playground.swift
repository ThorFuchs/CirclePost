import CircleMonitorKit
import CirclePost
import Foundation
import Observation

/// The local server and the people who use it, in one process. They talk over
/// HTTP on the loopback interface, and everything lies in one temporary
/// directory that `stop` deletes.
@MainActor @Observable
public final class Playground {
    public let server: MonitorModel
    public private(set) var people: [Person] = []
    public private(set) var circles: [PlaygroundCircle] = []

    /// How long everybody may take to confirm a new Circle.
    var patience = Duration.seconds(60)
    private let directory: URL
    private let handOver = HandOver()
    private var port: UInt16?
    private var nextCircle = 1

    public init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("circlepost-playground-\(UUID().uuidString)")
        var settings = MonitorSettings()
        // Any free port, so that Circle Monitor can run next to it.
        settings.port = 0
        settings.directory = directory.appendingPathComponent("server").path
        server = MonitorModel(settings: settings)
    }

    public func start(people count: Int = 4) async throws {
        await server.start()
        guard let session = server.phase.session else {
            if case let .failed(reason) = server.phase { throw PlaygroundError.serverDidNotStart(reason) }
            throw PlaygroundError.serverDidNotStart("\(server.phase)")
        }
        guard let port = session.listen.split(separator: ":").last.flatMap({ UInt16($0) }) else {
            throw PlaygroundError.serverDidNotStart(session.listen)
        }
        self.port = port
        try await setPeople(count: count)
    }

    /// Stops the server and deletes all data.
    public func stop() async throws {
        circles = []
        people = []
        await server.stop()
        if FileManager.default.fileExists(atPath: directory.path) { try FileManager.default.removeItem(at: directory) }
    }

    // MARK: People

    /// Adds people with preset names or takes the last ones away. Somebody who
    /// is in a Circle stays, because the members of a Circle are fixed.
    public func setPeople(count: Int) async throws {
        guard let port else { throw PlaygroundError.serverDidNotStart("\(server.phase)") }
        let count = Roster.clamp(count)
        while people.count > count {
            let last = people[people.count - 1]
            if let circle = circles.first(where: { $0.members.contains { $0 === last } }) {
                throw PlaygroundError.stillInCircle(person: last.name, circle: circle.name)
            }
            people.removeLast()
        }
        while people.count < count {
            guard let transport = URLSessionTransport(loopbackPort: port) else { throw PlaygroundError.serverDidNotStart("port \(port)") }
            let id = people.count
            let name = Roster.freeName(preferred: id, taken: people.map(\.name))
            let person = try Person(id: id, name: name, directory: directory.appendingPathComponent("person-\(UUID().uuidString)"),
                                    network: PersonNetwork(server: transport))
            await handOver.connect(person)
            people.append(person)
        }
    }

    /// Changes the name everywhere in the app. A Circle that exists already
    /// keeps the old name inside its invitation; the server has neither.
    public func rename(_ person: Person, to name: String) throws {
        let name = try Roster.checked(name)
        if people.contains(where: { $0 !== person && $0.name.lowercased() == name.lowercased() }) {
            throw PlaygroundError.nameTaken(name)
        }
        person.name = name
    }

    /// The switch in a chat window. Back online, the person fetches at once.
    public func setOnline(_ online: Bool, for person: Person) async {
        person.setOnline(online)
        if online { await refresh(circles.flatMap(\.chats).filter { $0.person === person }) }
    }

    public func circles(of person: Person) -> [PlaygroundCircle] {
        circles.filter { $0.members.contains { $0 === person } }
    }

    // MARK: Circles

    /// Forms a new Circle; the first member invites the others. The same
    /// people may have any number of Circles.
    @discardableResult
    public func formCircle(name: String? = nil, members: [Person]) async throws -> PlaygroundCircle {
        guard Roster.sizes.contains(members.count), Set(members.map(\.id)).count == members.count else { throw PlaygroundError.circleSize }
        let offline = members.filter { !$0.isOnline }
        guard offline.isEmpty else { throw PlaygroundError.offline(offline.map(\.name)) }
        guard let origin = server.phase.session?.origin else { throw PlaygroundError.serverDidNotStart("\(server.phase)") }
        let circle = PlaygroundCircle(id: nextCircle, name: try name.map(Roster.checked) ?? freeCircleName(members), members: members)
        nextCircle += 1
        circles.append(circle)
        do {
            try await handOver.turn.run {
                do {
                    try await circle.create(origin: origin)
                    for member in members.dropFirst() { try await circle.invite(member, over: handOver) }
                    try await circle.finalize(over: handOver)
                } catch {
                    handOver.clear()
                    throw error
                }
            }
        } catch {
            // The server has never heard of it, so nothing is left to show.
            circles.removeAll { $0 === circle }
            throw error
        }
        try await circle.activate(within: patience)
        await refresh(circle.chats)
        return circle
    }

    /// Goes on with a Circle whose activation was interrupted.
    public func resumeForming(_ circle: PlaygroundCircle) async throws {
        guard case .interrupted = circle.stage else { return }
        try await circle.activate(within: patience)
        await refresh(circle.chats)
    }

    public func rename(_ circle: PlaygroundCircle, to name: String) throws { circle.name = try Roster.checked(name) }

    private func freeCircleName(_ members: [Person]) -> String {
        let base = members.map(\.name).joined(separator: ", ")
        var name = base
        var number = 2
        while circles.contains(where: { $0.name == name }) {
            name = "\(base) \(number)"
            number += 1
        }
        return name
    }

    // MARK: Messages

    /// Sends as `person`; then everybody who is online fetches.
    public func send(_ text: String, as person: Person, in circle: PlaygroundCircle) async throws {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        await chat.send(text)
        await refreshOthers(of: person, in: circle)
    }

    public func sendAgain(_ messageID: String, as person: Person, in circle: PlaygroundCircle) async throws {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        await chat.sendAgain(messageID)
        await refreshOthers(of: person, in: circle)
    }

    private func refreshOthers(of person: Person, in circle: PlaygroundCircle) async {
        guard person.isOnline else { return }
        await refresh(circle.chats.filter { $0.person !== person && $0.person.isOnline })
    }

    private func refresh(_ chats: [PersonChat]) async {
        await withTaskGroup(of: Void.self) { group in
            for chat in chats { group.addTask { await chat.refresh() } }
        }
    }
}
