import CirclePost
import Foundation
import Observation

/// A guided tour through one property of a Circle. Each step does something
/// with the real server and the real people, then says in one sentence what
/// happened.
public enum Scenario: String, CaseIterable, Identifiable, Sendable {
    case formCircle, chat, severalCircles
    case offlineAndBack, lostAnswer, sendAtTheSameTime, restartServer, messagesExpire
    case strangerAsks, changeKey, leaveCircle

    /// The three parts of the list.
    public enum Group: CaseIterable, Identifiable, Sendable {
        case basics, disruptions, access

        public var id: Self { self }

        public var title: Phrase {
            switch self {
            case .basics: Phrase("How a Circle works", de: "So funktioniert ein Circle")
            case .disruptions: Phrase("When something goes wrong", de: "Wenn etwas dazwischenkommt")
            case .access: Phrase("Who may do what", de: "Wer darf was")
            }
        }

        public var scenarios: [Scenario] { Scenario.allCases.filter { $0.group == self } }
    }

    public var group: Group {
        switch self {
        case .formCircle, .chat, .severalCircles: .basics
        case .offlineAndBack, .lostAnswer, .sendAtTheSameTime, .restartServer, .messagesExpire: .disruptions
        case .strangerAsks, .changeKey, .leaveCircle: .access
        }
    }

    /// The one after this in the list.
    public var next: Scenario? { Self.allCases.firstIndex(of: self).flatMap { Self.allCases.dropFirst($0 + 1).first } }

    public var id: Self { self }

    public var title: Phrase {
        switch self {
        case .formCircle: Phrase("Form a Circle", de: "Einen Circle bilden")
        case .chat: Phrase("Chat", de: "Chatten")
        case .severalCircles: Phrase("Several Circles", de: "Mehrere Circles")
        case .offlineAndBack: Phrase("Offline and back", de: "Offline und zurück")
        case .lostAnswer: Phrase("An answer gets lost", de: "Eine Antwort geht verloren")
        case .strangerAsks: Phrase("A stranger asks", de: "Jemand Fremdes fragt an")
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
    public private(set) var message: (circleID: String, sequence: UInt64)? { didSet { if message != nil { request = nil } } }
    /// Instead of a message: another request that is worth a look.
    public private(set) var request: RequestInLog? { didSet { if request != nil { message = nil } } }

    /// Where the scenario happens: the playground itself, or one of its own.
    public let playground: Playground
    private let isOwnPlayground: Bool
    private let steps: [Step]
    /// Peter, Paul and Mary, unless somebody has changed the names.
    private var cast: [Person] = []
    /// A Circle whose activation was interrupted, for the next try.
    private var unfinished: PlaygroundCircle?
    private var firstCircle: PlaygroundCircle?
    private var oldKey: AuthorizationKey?
    private let stranger = (id: MemberID.random(), key: AuthorizationKey.generate())
    /// What the server told the stranger.
    private var refusal: Refusal?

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
            // Somebody may have been switched off meanwhile.
            if problem != nil { for person in cast where !person.isOnline { await playground.setOnline(true, for: person) } }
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

    /// The own message with this text. Whoever sits at the screen may write in
    /// the same Circle, so no step counts messages.
    private func line(_ text: Phrase, of person: Person) throws -> ChatLine? {
        let texts = [text.english, text.german]
        return try chat(person).lines.last { $0.isOwn && texts.contains($0.text) }
    }

    /// Sends and expects that the server has the message afterwards. A message
    /// that is there from a first try of the step is not doubled.
    @discardableResult
    private func send(_ text: Phrase, as person: Person) async throws -> UInt64 {
        let circle = try current()
        switch try line(text, of: person) {
        case let waiting? where waiting.canBeSentAgain: try await playground.sendAgain(waiting.id, as: person, in: circle)
        case .some: await playground.refresh(circle)
        case nil: try await playground.send(text.text(playground.language), as: person, in: circle)
        }
        guard let sequence = try line(text, of: person)?.sequence else { throw PlaygroundError.unexpectedOutcome }
        message = (try chat(person).circleID, sequence)
        return sequence
    }

    /// Forms a Circle, or goes on with the one of a first try.
    private func form(_ name: Phrase, _ members: [Person]) async throws -> PlaygroundCircle {
        if let unfinished, case .interrupted = unfinished.stage {
            try await playground.resumeForming(unfinished)
            return unfinished
        }
        let circle = try await playground.startCircle(name: name.text(playground.language), members: members)
        unfinished = circle
        for member in members.dropFirst() { try await playground.invite(member, to: circle) }
        try await playground.finalize(circle)
        try await playground.activate(circle)
        return circle
    }

    /// The texts that the server has, as each of the three sees them.
    private func storedTexts() throws -> [[String]] { try cast.map { try chat($0).lines.filter { $0.sequence != nil }.map(\.text) } }

    /// The Circle closes for good, so a first try may have done it already.
    private func leave(as person: Person) async throws {
        if try chat(person).state?.closed != true { try await playground.leave(current(), as: person) }
        await playground.refresh(try current())
    }

    /// Points to the newest request of this kind in the current Circle.
    private func show(_ operation: String, isRefused: Bool = false) throws {
        let circle = try current()
        // The server has not given the Circle an ID before it is created.
        guard let circleID = circle.circleID ?? circle.formationID else { throw PlaygroundError.unexpectedOutcome }
        request = RequestInLog(operation, in: circleID, isRefused: isRefused)
    }

    private func expect(_ condition: Bool) throws { if !condition { throw PlaygroundError.unexpectedOutcome } }

    /// The first step of most scenarios.
    private static func form(_ name: Phrase) -> Step {
        { run in
            run.circle = try await run.form(name, run.cast)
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
        case .lostAnswer: lostAnswer
        case .strangerAsks: strangerAsks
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
            try run.show("activate", isRefused: true)
            return Phrase("\(run.paul.name) and \(run.mary.name) confirm too early. The server does not know the Circle yet and refuses them with 401.",
                          de: "\(run.paul.name) und \(run.mary.name) bestätigen zu früh. Der Server kennt den Circle noch nicht und lehnt mit 401 ab.")
        },
        { run in
            try await run.playground.activate(run.current())
            try run.show("activate")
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
            try run.expect(Set(run.storedTexts()).count == 1)
            return Phrase("\(run.paul.name) answers. Everybody reads the same text, because only the members have the keys.",
                          de: "\(run.paul.name) antwortet. Alle lesen denselben Text, denn nur die Mitglieder haben die Schlüssel.")
        },
        { run in
            let files = try run.playground.serverFiles(), circle = try run.current()
            let secrets = try run.storedTexts().joined() + run.cast.map(\.name) + [circle.name]
            try run.expect(secrets.allSatisfy { files.range(of: Data($0.utf8)) == nil })
            // The search does find what the server has.
            try run.expect(files.range(of: Data((circle.circleID ?? "?").utf8)) != nil)
            let size = files.count / 1024
            return Phrase("A search through all files of the server, \(size) kB, finds no message and no name. It does find the random ID of the Circle.",
                          de: "Eine Suche in allen Dateien des Servers, \(size) kB, findet keine Nachricht und keinen Namen. Die zufällige ID des Circles findet sie.")
        },
    ]

    private static let severalCircles: [Step] = [
        form(Phrase("Family", de: "Familie")),
        { run in
            try await run.send(Phrase("Who cooks today?", de: "Wer kocht heute?"), as: run.peter)
            return Phrase("\(run.peter.name) writes in the first Circle.", de: "\(run.peter.name) schreibt im ersten Circle.")
        },
        { run in
            if run.firstCircle == nil { run.firstCircle = run.circle }
            run.circle = try await run.form(Phrase("Surprise party", de: "Überraschungsfest"), [run.peter, run.mary])
            return Phrase("\(run.peter.name) and \(run.mary.name) form a second Circle without \(run.paul.name). The members of a Circle never change.",
                          de: "\(run.peter.name) und \(run.mary.name) bilden einen zweiten Circle ohne \(run.paul.name). Die Mitglieder eines Circles bleiben immer gleich.")
        },
        { run in
            try await run.send(Phrase("Not a word to anybody!", de: "Zu niemandem ein Wort!"), as: run.peter)
            let ids = [run.firstCircle, run.circle].compactMap { $0?.memberID(of: run.peter)?.prefix(4) }
            try run.expect(Set(ids).count == 2)
            return Phrase("\(run.peter.name) is \(ids[0])… in one Circle and \(ids[1])… in the other. The IDs do not show the server that it is one person.",
                          de: "\(run.peter.name) ist \(ids[0])… im einen Circle und \(ids[1])… im anderen. Die IDs verraten dem Server nicht, dass es eine Person ist.")
        },
    ]

    private static let late = Phrase("I’ll be a bit late.", de: "Ich komme etwas später.")

    private static let offlineAndBack: [Step] = [
        form(Phrase("Hiking", de: "Wandern")),
        { run in
            await run.playground.setOnline(false, for: run.mary)
            try await run.send(Phrase("We meet at 9.", de: "Wir treffen uns um 9."), as: run.peter)
            return Phrase("\(run.mary.name) is offline while \(run.peter.name) writes. The server keeps the message.",
                          de: "\(run.mary.name) ist offline, während \(run.peter.name) schreibt. Der Server bewahrt die Nachricht auf.")
        },
        { run in
            await run.playground.setOnline(false, for: run.mary)
            if try run.line(late, of: run.mary) == nil {
                try await run.playground.send(late.text(run.playground.language), as: run.mary, in: run.current())
            }
            try run.expect(run.line(late, of: run.mary)?.state == .notSent)
            return Phrase("\(run.mary.name) writes without a connection. The message stays on the device as “not sent”.",
                          de: "\(run.mary.name) schreibt ohne Verbindung. Die Nachricht bleibt auf dem eigenen Gerät als „nicht gesendet“.")
        },
        { run in
            await run.playground.setOnline(true, for: run.mary)
            let missed = run.message?.sequence
            try run.expect(run.chat(run.mary).lines.contains { $0.sequence == missed } && run.line(late, of: run.mary)?.state == .notSent)
            return Phrase("\(run.mary.name) is back and gets the missed message. The unsent one is not sent by itself.",
                          de: "\(run.mary.name) ist zurück und erhält die verpasste Nachricht. Die nicht gesendete geht nicht von selbst hinaus.")
        },
        { run in
            try await run.send(late, as: run.mary)
            return Phrase("\(run.mary.name) sends it again, and now everybody has it.", de: "\(run.mary.name) sendet sie erneut, und jetzt haben sie alle.")
        },
    ]

    private static let platform = Phrase("Platform 4!", de: "Gleis 4!")

    private static let lostAnswer: [Step] = [
        form(Phrase("On the train", de: "Im Zug")),
        { run in
            if try run.line(platform, of: run.peter) == nil {
                run.peter.network.dropNextAppendAnswer()
                try await run.playground.send(platform.text(run.playground.language), as: run.peter, in: run.current())
            }
            try run.expect(run.line(platform, of: run.peter)?.state == .unresolved)
            try run.expect(run.storedTexts()[1].contains(run.line(platform, of: run.peter)?.text ?? "?"))
            try run.show("append")
            return Phrase("\(run.peter.name) writes, and the connection breaks before the answer. \(run.paul.name) has the message already, but \(run.peter.name) cannot know that.",
                          de: "\(run.peter.name) schreibt, und die Verbindung bricht vor der Antwort ab. \(run.paul.name) hat die Nachricht schon, aber \(run.peter.name) kann das nicht wissen.")
        },
        { run in
            try await run.send(platform, as: run.peter)
            let circleID = try run.current().circleID
            try run.expect(run.peter.network.appends.contains { $0.circleID == circleID && $0.status == 200 })
            let text = try run.line(platform, of: run.peter)?.text
            try run.expect(run.storedTexts()[1].filter { $0 == text }.count == 1)
            try run.show("append")
            return Phrase("\(run.peter.name)’s SDK sends the same bytes again. The server recognizes them and answers with the first receipt, so the message is there only once.",
                          de: "Das SDK von \(run.peter.name) schickt dieselben Bytes noch einmal. Der Server erkennt sie und antwortet mit der ersten Quittung, deshalb gibt es die Nachricht nur einmal.")
        },
    ]

    private static let answers = [Phrase("Rome!", de: "Rom!"), Phrase("Paris!", de: "Paris!"), Phrase("Vienna!", de: "Wien!")]

    private static let sendAtTheSameTime: [Step] = [
        form(Phrase("Quiz", de: "Quiz")),
        { run in
            let circle = try run.current(), playground = run.playground
            try await withThrowingTaskGroup(of: Void.self) { group in
                for (person, text) in zip(run.cast, answers) where try run.line(text, of: person) == nil {
                    let chat = try run.chat(person)
                    group.addTask { await chat.send(text.text(playground.language)) }
                }
                try await group.waitForAll()
            }
            // Who was overtaken every time, or repeats this step.
            for (person, text) in zip(run.cast, answers) { try await run.send(text, as: person) }
            let refused = run.cast.flatMap(\.network.appends).filter { $0.circleID == circle.circleID && $0.status == 409 }.count
            guard refused > 0 else {
                return Phrase("All three write at the same moment. This time the server got the messages one after the other and refused none.",
                              de: "Alle drei schreiben im selben Moment. Diesmal kamen die Nachrichten nacheinander beim Server an, und er hat keine abgelehnt.")
            }
            try run.show("append", isRefused: true)
            return Phrase("All three write at the same moment. The server takes one message after the other. \(refused) times one came too late and was refused, and the SDK tried again.",
                          de: "Alle drei schreiben im selben Moment. Der Server nimmt eine Nachricht nach der anderen. \(refused)-mal kam eine zu spät und wurde abgelehnt, und das SDK hat es erneut versucht.")
        },
        { run in
            let texts = answers.flatMap { [$0.english, $0.german] }
            let orders = try run.storedTexts().map { $0.filter(texts.contains) }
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
            try run.show("fetch", isRefused: true)
            return Phrase("\(run.mary.name) comes back too late. The missed message is deleted, and the device says so instead of hiding the gap.",
                          de: "\(run.mary.name) kommt zu spät zurück. Die verpasste Nachricht ist gelöscht, und das Gerät sagt das, statt die Lücke zu verbergen.")
        },
        { run in
            try await run.leave(as: run.peter)
            try run.show("leave")
            try run.expect(run.chat(run.paul).state?.closed == true && run.chat(run.mary).state?.closed == false)
            return Phrase("\(run.peter.name) leaves and closes the Circle. \(run.paul.name) sees that, but \(run.mary.name) is stuck at the gap and does not.",
                          de: "\(run.peter.name) geht und schließt damit den Circle. \(run.paul.name) sieht das, aber \(run.mary.name) steckt an der Lücke fest und sieht es nicht.")
        },
    ]

    private static let strangerAsks: [Step] = [
        form(Phrase("Garden", de: "Garten")),
        { run in
            try await run.send(Phrase("The key is under the pot.", de: "Der Schlüssel liegt unter dem Topf."), as: run.peter)
            return Phrase("\(run.peter.name) writes something that is only for the three of them.",
                          de: "\(run.peter.name) schreibt etwas, das nur für die drei bestimmt ist.")
        },
        { run in
            guard let circleID = try run.current().circleID,
                  let refusal = try await run.playground.refusal(of: circleID, askedAs: run.stranger.id.text, with: run.stranger.key)
            else { throw PlaygroundError.unexpectedOutcome }
            run.refusal = refusal
            run.request = RequestInLog("fetch", in: circleID, isRefused: true)
            return Phrase("A stranger has found out the ID of the Circle and asks for the messages. The server refuses with \(refusal.status).",
                          de: "Jemand Fremdes hat die ID des Circles herausgefunden und fragt nach den Nachrichten. Der Server lehnt mit \(refusal.status) ab.")
        },
        { run in
            let circle = try run.current()
            guard let circleID = circle.circleID, let peter = circle.memberID(of: run.peter) else { throw PlaygroundError.unexpectedOutcome }
            try run.expect(await run.playground.refusal(of: circleID, askedAs: peter, with: run.stranger.key) == run.refusal)
            run.request = RequestInLog("fetch", in: circleID, isRefused: true)
            return Phrase("The stranger claims to be \(run.peter.name) and uses the right member ID. Without the key of \(run.peter.name) the answer is the same.",
                          de: "Die fremde Person gibt sich als \(run.peter.name) aus und nennt die richtige Mitglieds-ID. Ohne den Schlüssel von \(run.peter.name) ist die Antwort dieselbe.")
        },
        { run in
            let invented = CircleID.random().text
            try run.expect(await run.playground.refusal(of: invented, askedAs: run.stranger.id.text, with: run.stranger.key) == run.refusal)
            run.request = RequestInLog("fetch", in: invented, isRefused: true)
            return Phrase("The stranger asks for a Circle that does not exist and gets the same answer. So the server does not give away which Circles there are.",
                          de: "Die fremde Person fragt nach einem Circle, den es nicht gibt, und bekommt dieselbe Antwort. Der Server verrät also nicht, welche Circles es gibt.")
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
            let before = try run.paul.key(in: run.current())
            try await run.playground.changeKey(of: run.paul, in: run.current())
            try run.expect(run.chat(run.paul).problem == nil && run.paul.key(in: run.current())?.keyID != before?.keyID)
            run.oldKey = before
            try run.show("rotation-confirm")
            return Phrase("\(run.paul.name) registers a new key with the old one and confirms it with the new one.",
                          de: "\(run.paul.name) meldet mit dem alten Schlüssel einen neuen an und bestätigt ihn mit dem neuen.")
        },
        { run in
            let circle = try run.current()
            guard let key = run.oldKey, let circleID = circle.circleID, let paul = circle.memberID(of: run.paul),
                  let refusal = try await run.playground.refusal(of: circleID, askedAs: paul, with: key) else { throw PlaygroundError.unexpectedOutcome }
            run.request = RequestInLog("fetch", in: circleID, isRefused: true)
            return Phrase("Somebody who still has the old key tries it. The server refuses it with \(refusal.status).",
                          de: "Jemand hat noch den alten Schlüssel und probiert ihn aus. Der Server lehnt mit \(refusal.status) ab.")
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
            try await run.leave(as: run.paul)
            try run.show("leave")
            for person in run.cast { try run.expect(run.chat(person).state?.closed == true) }
            return Phrase("\(run.paul.name) leaves. The Circle is closed for everybody, because its members never change.",
                          de: "\(run.paul.name) geht. Der Circle ist für alle geschlossen, denn seine Mitglieder ändern sich nie.")
        },
        { run in
            run.circle = try await run.form(Phrase("Next project", de: "Nächstes Projekt"), [run.peter, run.mary])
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
