import Observation
import PlaygroundKit
import SwiftUI

/// What the window shows of the playground, and the actions of its buttons
/// and menus.
@MainActor @Observable
final class Desk {
    enum Layout { case grid, tabs }

    enum Focus: Hashable {
        case chat(Person.ID)
        case log
    }

    /// The chosen message, as a line of the log or as a place in a Circle. The
    /// line of a message that was just sent arrives a moment later.
    enum Followed: Equatable {
        case line(LogLine.ID)
        case message(circleID: String, sequence: UInt64)
    }

    struct DraftKey: Hashable {
        let circleID: String
        let personID: Person.ID
    }

    /// The playground of the person at the screen.
    private let own = Playground()
    private(set) var scenario: ScenarioRun?
    private(set) var isPreparingScenario = false
    /// The Circle to go back to after a scenario with its own server.
    private var circleBefore: PlaygroundCircle.ID?

    /// The one that the window shows.
    var playground: Playground { scenario?.playground ?? own }
    var layout = Layout.grid
    var showsNames = true
    var circleID: PlaygroundCircle.ID?
    /// The person in front when the chats are tabs.
    var personID: Person.ID?
    var followed: Followed?
    /// What stands in the message fields. It outlives a change of tab, layout
    /// or Circle.
    var drafts: [DraftKey: String] = [:]
    var isChoosingMembers = false
    /// Where the keyboard should go. The window clears it.
    var focus: Focus?
    var alert: Phrase?

    var circle: PlaygroundCircle? { playground.circles.first { $0.id == circleID } }

    var followedLine: LogLine? {
        switch followed {
        case nil: nil
        case let .line(id): playground.server.log.entries.last { $0.id == id }.map(playground.line)
        case let .message(circleID, sequence): playground.line(storing: sequence, in: circleID)
        }
    }

    /// An error that belongs to no single window ends in an alert.
    func run(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await work() } catch { alert = .explaining(error) }
        }
    }

    func start() async {
        do { try await own.start() } catch { alert = .explaining(error) }
    }

    /// Stops the server and deletes all data.
    func stop() async throws {
        try await scenario?.end()
        try await own.stop()
    }

    func use(_ language: Language) {
        own.language = language
        scenario?.playground.language = language
    }

    // MARK: Scenarios

    func begin(_ scenario: Scenario) {
        guard !isPreparingScenario, self.scenario?.isBusy != true else { return }
        isPreparingScenario = true
        run {
            defer { self.isPreparingScenario = false }
            try await self.endRunningScenario()
            let next = try await self.own.prepare(scenario)
            self.circleBefore = self.circleID
            self.scenario = next
            if scenario.needsOwnServer { (self.circleID, self.followed) = (nil, nil) }
            await self.step(next)
        }
    }

    func nextStep() {
        guard let scenario else { return }
        Task { await step(scenario) }
    }

    func endScenario() { run { try await self.endRunningScenario() } }

    private func step(_ scenario: ScenarioRun) async {
        await scenario.next()
        if let circle = scenario.circle { circleID = circle.id }
        if let message = scenario.message { followed = .message(circleID: message.circleID, sequence: message.sequence) }
    }

    private func endRunningScenario() async throws {
        guard let scenario else { return }
        self.scenario = nil
        if scenario.scenario.needsOwnServer { (circleID, followed) = (circleBefore, nil) }
        try await scenario.end()
    }

    func setPeople(_ count: Int) { run { try await self.playground.setPeople(count: count) } }

    func formCircle(name: String, members: [Person]) {
        run { try await self.playground.formCircle(name: name.isEmpty ? nil : name, members: members) }
    }

    func resume(_ circle: PlaygroundCircle) { run { try await self.playground.resumeForming(circle) } }

    func selectNextCircle() {
        guard let index = playground.circles.firstIndex(where: { $0.id == circleID }) else { return }
        circleID = playground.circles[(index + 1) % playground.circles.count].id
    }

    func write(as person: Person) {
        personID = person.id
        focus = .chat(person.id)
    }

    func online(_ person: Person) -> Binding<Bool> {
        Binding(get: { person.isOnline }, set: { online in Task { await self.playground.setOnline(online, for: person) } })
    }

    /// Sends, then follows the message into the log.
    func send(_ text: String, as person: Person, in circle: PlaygroundCircle) {
        run {
            try await self.playground.send(text, as: person, in: circle)
            self.followLastMessage(of: person, in: circle, text: text)
        }
    }

    func sendAgain(_ message: ChatLine, as person: Person, in circle: PlaygroundCircle) {
        run {
            try await self.playground.sendAgain(message.id, as: person, in: circle)
            self.followLastMessage(of: person, in: circle, text: message.text)
        }
    }

    private func followLastMessage(of person: Person, in circle: PlaygroundCircle, text: String) {
        guard let chat = circle.chat(of: person),
              let sequence = chat.lines.last(where: { $0.isOwn && $0.text == text })?.sequence else { return }
        followed = .message(circleID: chat.circleID, sequence: sequence)
    }
}
