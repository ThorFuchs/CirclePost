import CircleChatKit
import CirclePost

/// What went wrong, for the person at the screen.
public enum PlaygroundError: Error, Equatable {
    /// The detail comes from the server and may be German.
    case serverDidNotStart(String)
    case invalidName
    case nameTaken(String)
    case circleSize
    case offline([String])
    /// The person belongs to a Circle and cannot be taken away.
    case stillInCircle(person: String, circle: String)
    case handOverFailed(person: String, reason: String)
    case activationTookTooLong
    case formationStopped(String)
    case circleNotActive
    case messageCannotBeSentAgain
    case leavingUnconfirmed(String)
    /// The detail comes from the server and may be German.
    case serverFailed(String)
    /// A step of a scenario did not end as it should.
    case unexpectedOutcome
    /// The SDK checks new keys against the clock of the computer, whatever
    /// clock it is given (ThorFuchs/CirclePost-SDK#32).
    case clockIsAhead

    public var phrase: Phrase {
        switch self {
        case let .serverDidNotStart(detail):
            Phrase("The server did not start: \(detail)", de: "Der Server ist nicht gestartet: \(detail)")
        case .invalidName:
            Phrase("A name needs 1 to \(Roster.maxNameBytes) bytes and no control characters.",
                   de: "Ein Name braucht 1 bis \(Roster.maxNameBytes) Bytes und keine Steuerzeichen.")
        case let .nameTaken(name):
            Phrase("Somebody is already called \(name).", de: "\(name) heißt schon jemand.")
        case .circleSize:
            Phrase("A Circle needs two to eight different people.", de: "Ein Circle braucht zwei bis acht verschiedene Personen.")
        case let .offline(names):
            Phrase("Offline: \(names.joined(separator: ", ")). Everybody must be online to form a Circle.",
                   de: "Offline: \(names.joined(separator: ", ")). Um einen Circle zu bilden, müssen alle online sein.")
        case let .stillInCircle(person, circle):
            Phrase("\(person) is in the Circle “\(circle)” and stays.", de: "\(person) ist im Circle „\(circle)“ und bleibt.")
        case let .handOverFailed(person, reason):
            Phrase("The invitation of \(person) failed: \(reason)", de: "Die Einladung von \(person) ist gescheitert: \(reason)")
        case .activationTookTooLong:
            Phrase("Not everybody could confirm the Circle in time. Try again to go on.",
                   de: "Nicht alle konnten den Circle rechtzeitig bestätigen. Ein neuer Versuch macht weiter.")
        case let .formationStopped(reason):
            Phrase("This Circle cannot be formed any more: \(reason)", de: "Dieser Circle kann nicht mehr gebildet werden: \(reason)")
        case .circleNotActive:
            Phrase("This Circle is not active yet.", de: "Dieser Circle ist noch nicht aktiv.")
        case .messageCannotBeSentAgain:
            Phrase("Only an own message that was not sent can be sent again.",
                   de: "Nur eine eigene, nicht gesendete Nachricht kann erneut gesendet werden.")
        case let .leavingUnconfirmed(reason):
            Phrase("The server has not confirmed yet that this person left: \(reason). Try again.",
                   de: "Der Server hat das Verlassen noch nicht bestätigt: \(reason). Versuche es noch einmal.")
        case let .serverFailed(detail):
            Phrase("The server could not do this: \(detail)", de: "Der Server konnte das nicht: \(detail)")
        case .clockIsAhead:
            Phrase("After a jump of the clock no new Circle can be formed here, because the SDK checks new keys against the clock of this computer.",
                   de: "Nach einem Sprung der Uhr lässt sich hier kein neuer Circle bilden, weil das SDK neue Schlüssel mit der Uhr dieses Computers prüft.")
        case .unexpectedOutcome:
            Phrase("This step did not end as expected. The chat windows and the log show what happened.",
                   de: "Dieser Schritt endete anders als erwartet. Chatfenster und Protokoll zeigen, was passiert ist.")
        }
    }
}

extension Phrase {
    /// Any error of the playground, the SDK or the network in plain words.
    /// An error without words of its own keeps its technical text.
    public static func explaining(_ error: any Error) -> Phrase {
        switch error {
        case let error as PlaygroundError:
            error.phrase
        case CirclePostError.transport(.network(PersonNetwork.offlineReason)), TransportError.network(PersonNetwork.offlineReason):
            Phrase("Offline. Nothing was sent or fetched.", de: "Offline. Nichts wurde gesendet oder geholt.")
        case CirclePostError.transport, is TransportError:
            Phrase("The server cannot be reached.", de: "Der Server ist nicht erreichbar.")
        case let CirclePostError.problem(problem, _):
            refused(problem.status, problem.code)
        case let CircleSessionError.refused(status, code):
            refused(status, code)
        case CircleSessionError.closed:
            Phrase("The Circle is closed. Nobody can write in it any more.", de: "Der Circle ist geschlossen. Niemand kann mehr darin schreiben.")
        case CircleSessionError.leaving:
            Phrase("This person is leaving the Circle.", de: "Diese Person verlässt den Circle gerade.")
        case let CircleSessionError.blocked(reason):
            Phrase("This person cannot go on in this Circle: \(reason)", de: "Diese Person kommt in diesem Circle nicht weiter: \(reason)")
        case CircleSessionError.pendingRecord:
            Phrase("An earlier message is still on its way. Try again in a moment.",
                   de: "Eine frühere Nachricht ist noch unterwegs. Versuche es gleich noch einmal.")
        case ChatPayload.Error.empty:
            Phrase("The message is empty.", de: "Die Nachricht ist leer.")
        case ChatPayload.Error.tooLong:
            Phrase("The message is longer than \(ChatPayload.maxTextBytes) bytes.", de: "Die Nachricht ist länger als \(ChatPayload.maxTextBytes) Bytes.")
        default:
            Phrase("Unexpected error: \(error)", de: "Unerwarteter Fehler: \(error)")
        }
    }

    private static func refused(_ status: Int, _ code: String) -> Phrase {
        Phrase("The server refused the request (\(status), \(code)).", de: "Der Server hat die Anfrage abgelehnt (\(status), \(code)).")
    }
}
