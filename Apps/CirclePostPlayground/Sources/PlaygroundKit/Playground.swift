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

    /// The language of the messages and Circle names in scenarios.
    public var language = Language.english
    /// How long everybody may take to confirm a new Circle.
    var patience = Duration.seconds(60)
    private let directory: URL
    private let handOver = HandOver()
    /// One change of the number of people at a time.
    private let counting = Turn()
    private let clock = SharedClock()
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
        try await startServer()
        try await setPeople(count: count)
    }

    private func startServer() async throws {
        await server.start()
        guard let session = server.phase.session else {
            if case let .failed(reason) = server.phase { throw PlaygroundError.serverDidNotStart(reason) }
            throw PlaygroundError.serverDidNotStart("\(server.phase)")
        }
        guard let port = session.listen.split(separator: ":").last.flatMap({ UInt16($0) }) else {
            throw PlaygroundError.serverDidNotStart(session.listen)
        }
        self.port = port
    }

    /// Another playground with its own server and empty data, for people of
    /// the same names.
    func startedTwin() async throws -> Playground {
        let twin = Playground()
        twin.language = language
        do {
            try await twin.startServer()
            for person in people { try await twin.addPerson(name: person.name) }
        } catch {
            try? await twin.stop()
            throw error
        }
        return twin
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
        let count = Roster.clamp(count)
        try await counting.run {
            while people.count > count {
                let last = people[people.count - 1]
                if let circle = circles.first(where: { $0.members.contains { $0 === last } }) {
                    throw PlaygroundError.stillInCircle(person: last.name, circle: circle.name)
                }
                people.removeLast()
            }
            while people.count < count {
                try await addPerson(name: Roster.freeName(preferred: people.count, taken: people.map(\.name)))
            }
        }
    }

    private func addPerson(name: String) async throws {
        guard let port, let transport = URLSessionTransport(loopbackPort: port) else {
            throw PlaygroundError.serverDidNotStart("\(server.phase)")
        }
        let person = try Person(id: people.count, name: name, directory: directory.appendingPathComponent("person-\(UUID().uuidString)"),
                                network: PersonNetwork(server: transport), clock: clock)
        await handOver.connect(person)
        people.append(person)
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
        let circle = try await startCircle(name: name, members: members)
        for member in members.dropFirst() { try await invite(member, to: circle) }
        try await finalize(circle)
        try await activate(circle)
        return circle
    }

    // The steps of `formCircle`, for the scenarios.

    func startCircle(name: String?, members: [Person]) async throws -> PlaygroundCircle {
        guard Roster.sizes.contains(members.count), Set(members.map(\.id)).count == members.count else { throw PlaygroundError.circleSize }
        let offline = members.filter { !$0.isOnline }
        guard offline.isEmpty else { throw PlaygroundError.offline(offline.map(\.name)) }
        guard clockOffset == 0 else { throw PlaygroundError.clockIsAhead }
        guard let origin = server.phase.session?.origin else { throw PlaygroundError.serverDidNotStart("\(server.phase)") }
        let circle = PlaygroundCircle(id: nextCircle, name: freeCircleName(try name.map(Roster.checked) ?? members.map(\.name).joined(separator: ", ")), members: members)
        nextCircle += 1
        circles.append(circle)
        try await handingOver(circle) { try await circle.create(origin: origin) }
        return circle
    }

    func invite(_ person: Person, to circle: PlaygroundCircle) async throws {
        try await handingOver(circle) { try await circle.invite(person, over: self.handOver) }
    }

    func finalize(_ circle: PlaygroundCircle) async throws {
        try await handingOver(circle) { try await circle.finalize(over: self.handOver) }
    }

    func activate(_ circle: PlaygroundCircle) async throws {
        try await circle.activate(within: patience)
        await refresh(circle.chats)
    }

    /// One hand-over at a time. If it fails, the Circle goes away: the server
    /// has never heard of it, so nothing is left to show.
    private func handingOver(_ circle: PlaygroundCircle, _ work: @MainActor () async throws -> Void) async throws {
        try await handOver.turn.run {
            do { try await work() } catch {
                handOver.clear()
                forget(circle)
                throw error
            }
        }
    }

    /// Takes away a Circle that the server has never heard of.
    func forget(_ circle: PlaygroundCircle) {
        if circle.stage == .inviting { circles.removeAll { $0 === circle } }
    }

    /// Goes on with a Circle whose activation was interrupted.
    public func resumeForming(_ circle: PlaygroundCircle) async throws {
        guard case .interrupted = circle.stage else { return }
        try await activate(circle)
    }

    public func rename(_ circle: PlaygroundCircle, to name: String) throws { circle.name = try Roster.checked(name) }

    /// `base`, with a number if a Circle has this name already.
    private func freeCircleName(_ base: String) -> String {
        var name = base
        var number = 2
        while circles.contains(where: { $0.name == name }) {
            name = "\(base) \(number)"
            number += 1
        }
        return name
    }

    // MARK: Messages

    /// Sends as `person`; then everybody who is online fetches. Returns whether
    /// the chat has the message now, sent or not.
    @discardableResult
    public func send(_ text: String, as person: Person, in circle: PlaygroundCircle) async throws -> Bool {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        let isKept = await chat.send(text)
        await refreshOthers(of: person, in: circle)
        return isKept
    }

    public func sendAgain(_ messageID: String, as person: Person, in circle: PlaygroundCircle) async throws {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        await chat.sendAgain(messageID)
        await refreshOthers(of: person, in: circle)
    }

    public func changeKey(of person: Person, in circle: PlaygroundCircle) async throws {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        await chat.changeKey()
    }

    /// `person` leaves, and everybody who is online learns that the Circle is
    /// closed.
    public func leave(_ circle: PlaygroundCircle, as person: Person) async throws {
        guard let chat = circle.chat(of: person) else { throw PlaygroundError.circleNotActive }
        await chat.leave()
        await refreshOthers(of: person, in: circle)
    }

    /// Everybody in the Circle who is online fetches.
    func refresh(_ circle: PlaygroundCircle) async { await refresh(circle.chats.filter(\.person.isOnline)) }

    // MARK: Server and clock

    /// Everything that the server has written to its files.
    func serverFiles() throws -> Data {
        guard let path = server.settings.directory else { return Data() }
        return try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: path), includingPropertiesForKeys: nil)
            .reduce(into: Data()) { $0 += try Data(contentsOf: $1) }
    }

    /// Asks for the messages of a Circle with this member ID and key, as any
    /// program on this computer could. Returns how the server refused it, or
    /// `nil` if it answered.
    func refusal(of circleID: String, askedAs memberID: String, with key: AuthorizationKey) async throws -> Refusal? {
        guard let port, let transport = URLSessionTransport(loopbackPort: port), let origin = server.phase.session?.origin else {
            throw PlaygroundError.serverDidNotStart("\(server.phase)")
        }
        let client = CirclePostClient(origin: try DeliveryOrigin(origin), transport: transport, clock: { [clock] in clock.now })
        do {
            _ = try await client.fetch(try CircleID(circleID), after: 0, as: MemberCredential(memberID: try MemberID(memberID), key: key))
            return nil
        } catch let CirclePostError.problem(problem, _) {
            return Refusal(status: problem.status, code: problem.code)
        }
    }

    /// Closes and opens the database of the server, as when it starts again.
    public func restartServer() async throws {
        // The overview may read the database in the moment it is closed. That
        // error looks like one of the restart (ThorFuchs/CirclePost-Server#16),
        // so only one that comes back counts.
        for _ in 1...3 {
            server.lastError = nil
            await server.restartStore()
            if server.lastError == nil { return }
        }
        if let error = server.lastError { throw PlaygroundError.serverFailed(error) }
    }

    /// How far the clock of the playground is ahead, in seconds.
    public var clockOffset: Int64 { server.clockOffset }

    /// Moves the server and all people forward together. There is no way back,
    /// and no new Circle after it (`PlaygroundError.clockIsAhead`).
    public func advanceClock(by seconds: Int64) async throws {
        server.lastError = nil
        await server.advanceClock(by: seconds)
        if let error = server.lastError { throw PlaygroundError.serverFailed(error) }
        clock.set(offset: server.clockOffset)
    }

    /// How long the server keeps a message, in seconds. `person` asks it.
    func retention(askedBy person: Person) async throws -> Int64 {
        guard let origin = server.phase.session?.origin else { throw PlaygroundError.serverDidNotStart("\(server.phase)") }
        return Int64(try await person.capabilities(of: origin).pinnedOffer.retentionSeconds)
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

/// What a refused request learns from the server.
struct Refusal: Equatable, Sendable {
    let status: Int
    let code: String
}
