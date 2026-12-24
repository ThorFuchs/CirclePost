import Foundation
import Observation

/// A guided tour through one property of a Circle. Each step does something
/// with the real server and the real people, then says in one sentence what
/// happened.
public enum Scenario: String, CaseIterable, Identifiable, Sendable {
    case formCircle, chat, severalCircles, offlineAndBack, sendAtTheSameTime, restartServer, messagesExpire, changeKey, leaveCircle

    public var id: Self { self }

    public var title: Phrase {
        switch self {
        case .formCircle: Phrase("Form a Circle", de: "Einen Circle bilden")
        case .chat: Phrase("Chat", de: "Chatten")
        case .severalCircles: Phrase("Several Circles", de: "Mehrere Circles")
        case .offlineAndBack: Phrase("Offline and back", de: "Offline und zurück")
        case .sendAtTheSameTime: Phrase("Send at the same time", de: "Gleichzeitig senden")
        case .restartServer: Phrase("Restart the server", de: "Den Server neu starten")
        case .messagesExpire: Phrase("Messages expire", de: "Nachrichten laufen ab")
        case .changeKey: Phrase("Change a key", de: "Einen Schlüssel wechseln")
        case .leaveCircle: Phrase("Leave a Circle", de: "Einen Circle verlassen")
        }
    }

    /// A jump of the clock cannot be undone. This scenario therefore gets a
    /// server of its own, and the Circles of the playground stay as they are.
    public var needsOwnServer: Bool { self == .messagesExpire }
}

/// One scenario while it runs. `next` does one step at a time.
@MainActor @Observable
public final class ScenarioRun: Identifiable {
    /// Does something and returns the sentence about it.
    typealias Step = @MainActor (ScenarioRun) async throws -> Phrase

    public let scenario: Scenario
    /// How many steps are done.
    public private(set) var done = 0
    public private(set) var isBusy = false
    /// What the last step did.
    public private(set) var sentence: Phrase?
    /// The last step failed. `next` tries it again.
    public private(set) var problem: Phrase?
    /// The Circle to look at, and the message to follow into the log.
    public private(set) var circle: PlaygroundCircle?
    public private(set) var message: (circleID: String, sequence: UInt64)?

    /// Where the scenario happens: the playground itself, or one of its own.
    public let playground: Playground
    private let isOwnPlayground: Bool
    private let steps: [Step]
    /// Peter, Paul and Mary, unless somebody has changed the names.
    private var cast: [Person] = []

    fileprivate init(_ scenario: Scenario, in playground: Playground, isOwn: Bool) {
        self.scenario = scenario
        self.playground = playground
        isOwnPlayground = isOwn
        steps = Self.steps(of: scenario)
    }

    public var count: Int { steps.count }
    public var isFinished: Bool { done == steps.count }

    public func next() async {
        guard !isBusy, !isFinished else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if cast.isEmpty { cast = try await playground.scenarioCast() }
            sentence = try await steps[done](self)
            problem = nil
            done += 1
        } catch {
            problem = .explaining(error)
        }
    }

    /// Leaves the app usable, also in the middle of a scenario: everybody is
    /// online again, and a Circle that was never finished goes away. A
    /// playground of its own goes away as a whole.
    public func end() async throws {
        if isOwnPlayground { return try await playground.stop() }
        for person in cast where !person.isOnline { await playground.setOnline(true, for: person) }
        if let circle { playground.forget(circle) }
    }

    // MARK: What the steps use

    private var peter: Person { cast[0] }
    private var paul: Person { cast[1] }
    private var mary: Person { cast[2] }

    private func current() throws -> PlaygroundCircle {
        guard let circle else { throw PlaygroundError.unexpectedOutcome }
        return circle
    }

    private func chat(_ person: Person) throws -> PersonChat {
        guard let chat = try current().chat(of: person) else { throw PlaygroundError.circleNotActive }
        return chat
    }

    /// Sends and expects that the server has the message afterwards.
    @discardableResult
    private func send(_ text: Phrase, as person: Person) async throws -> UInt64 {
        let circle = try current(), chat = try chat(person)
        let text = text.text(playground.language)
        let id: ChatLine.ID?
        if let waiting = chat.lines.last(where: { $0.canBeSentAgain && $0.text == text }) {
            // Left over from a first try of this step.
            id = waiting.id
            try await playground.sendAgain(waiting.id, as: person, in: circle)
        } else {
            let before = Set(chat.lines.map(\.id))
            try await playground.send(text, as: person, in: circle)
            id = chat.lines.first { $0.isOwn && !before.contains($0.id) }?.id
        }
        guard let sequence = chat.lines.first(where: { $0.id == id })?.sequence else { throw PlaygroundError.unexpectedOutcome }
        message = (chat.circleID, sequence)
        return sequence
    }

    private func expect(_ condition: Bool) throws { if !condition { throw PlaygroundError.unexpectedOutcome } }

    /// The first step of most scenarios.
    private static func form(_ name: Phrase) -> Step {
        { run in
            run.circle = try await run.playground.formCircle(name: name.text(run.playground.language), members: run.cast)
            let names = run.cast.map(\.name)
            return Phrase("\(names[0]), \(names[1]) and \(names[2]) form a Circle.", de: "\(names[0]), \(names[1]) und \(names[2]) bilden einen Circle.")
        }
    }

    // MARK: The scenarios

    private static func steps(of scenario: Scenario) -> [Step] {
        switch scenario {
        case .formCircle: formCircle
        case .chat: chat
        case .severalCircles: severalCircles
        case .offlineAndBack: offlineAndBack
        case .sendAtTheSameTime: sendAtTheSameTime
        case .restartServer: restartServer
        case .messagesExpire: messagesExpire
        case .changeKey: changeKey
        case .leaveCircle: leaveCircle
        }
    }

    private static let formCircle: [Step] = [
        { run in
            run.circle = try await run.playground.startCircle(name: run.playground.language("First Circle", de: "Erster Circle"), members: run.cast)
            return Phrase("\(run.peter.name) starts a Circle for three people. The server knows nothing about it yet.",
                          de: "\(run.peter.name) beginnt einen Circle für drei Personen. Der Server weiß davon noch nichts.")
        },
        { run in
            for person in [run.paul, run.mary] { try await run.playground.invite(person, to: run.current()) }
            return Phrase("\(run.paul.name) and \(run.mary.name) receive an invitation and agree. It goes from hand to hand and not over the server.",
                          de: "\(run.paul.name) und \(run.mary.name) erhalten eine Einladung und stimmen zu. Sie geht von Hand zu Hand und nicht über den Server.")
        },
        { run in
            try await run.playground.finalize(run.current())
            return Phrase("The three make their common keys. Still no request to the server.",
                          de: "Die drei erzeugen ihre gemeinsamen Schlüssel. Noch immer gab es keine Anfrage an den Server.")
        },
        { run in
            try await run.current().confirmTooEarly()
            return Phrase("\(run.paul.name) and \(run.mary.name) confirm too early. The server does not know the Circle yet and refuses them with 401.",
                          de: "\(run.paul.name) und \(run.mary.name) bestätigen zu früh. Der Server kennt den Circle noch nicht und lehnt mit 401 ab.")
        },
        { run in
            try await run.playground.activate(run.current())
            return Phrase("\(run.peter.name) creates the Circle at the server, everybody confirms, and the Circle is active.",
                          de: "\(run.peter.name) legt den Circle beim Server an, alle bestätigen, und der Circle ist aktiv.")
        },
    ]

    private static let chat: [Step] = [
        form(Phrase("Band", de: "Band")),
        { run in
            try await run.send(Phrase("Rehearsal on Friday at 7?", de: "Probe am Freitag um 7?"), as: run.peter)
            let bytes = run.peter.network.appends.last?.payload.count ?? 0
            return Phrase("\(run.peter.name) writes. The server receives \(bytes) encrypted bytes and no text.",
                          de: "\(run.peter.name) schreibt. Der Server erhält \(bytes) verschlüsselte Bytes und keinen Text.")
        },
        { run in
            try await run.send(Phrase("Works for me.", de: "Passt mir."), as: run.paul)
            let lines = try run.cast.map { try run.chat($0).lines.map(\.text) }
            try run.expect(Set(lines).count == 1)
            return Phrase("\(run.paul.name) answers. Everybody reads the same text, because only the members have the keys.",
                          de: "\(run.paul.name) antwortet. Alle lesen denselben Text, denn nur die Mitglieder haben die Schlüssel.")
        },
    ]

    private static let severalCircles: [Step] = [
        form(Phrase("Family", de: "Familie")),
        { run in
            try await run.send(Phrase("Who cooks today?", de: "Wer kocht heute?"), as: run.peter)
            return Phrase("\(run.peter.name) writes in the first Circle.", de: "\(run.peter.name) schreibt im ersten Circle.")
        },
        { run in
            run.circle = try await run.playground.formCircle(name: run.playground.language("Surprise party", de: "Überraschungsfest"),
                                                             members: [run.peter, run.mary])
            return Phrase("\(run.peter.name) and \(run.mary.name) form a second Circle without \(run.paul.name). The members of a Circle never change.",
                          de: "\(run.peter.name) und \(run.mary.name) bilden einen zweiten Circle ohne \(run.paul.name). Die Mitglieder eines Circles bleiben immer gleich.")
        },
        { run in
            try await run.send(Phrase("Not a word to anybody!", de: "Kein Wort zu niemandem!"), as: run.peter)
            let ids = run.playground.circles(of: run.peter).suffix(2).compactMap { $0.memberID(of: run.peter)?.prefix(4) }
            try run.expect(Set(ids).count == 2)
            return Phrase("\(run.peter.name) is \(ids[0])… in one Circle and \(ids[1])… in the other. The IDs do not show the server that it is one person.",
                          de: "\(run.peter.name) ist \(ids[0])… im einen Circle und \(ids[1])… im anderen. Die IDs verraten dem Server nicht, dass es eine Person ist.")
        },
    ]

    private static let offlineAndBack: [Step] = [
        form(Phrase("Hiking", de: "Wandern")),
        { run in
            await run.playground.setOnline(false, for: run.mary)
            try await run.send(Phrase("We meet at 9.", de: "Wir treffen uns um 9."), as: run.peter)
            return Phrase("\(run.mary.name) is offline while \(run.peter.name) writes. The server keeps the message.",
                          de: "\(run.mary.name) ist offline, während \(run.peter.name) schreibt. Der Server bewahrt die Nachricht auf.")
        },
        { run in
            try await run.playground.send(run.playground.language("I’ll be a bit late.", de: "Ich komme etwas später."), as: run.mary, in: run.current())
            try run.expect(run.chat(run.mary).lines.last?.state == .notSent)
            return Phrase("\(run.mary.name) writes without a connection. The message stays on the device as “not sent”.",
                          de: "\(run.mary.name) schreibt ohne Verbindung. Die Nachricht bleibt auf dem eigenen Gerät als „nicht gesendet“.")
        },
        { run in
            await run.playground.setOnline(true, for: run.mary)
            try run.expect(run.chat(run.mary).lines.count == 2 && run.chat(run.mary).problem == nil)
            return Phrase("\(run.mary.name) is back and gets the missed message. The unsent one is not sent by itself.",
                          de: "\(run.mary.name) ist zurück und erhält die verpasste Nachricht. Die nicht gesendete geht nicht von selbst hinaus.")
        },
        { run in
            let chat = try run.chat(run.mary)
            guard let waiting = chat.lines.last(where: \.canBeSentAgain) else { throw PlaygroundError.unexpectedOutcome }
            try await run.playground.sendAgain(waiting.id, as: run.mary, in: run.current())
            guard let sequence = chat.lines.first(where: { $0.id == waiting.id })?.sequence else { throw PlaygroundError.unexpectedOutcome }
            run.message = (chat.circleID, sequence)
            return Phrase("\(run.mary.name) sends it again, and now everybody has it.", de: "\(run.mary.name) sendet sie erneut, und jetzt haben sie alle.")
        },
    ]

    private static let sendAtTheSameTime: [Step] = [
        form(Phrase("Quiz", de: "Quiz")),
        { run in
            let circle = try run.current(), playground = run.playground
            let texts = [Phrase("Rome!", de: "Rom!"), Phrase("Paris!", de: "Paris!"), Phrase("Vienna!", de: "Wien!")]
            await withTaskGroup(of: Void.self) { group in
                for (person, text) in zip(run.cast, texts) {
                    guard let chat = circle.chat(of: person) else { continue }
                    group.addTask { await chat.send(text.text(playground.language)) }
                }
            }
            for person in run.cast { await circle.chat(of: person)?.refresh() }
            try run.expect(run.chat(run.peter).lines.filter { $0.state == .stored }.count == 3)
            return Phrase("All three write at the same moment. The server takes one message after the other and refuses who came too late; the SDK tries again.",
                          de: "Alle drei schreiben im selben Moment. Der Server nimmt eine Nachricht nach der anderen und lehnt ab, wer zu spät kam; das SDK versucht es erneut.")
        },
        { run in
            let orders = try run.cast.map { try run.chat($0).lines.map(\.text) }
            try run.expect(Set(orders).count == 1)
            return Phrase("The server has decided the order: \(orders[0].joined(separator: " ")) Everybody sees the same.",
                          de: "Der Server hat die Reihenfolge entschieden: \(orders[0].joined(separator: " ")) Alle sehen dieselbe.")
        },
    ]

    private static let restartServer: [Step] = [
        form(Phrase("Book club", de: "Lesekreis")),
        { run in
            try await run.send(Phrase("Chapter 3 until Monday.", de: "Kapitel 3 bis Montag."), as: run.peter)
            return Phrase("\(run.peter.name) writes, and the server stores the message.", de: "\(run.peter.name) schreibt, und der Server speichert die Nachricht.")
        },
        { run in
            try await run.playground.restartServer()
            return Phrase("The server closes its database and opens it again, as after a restart.",
                          de: "Der Server schließt seine Datenbank und öffnet sie wieder, wie nach einem Neustart.")
        },
        { run in
            let sequence = try await run.send(Phrase("I’m almost done.", de: "Bin fast fertig."), as: run.paul)
            return Phrase("\(run.paul.name) goes on writing. The message gets number \(sequence), so nothing was lost.",
                          de: "\(run.paul.name) schreibt weiter. Die Nachricht bekommt die Nummer \(sequence), es ging also nichts verloren.")
        },
    ]

    private static let messagesExpire: [Step] = [
        form(Phrase("Travel group", de: "Reisegruppe")),
        { run in
            await run.playground.setOnline(false, for: run.mary)
            try await run.send(Phrase("The train leaves at 8.", de: "Der Zug fährt um 8."), as: run.peter)
            return Phrase("\(run.mary.name) goes offline and misses a message.", de: "\(run.mary.name) geht offline und verpasst eine Nachricht.")
        },
        { run in
            let retention = try await run.playground.retention(askedBy: run.peter)
            try await run.playground.advanceClock(by: retention + 60)
            return Phrase("The clock of the server and of all people jumps \(retention / 86_400) days ahead. The server keeps no message longer than that.",
                          de: "Die Uhr des Servers und aller Personen springt \(retention / 86_400) Tage vor. Länger bewahrt der Server keine Nachricht auf.")
        },
        { run in
            try await run.send(Phrase("How was the trip?", de: "Wie war die Reise?"), as: run.paul)
            return Phrase("\(run.paul.name) writes. For those who were there the chat goes on, and the old message stays on their devices.",
                          de: "\(run.paul.name) schreibt. Für alle, die da waren, geht der Chat weiter, und die alte Nachricht bleibt auf ihren Geräten.")
        },
        { run in
            await run.playground.setOnline(true, for: run.mary)
            try run.expect(!run.chat(run.mary).canWrite)
            return Phrase("\(run.mary.name) comes back too late. The missed message is deleted, and the device says so instead of hiding the gap.",
                          de: "\(run.mary.name) kommt zu spät zurück. Die verpasste Nachricht ist gelöscht, und das Gerät sagt das, statt die Lücke zu verbergen.")
        },
        { run in
            try await run.playground.leave(run.current(), as: run.peter)
            try run.expect(run.chat(run.paul).state?.closed == true && run.chat(run.mary).state?.closed == false)
            return Phrase("\(run.peter.name) leaves and closes the Circle. \(run.paul.name) sees that, but \(run.mary.name) is stuck at the gap and does not.",
                          de: "\(run.peter.name) geht und schließt damit den Circle. \(run.paul.name) sieht das, aber \(run.mary.name) steckt an der Lücke fest und sieht es nicht.")
        },
    ]

    private static let changeKey: [Step] = [
        form(Phrase("Choir", de: "Chor")),
        { run in
            try await run.send(Phrase("Page 12, please.", de: "Bitte Seite 12."), as: run.paul)
            return Phrase("\(run.paul.name) writes. The request is signed with a key that the server knows.",
                          de: "\(run.paul.name) schreibt. Die Anfrage ist mit einem Schlüssel signiert, den der Server kennt.")
        },
        { run in
            try await run.playground.changeKey(of: run.paul, in: run.current())
            try run.expect(run.chat(run.paul).problem == nil)
            return Phrase("\(run.paul.name) registers a new key with the old one and confirms it with the new one. From now on the server refuses the old key.",
                          de: "\(run.paul.name) meldet mit dem alten Schlüssel einen neuen an und bestätigt ihn mit dem neuen. Ab jetzt lehnt der Server den alten ab.")
        },
        { run in
            try await run.send(Phrase("And page 14.", de: "Und Seite 14."), as: run.paul)
            return Phrase("\(run.paul.name) goes on writing with the new key, as the same member.",
                          de: "\(run.paul.name) schreibt mit dem neuen Schlüssel weiter, als dasselbe Mitglied.")
        },
    ]

    private static let leaveCircle: [Step] = [
        form(Phrase("Project", de: "Projekt")),
        { run in
            try await run.send(Phrase("That was the last task.", de: "Das war die letzte Aufgabe."), as: run.peter)
            return Phrase("\(run.peter.name) writes a last message.", de: "\(run.peter.name) schreibt eine letzte Nachricht.")
        },
        { run in
            try await run.playground.leave(run.current(), as: run.paul)
            for person in run.cast { try run.expect(run.chat(person).state?.closed == true) }
            return Phrase("\(run.paul.name) leaves. The Circle is closed for everybody, because its members never change.",
                          de: "\(run.paul.name) geht. Der Circle ist für alle geschlossen, denn seine Mitglieder ändern sich nie.")
        },
        { run in
            run.circle = try await run.playground.formCircle(name: run.playground.language("Project 2", de: "Projekt 2"), members: [run.peter, run.mary])
            return Phrase("\(run.peter.name) and \(run.mary.name) go on in a new Circle. The old messages stay readable for everybody who had them.",
                          de: "\(run.peter.name) und \(run.mary.name) machen in einem neuen Circle weiter. Die alten Nachrichten bleiben lesbar für alle, die sie hatten.")
        },
    ]
}

extension Playground {
    /// Prepares a scenario; `next` of the run starts it.
    public func prepare(_ scenario: Scenario) async throws -> ScenarioRun {
        ScenarioRun(scenario, in: scenario.needsOwnServer ? try await startedTwin() : self, isOwn: scenario.needsOwnServer)
    }

    /// Three people, all online.
    fileprivate func scenarioCast() async throws -> [Person] {
        if people.count < 3 { try await setPeople(count: 3) }
        let cast = Array(people.prefix(3))
        for person in cast where !person.isOnline { await setOnline(true, for: person) }
        return cast
    }
}
